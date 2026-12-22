import AppKit
import Foundation

/// Release-mode, read-only timings. Only --prepare writes to the isolated benchmark fixture.
@main enum Benchmark {
    static let root = URL(filePath: FileManager.default.currentDirectoryPath).appending(path: ".build/compare/sample")
    static func prepare() throws {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: root.path) else { return }
        let data = Data(repeating: 0x41, count: 1024)
        func files(_ directory: String, _ count: Int, _ ext: String, old: Bool = false) throws {
            let dir = root.appending(path: directory)
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            for n in 0..<count {
                let url = dir.appending(path: "item-\(n).\(ext)")
                try data.write(to: url)
                if old {
                    try fm.setAttributes(
                        [.modificationDate: Date(timeIntervalSinceNow: -31 * 86400)], ofItemAtPath: url.path)
                }
            }
        }
        for i in 0..<16 {
            let id = "org.example.demo\(i)"
            let app = "Apps/Demo\(i).app/Contents"
            try files(app, 450, "bin")
            let plist = try PropertyListSerialization.data(
                fromPropertyList: ["CFBundleIdentifier": id], format: .xml, options: 0)
            try plist.write(to: root.appending(path: app + "/Info.plist"))
            try files("Library/Caches/" + id, 600, "cache")
            try files("Library/Logs/" + id, 60, "log", old: true)
            try files("Library/Logs/" + id, 20, "log.2.gz", old: true)
            try files("Downloads/Group\(i)", 600, "txt")
            try files("Downloads/Group\(i)", 20, "dmg")
        }
        try files("Library/Caches/Google/Chrome/Default/Cache/Cache_Data", 6000, "cache")
        try files("Library/Application Support/Google/Chrome/Default/Code Cache/js", 1200, "js")
        try files("Library/Application Support/Google/Chrome/Default/IndexedDB", 100, "db")
    }

    @MainActor static func main() async throws {
        let args = CommandLine.arguments
        if args.contains("--prepare") { try prepare() }
        let live = args.contains("--local")
        let scanner = live ? Scanner() : Scanner(home: root, appRoots: [root.appending(path: "Apps")])
        let running = live ? Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)) : []
        let downloads = root.appending(path: "Downloads")
        if !live && !FileManager.default.fileExists(atPath: downloads.path) {
            print("Use --prepare first.")
            return
        }
        for tool in (live ? [Tool.smart, .apps] : [Tool.smart, .installers, .analysis, .apps]) {
            let req = ScanRequest(
                tool, root: [.analysis, .installers].contains(tool) ? downloads : nil, running: running)
            var times = [Double]()
            var result = Report()
            for n in 0...7 {
                let t = DispatchTime.now()
                result = try await scanner.scan(req)
                if n > 0 { times.append(Double(DispatchTime.now().uptimeNanoseconds - t.uptimeNanoseconds) / 1e6) }
            }
            if !live && (tool == .smart || tool == .installers) {
                let files = result.entries.filter {
                    $0.canSelect && ($0.category == .installer || $0.category == .logs)
                }
                var checks = [Double]()
                for n in 0...7 {
                    let t = DispatchTime.now()
                    let receipt = await scanner.execute(files, request: req, running: { [] }, trash: { _ in nil })
                    precondition(receipt.moved == files.count && !files.isEmpty)
                    if n > 0 {
                        checks.append(Double(DispatchTime.now().uptimeNanoseconds - t.uptimeNanoseconds) / 1e6)
                    }
                }
                print(tool.rawValue, "file recheck only", files.count, String(format: "%.2f ms", checks.sorted()[3]))
            }
            let counts = Dictionary(grouping: result.entries, by: { $0.category.rawValue }).mapValues { $0.count }
            print(
                tool.rawValue, "median", String(format: "%.2f ms", times.sorted()[3]), "rows", result.entries.count,
                "bytes", result.entries.reduce(Int64(0)) { $0 + $1.bytes }, "skipped", result.skipped, counts)
        }
    }
}
