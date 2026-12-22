import Darwin
import Foundation
import os

extension stat {
    var folder: Bool { st_mode & S_IFMT == S_IFDIR }
    var regular: Bool { st_mode & S_IFMT == S_IFREG }
    var placeholder: Bool { st_flags & UInt32(bitPattern: SF_DATALESS) != 0 }

    func fingerprint(_ name: String) -> Int {
        var hash = Hasher()
        hash.combine(name)
        hash.combine(st_ino)
        hash.combine(st_mode)
        hash.combine(st_size)
        hash.combine(st_nlink)
        hash.combine(st_mtimespec.tv_sec)
        hash.combine(st_mtimespec.tv_nsec)
        hash.combine(st_ctimespec.tv_sec)
        hash.combine(st_ctimespec.tv_nsec)
        return hash.finalize()
    }

    // The same snapshot is used for a leaf found through its parent descriptor and
    // for a fresh lstat during confirmation. No directory cache is trusted for a move.
    func leaf(_ name: String, counted: Bool = true) -> Snapshot {
        Snapshot(
            device: st_dev, inode: st_ino, digest: fingerprint(name),
            bytes: regular && !placeholder && counted ? st_blocks * 512 : 0,
            newest: st_mtimespec.tv_sec, complete: !placeholder, hasRepository: false)
    }
}

enum Disk {
    static func info(_ path: String) -> stat? {
        var result = stat()
        guard lstat(path, &result) == 0 else { return nil }
        return result
    }

    static func checked(_ url: URL) -> stat? {
        guard url.isFileURL, url.standardizedFileURL.path == url.path else { return nil }
        var prefix = ""
        var item = stat()
        for part in url.pathComponents.dropFirst() {
            prefix += "/" + part
            guard lstat(prefix, &item) == 0, item.folder || item.regular, !item.placeholder else { return nil }
        }
        return prefix.isEmpty ? nil : item
    }

    static func physical(_ url: URL) -> Bool { checked(url) != nil }

    static func children(_ url: URL) -> [URL]? {
        guard checked(url)?.folder == true else { return nil }
        return try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
    }

    static func appID(_ url: URL) -> String? {
        let file = url.appending(path: "Contents/Info.plist")
        guard let s = checked(file), s.regular, s.st_size < 4_000_000,
            let data = try? Data(contentsOf: file),
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            let id = plist["CFBundleIdentifier"] as? String, Protection.validID(id)
        else { return nil }
        return id
    }

    // Callers can reject irrelevant filenames using the directory record before a stat.
    // A descriptor remains pinned throughout enumeration, including recursive descent.
    static func enumerate(
        _ path: String, expected: stat, parent: Int32 = AT_FDCWD,
        _ body: (Int32, String, UInt8) throws -> Void
    ) throws -> Bool {
        let fd = openat(parent, path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        var opened = stat()
        guard fd >= 0, fstat(fd, &opened) == 0, opened.st_ino == expected.st_ino,
            opened.st_dev == expected.st_dev, let dir = fdopendir(fd)
        else {
            if fd >= 0 { close(fd) }
            return false
        }
        defer { closedir(dir) }
        var complete = true
        while true {
            errno = 0
            guard let raw = readdir(dir) else { return complete && errno == 0 }
            let length = Int(raw.pointee.d_namlen)
            let part = withUnsafeBytes(of: &raw.pointee.d_name) {
                if #available(macOS 15, *) { return String(validating: $0.prefix(length), as: UTF8.self) }
                return String(bytes: $0.prefix(length), encoding: .utf8)
            }
            guard let part else {
                complete = false
                continue
            }
            if part == "." || part == ".." { continue }
            try body(fd, part, raw.pointee.d_type)
        }
    }
}

// Independent walkers publish deltas to one throttled progress stream.
final class ScanMeter: Sendable {
    struct State {
        var count = 0
        var last: ContinuousClock.Instant?
    }
    private let state = OSAllocatedUnfairLock(initialState: State())
    private let progress: @Sendable (ScanProgress) -> Void
    init(_ progress: @escaping @Sendable (ScanProgress) -> Void) { self.progress = progress }
    var total: Int { state.withLock { $0.count } }
    func add(_ delta: Int, _ name: String) {
        let update: ScanProgress? = state.withLock { value in
            value.count += delta
            if let last = value.last, last.duration(to: .now) < .milliseconds(90) { return nil }
            value.last = .now
            return ScanProgress(count: value.count, name: (name as NSString).lastPathComponent)
        }
        if let update { progress(update) }
    }
}

// One walker per task. File names are relative to their pinned parent. A nested
// digest covers its name and descendants and remains independent of readdir order.
final class FileTree {
    let meter: ScanMeter
    private var hardLinks = Set<ino_t>()
    private(set) var linkedBytes: [ino_t: Int64] = [:]
    private var pending = 0
    private var started = false
    private var trackingLinks = false
    private(set) var large: [Entry] = []
    private let excluded: Set<String>

