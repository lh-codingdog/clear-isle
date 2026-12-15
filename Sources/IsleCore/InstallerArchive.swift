import Darwin
import Foundation

/// Recognize only simple single-app or single-installer ZIP archives. Inspect the
/// bounded directory, never decompress content. Mixed, encrypted, split, Zip64
/// and unsupported archives remain outside the cleanup plan.
enum InstallerArchive {
    static func matches(fd parent: Int32, name: String, expected: stat) throws -> Bool {
        guard expected.st_size >= 52, expected.st_size < Int64(UInt32.max) else { return false }
        let fd = openat(parent, name, O_RDONLY | O_NONBLOCK | O_CLOEXEC | O_NOFOLLOW)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var current = stat()
        guard fstat(fd, &current) == 0, current.regular, current.st_ino == expected.st_ino,
            current.st_dev == expected.st_dev, current.st_size == expected.st_size
        else { return false }

        func read(_ position: Int, _ count: Int) -> [UInt8]? {
            var bytes = [UInt8](repeating: 0, count: count)
            guard bytes.withUnsafeMutableBytes({ pread(fd, $0.baseAddress, count, off_t(position)) }) == count
            else { return nil }
            return bytes
        }
        func small(_ bytes: [UInt8], _ index: Int) -> Int { Int(bytes[index]) | Int(bytes[index + 1]) << 8 }
        func large(_ bytes: [UInt8], _ index: Int) -> Int { small(bytes, index) | small(bytes, index + 2) << 16 }
        let length = Int(expected.st_size)
        guard let footer = read(length - 22, 22), large(footer, 0) == 0x0605_4b50, large(footer, 4) == 0,
            small(footer, 20) == 0, small(footer, 8) == small(footer, 10)
        else { return false }
        let count = small(footer, 10)
        let size = large(footer, 12)
        let offset = large(footer, 16)
        guard (1...30000).contains(count), size >= count * 46, size <= 4_194_304,
            offset + size == length - 22, let directory = read(offset, size),
            read(0, 4) == [80, 75, 3, 4]
        else { return false }

        var cursor = 0
        var found = false
        var root: Substring?
        for i in 0..<count {
            if i.isMultiple(of: 256) { try Task.checkCancellation() }
            guard cursor + 46 <= size, large(directory, cursor) == 0x0201_4b50,
                small(directory, cursor + 8) & 1 == 0, small(directory, cursor + 34) == 0,
                large(directory, cursor + 42) < offset
            else { return false }
            let start = cursor + 46
            let end = start + small(directory, cursor + 28)
            cursor = end + small(directory, cursor + 30) + small(directory, cursor + 32)
            guard start < end, cursor <= size,
                let path = String(bytes: directory[start..<end], encoding: .utf8),
                !path.hasPrefix("/"), !path.contains("\\"), !path.contains("\0")
            else { return false }
            let parts = path.split(separator: "/")
            guard let first = parts.first, !parts.contains(".."), !parts.contains(".") else { return false }
            if first == "__MACOSX" || path == ".DS_Store" { continue }
            if let root, root != first { return false }
            root = first
            if first.lowercased().hasSuffix(".app") {
                if parts.count == 3 && parts[1] == "Contents" && parts[2] == "Info.plist" { found = true }
            } else if parts.count == 1, !path.hasSuffix("/"), !found,
                Rules.installerTypes.contains((path as NSString).pathExtension.lowercased())
            {
                found = true
            } else {
                return false
            }
        }
        return found && cursor == size
    }
}
