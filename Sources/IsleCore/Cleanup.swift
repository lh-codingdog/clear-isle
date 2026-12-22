import Foundation

extension Scanner {
    // Entries can only be made by the scanner. The UI supplies the exact confirmed entries,
    // never a path, shell pattern, category to expand, or recursive delete command.
    public func moveToTrash(
        _ entries: [Entry], request: ScanRequest,
        running: @escaping @Sendable () async -> Set<String>,
        progress: @escaping @Sendable (Int) -> Void = { _ in }
    ) async -> Receipt {
        await execute(entries, request: request, running: running, progress: progress) { url in
            var location: NSURL?
            try FileManager.default.trashItem(at: url, resultingItemURL: &location)
            return location as URL?
        }
    }

    func execute(
        _ entries: [Entry], request: ScanRequest, running: @Sendable () async -> Set<String>,
        progress: @Sendable (Int) -> Void = { _ in },
        trash: @Sendable (URL) throws -> URL?
    ) async -> Receipt {
        let tree = FileTree(meter: ScanMeter { _ in })
        var outcomes: [Outcome] = []
        outcomes.reserveCapacity(entries.count)
        var seen = Set<String>(minimumCapacity: entries.count)
        var movedApps = Set<String>()
        let batch = entries.filter { $0.category != .related } + entries.filter { $0.category == .related }
        for item in batch where seen.insert(item.id).inserted {
            var failure: String?
            var restore: TrashLocation?
            do {
                guard item.canSelect, item.complete else { throw ScanError.blocked }
                guard !Protection.excluded(item.id, by: request.excluded) else { throw ScanError.protected }
                if let app = item.parentApp, !movedApps.contains(app) { throw ScanError.appMoved }
                if item.category == .app, Disk.appID(item.url) != item.owner { throw ScanError.changed }
                if item.category == .build && !Rules.hasBuildMarker(item.url) {
                    throw ScanError.blocked
                }
                if item.category == .residual, let root = item.lockRoot,
                    Disk.info(root.appending(path: "pending").path) != nil
                {
                    throw ScanError.blocked
                }
                if item.category == .related || item.category == .residual, let owner = item.owner {
                    for root in appRoots {
                        guard let children = Disk.children(root) else {
                            if Disk.info(root.path) != nil || errno != ENOENT { throw ScanError.blocked }
                            continue
                        }
                        if children.contains(where: {
                            $0.pathExtension.lowercased() == "app"
                                && Disk.appID($0)?.lowercased() == owner.lowercased()
                        }) {
                            throw ScanError.blocked
                        }
                    }
                }
                // For individual logs and installers the final no-follow stat is
                // already the entire snapshot. Always re-walk directory targets.
                let singleFile = item.category == .installer || item.category == .logs
                if !singleFile {
                    guard try tree.measure(item.url) == item.snapshot else { throw ScanError.changed }
                }
                if let owner = item.owner, await running().contains(owner.lowercased()) { throw ScanError.running }
                if let root = item.lockRoot, Disk.busy(root) { throw ScanError.running }
                guard let s = Disk.checked(item.url),
                    s.st_ino == item.snapshot.inode, s.st_dev == item.snapshot.device
                else { throw ScanError.changed }
                if singleFile {
                    try Task.checkCancellation()
                    guard s.regular, s.st_nlink == 1, s.leaf(item.url.lastPathComponent) == item.snapshot else {
                        throw ScanError.changed
                    }
                }
                guard let parent = Disk.info(item.url.deletingLastPathComponent().path) else {
                    throw ScanError.changed
                }
                if let location = try trash(item.url) {
                    restore = TrashLocation(
                        path: location.path, device: s.st_dev, inode: s.st_ino,
                        parent: parent.st_ino, birth: s.st_birthtimespec.tv_sec,
                        birthNanos: s.st_birthtimespec.tv_nsec)
                }
                if item.category == .app { movedApps.insert(item.id) }
            } catch { failure = error.localizedDescription }
            outcomes.append(Outcome(path: item.id, bytes: item.bytes, error: failure, location: restore))
            progress(outcomes.count)
        }
        return Receipt(id: UUID(), date: .now, tool: request.tool, outcomes: outcomes)
    }
}

public enum RestoreError: LocalizedError {
    case unavailable, occupied, parentChanged, denied
    public var errorDescription: String? {
        switch self {
        case .unavailable: "找不到原来的废纸篓项目，文件可能已移动或无法访问。"
        case .occupied: "原位置已有同名文件，已保留双方文件。请在访达中处理。"
        case .parentChanged: "原文件夹已移动或被替换，请在访达中手动恢复。"
        case .denied: "没有权限放回此项目，请在访达中打开废纸篓。"
        }
    }
}

extension Outcome {
    // A recorded path alone is never sufficient. Require the same item, the same original
    // parent and a no-replace rename. Do not rebuild parents or replace a new app cache.
    public func restore() throws {
        guard canRestore, let location else { throw RestoreError.unavailable }
        let source = URL(filePath: location.path)
        let trash = source.deletingLastPathComponent()
        let target = URL(filePath: path)
        let parent = target.deletingLastPathComponent()
        let userTrash = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".Trash")
        let external = trash.path.hasPrefix("/Volumes/") && trash.path.hasSuffix("/.Trashes/\(getuid())")
        guard trash.path == userTrash.path || external, Disk.physical(source),
            let s = Disk.info(location.path), s.st_ino == location.inode, s.st_dev == location.device,
            s.st_birthtimespec.tv_sec == location.birth, s.st_birthtimespec.tv_nsec == location.birthNanos
        else { throw RestoreError.unavailable }
        guard Disk.physical(parent), let p = Disk.info(parent.path), p.folder,
            p.st_ino == location.parent, p.st_dev == location.device
        else { throw RestoreError.parentChanged }
        guard renamex_np(location.path, path, UInt32(RENAME_EXCL)) == 0 else {
            if errno == EEXIST { throw RestoreError.occupied }
            throw RestoreError.denied
        }
    }
}