    init(excluded: Set<String> = [], meter: ScanMeter) {
        self.meter = meter
        self.excluded = excluded
    }

    func skipRoot(_ path: String) -> Bool { excluded.contains(path) }

    func tick(_ path: String) throws {
        pending += 1
        if !started || pending >= 128 {
            try Task.checkCancellation()
            started = true
            flush(path)
        }
    }

    func flush(_ name: String) {
        if pending > 0 {
            meter.add(pending, name)
            pending = 0
        }
    }

    func measure(_ url: URL, analysis: Bool = false) throws -> Snapshot? {
        try Task.checkCancellation()
        guard let s = Disk.checked(url) else { return nil }
        trackingLinks = analysis
        if !analysis { hardLinks.removeAll(keepingCapacity: true) }
        return try visit(
            url.path, name: url.lastPathComponent, s, parent: AT_FDCWD,
            depth: 0, analysis: analysis, collect: analysis)
    }

    private func visit(
        _ path: String, name: String, _ s: stat, parent: Int32, depth: Int,
        analysis: Bool, collect: Bool
    ) throws -> Snapshot {
        try tick(name)
        if !s.folder { return leaf(s, name, fullPath: path, collect: collect) }
        var bytes: Int64 = 0
        var newest = s.st_mtimespec.tv_sec
        var complete = !s.placeholder && depth < 200
        var repo = false
        var nested = 0
        let show = collect && !Protection.packages.contains((name as NSString).pathExtension.lowercased())
        let needsExclusion = analysis && excluded.contains { $0.hasPrefix(path + "/") }
        if complete {
            let read = try Disk.enumerate(depth == 0 ? path : name, expected: s, parent: parent) { fd, part, _ in
                if part == ".git" || part == ".hg" || part == ".svn" { repo = true }
                if needsExclusion && excluded.contains(path + "/" + part) { return }
                var info = stat()
                guard fstatat(fd, part, &info, AT_SYMLINK_NOFOLLOW) == 0, info.st_dev == s.st_dev else {
                    complete = false
                    try tick(part)
                    return
                }
                let snap: Snapshot
                if info.folder {
                    snap = try visit(
                        path + "/" + part, name: part, info, parent: fd,
                        depth: depth + 1, analysis: analysis, collect: show)
                } else {
                    try tick(part)
                    snap = leaf(info, part, fullPath: path + "/" + part, collect: show)
                }
                repo = repo || snap.hasRepository
                nested ^= snap.digest
                newest = max(newest, snap.newest)
                bytes += snap.bytes
                complete = complete && snap.complete
            }
            complete = read && complete
        }
        var digest = Hasher()
        digest.combine(s.fingerprint(name))
        digest.combine(nested)
        return Snapshot(
            device: s.st_dev, inode: s.st_ino, digest: digest.finalize(), bytes: bytes,
            newest: newest, complete: complete, hasRepository: repo)
    }

    private func leaf(_ s: stat, _ name: String, fullPath: @autoclosure () -> String, collect: Bool) -> Snapshot {
        let snap = s.leaf(name, counted: s.st_nlink == 1 || hardLinks.insert(s.st_ino).inserted)
        if s.st_nlink > 1 && snap.bytes > 0 && trackingLinks {
            linkedBytes[s.st_ino] = snap.bytes
        }
        if collect && snap.bytes >= 50_000_000 {
            let url = URL(filePath: fullPath(), directoryHint: .notDirectory)
            large.append(
                Entry(
                    url: url, name: name, category: .file, blocked: nil, related: [],
                    snapshot: snap, owner: nil, parentApp: nil))
        }
        return snap
    }
}

extension Disk {
    static func busy(_ root: URL) -> Bool {
        // Chromium lock files are usually dangling symlinks. lstat must see them.
        for part in ["SingletonLock", "SingletonSocket"] {
            if info(root.appending(path: part).path) != nil || errno != ENOENT { return true }
        }
        return false
    }
}
