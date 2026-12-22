import Foundation

public struct Scanner: Sendable {
    let home: URL
    let appRoots: [URL]

    public init() {
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
        self.init(home: home, appRoots: [URL(filePath: "/Applications"), home.appending(path: "Applications")])
    }

    init(home: URL, appRoots: [URL]) {
        self.home = home
        self.appRoots = appRoots
    }

    public func scan(
        _ request: ScanRequest,
        progress: @escaping @Sendable (ScanProgress) -> Void = { _ in }
    ) async throws -> Report {
        try await Worker(scanner: self, request: request, meter: ScanMeter(progress)).run()
    }

}

private enum Work: Sendable {
    case target(URL, Category, label: String?, owner: String?, lockRoot: URL?)
    case app(URL, String, unique: Bool)
    case logs(URL)
    case installers(URL, stat)
    case directory(URL, Category)

    var path: String {
        if case .directory(let url, _) = self { return url.path }
        return ""
    }
}

private struct Portion: Sendable {
    let report: Report
    let links: [ino_t: Int64]
}

private final class Worker {
    let scanner: Scanner
    let request: ScanRequest
    let tree: FileTree
    var report = Report()
    var work: [Work] = []
    var queued = Set<String>()
    let now = Int(Date().timeIntervalSince1970)
    var home: URL { scanner.home }

    init(scanner: Scanner, request: ScanRequest, meter: ScanMeter) {
        self.scanner = scanner
        self.request = request
        self.tree = FileTree(
            excluded: request.tool == .analysis
                ? request.excluded.union([
                    scanner.home.appending(path: ".Trash").path,
                    scanner.home.appending(path: "Library/CloudStorage").path,
                    scanner.home.appending(path: "Library/Mobile Documents").path,
                ]) : [], meter: meter)
    }

    func run() async throws -> Report {
        try Task.checkCancellation()
        switch request.tool {
        case .smart:
            try smart()
        case .apps:
            let apps = try inventory()
            let counts = Dictionary(grouping: apps, by: { $0.1.lowercased() })
            work = apps.map { .app($0.0, $0.1, unique: counts[$0.1.lowercased()]?.count == 1) }
        case .developer where request.root == nil:
            try tools()
        case .analysis, .installers, .developer:
            guard let root = request.root, let info = Disk.checked(root), info.folder,
                Protection.folderAllowed(root, home: home, readOnly: request.tool == .analysis),
                (try? root.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal) == true
            else { throw ScanError.invalidRoot }
            guard !Protection.excluded(root.path, by: request.excluded, includingChildren: false)
            else { throw ScanError.protected }
            if request.tool == .analysis {
                guard let children = Disk.children(root) else { throw ScanError.unreadable }
                for url in children {
                    try Task.checkCancellation()
                    guard !tree.skipRoot(url.path), let s = Disk.info(url.path),
                        s.folder || s.regular, s.st_dev == info.st_dev
                    else { continue }
                    let ordinary = s.folder && !Protection.packages.contains(url.pathExtension.lowercased())
                    if s.folder {
                        work.append(.directory(url, ordinary ? .folder : .file))
                    } else if let entry = try make(url, .file) {
                        report.entries.append(entry)
                    }
                }
                report.large = tree.large
                work.sort { $0.path < $1.path }
            } else {
                try discover(root, info: info)
            }
        }
        tree.flush(request.tool.rawValue)
        try await measurePending()
        try Task.checkCancellation()
        report.entries.sort { a, b in
            if a.bytes != b.bytes { return a.bytes > b.bytes }
            if a.name != b.name { return a.name < b.name }
            return a.id < b.id
        }
        report.large.sort { $0.bytes != $1.bytes ? $0.bytes > $1.bytes : $0.id < $1.id }
        report.inspected = tree.meter.total
        return report
    }

    // Four outstanding roots at most. Descendants run synchronously on their owner's
    // stack. Assign shared blocks in stable path order, independent of completion time.
    func measurePending() async throws {
        guard !work.isEmpty else { return }
        let scanner = self.scanner
        let request = self.request
        let meter = tree.meter
        let parallelism = min(4, max(1, ProcessInfo.processInfo.activeProcessorCount / 2))
        var linked: [(Int, Portion)] = []
        try await withThrowingTaskGroup(of: (Int, Portion).self) { group in
            var next = 0
            var groupPending = 0
            while next < work.count || !group.isEmpty {
                while next < work.count && groupPending < parallelism {
                    try Task.checkCancellation()
                    let index = next
                    let job = work[next]
                    next += 1
                    groupPending += 1
                    group.addTask {
                        try Task.checkCancellation()
                        return (index, try Worker(scanner: scanner, request: request, meter: meter).process(job))
                    }
                }
                if let (index, portion) = try await group.next() {
                    groupPending -= 1
                    if portion.links.isEmpty {
                        report.merge(portion.report)
                    } else {
                        linked.append((index, portion))
                    }
                }
            }
        }
        var seen = Set(tree.linkedBytes.keys)
        for (_, portion) in linked.sorted(by: { $0.0 < $1.0 }) {
            try Task.checkCancellation()
            var output = portion.report
            if !output.entries.isEmpty {
                output.large.removeAll { seen.contains($0.snapshot.inode) }
                for (inode, bytes) in portion.links where !seen.insert(inode).inserted {
                    output.entries[0].snapshot.bytes -= bytes
                }
            }
            report.merge(output)
        }
    }

    func process(_ job: Work) throws -> Portion {
        switch job {
        case .directory(let url, let kind):
            if let entry = try make(url, kind) {
                report.entries.append(entry)
                report.large = tree.large
            }
        case .installers(let url, let expected):
            // The original parent descriptor is closed. Recheck ancestors and
            // pin the same device and inode before entering the subdirectory.
            if let current = Disk.checked(url), current.folder, current.st_ino == expected.st_ino,
                current.st_dev == expected.st_dev
            {
                try discover(url, info: expected, depth: 1)
            } else {
                report.skip(url.path, "目录已更改或不可访问")
            }
        case .target(let url, let kind, let label, let owner, let lockRoot):
            if let entry = try make(url, kind, label: label, owner: owner, lockRoot: lockRoot) {
                report.entries.append(entry)
            }
        case .app(let url, let id, let unique):
            try application(url, id, unique: unique)
        case .logs(let url):
            if let info = Disk.checked(url), info.folder {
                try discover(url, info: info)
            } else if Disk.info(url.path) != nil {
                report.skip(url.path, "日志目录不可访问或指向其他位置")
            }
        }
        tree.flush(request.tool.rawValue)
        return Portion(report: report, links: tree.linkedBytes)
    }

    func make(
        _ url: URL, _ category: Category, label: String? = nil, owner: String? = nil,
        blocked: String? = nil, parent: String? = nil, related: [Entry] = [], lockRoot: URL? = nil
    ) throws -> Entry? {
        let analysis = request.tool == .analysis
        guard !Protection.excluded(url.path, by: request.excluded, includingChildren: !analysis) else { return nil }
        guard let snap = try tree.measure(url, analysis: analysis) else {
            if Disk.info(url.path) != nil || errno == EACCES || errno == EPERM {
                report.skip(url.path, "路径不可访问、是链接或文件尚未下载")
            }
            return nil
        }
        if !snap.complete { report.skip(url.path, "目录内有无法读取、跨卷或未下载的项目") }
        if !analysis && category != .app && snap.hasRepository { return nil }
        if [.cache, .related].contains(category) && Disk.info(url.appending(path: "pending").path) != nil {
            return nil
        }
        guard analysis || snap.bytes > 0 || category == .app else { return nil }
        if category == .residual && now - snap.newest < 30 * 86400 { return nil }
        var lock = blocked
        if lock == nil && !snap.complete && !analysis { lock = "未完整读取" }
        if let owner, request.running.contains(owner.lowercased()), lock == nil { lock = "正在运行" }
        if let lockRoot, Disk.busy(lockRoot), lock == nil { lock = "配置正在使用" }
        if [.build, .developer].contains(category), now - snap.newest < 3600, lock == nil {
            lock = "最近一小时有更新"
        }
        return Entry(
            url: url, name: label ?? url.lastPathComponent, category: category, blocked: lock,
            related: related, snapshot: snap, owner: owner, parentApp: parent, lockRoot: lockRoot)
    }

    func queue(_ url: URL, _ kind: Category, _ label: String, owner: String? = nil, lockRoot: URL? = nil) {
        guard queued.insert(url.path).inserted else { return }
        work.append(.target(url, kind, label: label, owner: owner, lockRoot: lockRoot))
    }

    func inventory() throws -> [(URL, String)] {
        var apps: [(URL, String)] = []
        for root in scanner.appRoots {
            guard let children = Disk.children(root) else {
                if Disk.info(root.path) != nil { report.skip(root.path, "无法读取应用目录") }
                continue
            }
            for url in children where url.pathExtension.lowercased() == "app" {
                try Task.checkCancellation()
                guard Disk.info(url.path)?.folder == true else { continue }
                if let id = Disk.appID(url) {
                    apps.append((url, id))
                } else {
                    report.skip(url.path, "无法核实应用标识，已保留相关文件")
                }
            }
        }
        return apps
    }

    func application(_ app: URL, _ id: String, unique: Bool) throws {
        let name = app.deletingPathExtension().lastPathComponent
        let lock = Protection.restrictApp(id: id, name: name, request: request)
        var related: [Entry] = []
        if lock == nil, !Protection.sensitiveData(id), !Protection.sensitiveData(name), unique {
            for (base, label) in [("Caches", "缓存"), ("Logs", "日志"), ("Saved Application State", "窗口状态")] {
                let path = "Library/" + base + "/" + id + (base == "Saved Application State" ? ".savedState" : "")
                if let entry = try make(
                    home.appending(path: path), .related, label: name + " · " + label, owner: id, parent: app.path)
                {
                    related.append(entry)
                }
            }
        }
        if let item = try make(app, .app, label: name, owner: id, blocked: lock, related: related) {
            report.entries.append(item)
        }
    }
}

extension Worker {
    func tools() throws {
        for (path, label) in Rules.tools {
            queue(
                home.appending(path: path), .developer, label,
                owner: path.hasPrefix("Library/Developer/Xcode/") ? "com.apple.dt.Xcode" : nil)
        }
        let derived = home.appending(path: "Library/Developer/Xcode/DerivedData")
        for dir in Disk.children(derived) ?? [] where !dir.lastPathComponent.hasPrefix(".") {
            try Task.checkCancellation()
            guard Disk.checked(dir.appending(path: "info.plist"))?.regular == true else { continue }
            for (sub, label) in [("Build", "构建产物"), ("Index.noindex", "索引缓存")] {
                queue(
                    dir.appending(path: sub), .build, "Xcode " + label + " · " + dir.lastPathComponent,
                    owner: "com.apple.dt.Xcode")
            }
        }
    }

    func smart() throws {
        let caches = home.appending(path: "Library/Caches")
        let support = home.appending(path: "Library/Application Support")
        let apps = try inventory()
        let index = Dictionary(grouping: apps, by: { $0.1.lowercased() })
        let browserIDs = Set(Rules.browsers.values.map { $0.1.lowercased() })
        work.append(.logs(home.appending(path: "Library/Logs")))
        work.append(.logs(home.appending(path: ".npm/_logs")))
        for (path, item) in Rules.browsers {
            let profile = Rules.profiles.first { Rules.browsers[$0]?.1 == item.1 }.map { support.appending(path: $0) }
            queue(caches.appending(path: path), .browser, item.0, owner: item.1, lockRoot: profile)
        }
        for path in Rules.profiles {
            try Task.checkCancellation()
            let root = support.appending(path: path)
            guard let browser = Rules.browsers[path] else { continue }
            guard let children = Disk.children(root) else {
                if errno == EACCES || errno == EPERM { report.skip(root.path, "无权检查浏览器配置目录") }
                continue
            }
            for dir in children where Rules.profile(dir.lastPathComponent) && Disk.checked(dir)?.folder == true {
                let name = browser.0 + " · " + dir.lastPathComponent
                renderer(dir, name: name, id: browser.1, kind: .browser, lockRoot: root)
            }
            for leaf in ["ShaderCache", "GrShaderCache", "GraphiteDawnCache"] {
                queue(root.appending(path: leaf), .browser, browser.0 + " · 着色器缓存", owner: browser.1, lockRoot: root)
            }
        }
        try tools()
        if let children = Disk.children(caches) {
            // Each child here is exactly one path component below Caches.
            // Index the existing targets once, including nested tool caches.
            let prefix = caches.path + "/"
            let reserved = Set(
                queued.compactMap { path -> String? in
                    guard path.hasPrefix(prefix) else { return nil }
                    return String(path.dropFirst(prefix.count).prefix { $0 != "/" })
                })
            for dir in children {
                try Task.checkCancellation()
                let id = dir.lastPathComponent
                let key = id.lowercased()
                guard Protection.validID(id), !browserIDs.contains(key), !key.hasPrefix("com.apple."),
                    !key.contains("updater"), !key.contains("installer"), !key.contains("helper"),
                    key != request.ownBundle, !Protection.sensitiveData(id)
                else { continue }
                if let matches = index[key] {
                    guard matches.count == 1, let (app, owner) = matches.first, owner == id else { continue }
                    let name = app.deletingPathExtension().lastPathComponent
                    guard !Protection.sensitiveData(name), !Protection.vendor(owner, name) else { continue }
                    guard !reserved.contains(id), !queued.contains(dir.path) else { continue }
                    queue(dir, .cache, name, owner: id)
                } else if id.split(separator: ".").count >= 3, !request.running.contains(key) {
                    // Unknown owners: never propose the entire directory. Only old,
                    // recognizable generated subtrees can enter individual review.
                    guard Disk.checked(dir)?.folder == true, Disk.info(dir.appending(path: "pending").path) == nil
                    else { continue }
                    renderer(dir, name: id, id: id, kind: .residual, lockRoot: dir)
                }
            }
        } else {
            report.skip(caches.path, "无法读取用户缓存目录")
        }

        let names = Dictionary(grouping: apps, by: { $0.0.deletingPathExtension().lastPathComponent.lowercased() })
        for (app, id) in apps {
            try Task.checkCancellation()
            let key = id.lowercased()
            let name = app.deletingPathExtension().lastPathComponent
            guard !browserIDs.contains(key), index[key]?.count == 1, names[name.lowercased()]?.count == 1,
                name.count >= 3, !name.hasPrefix("."), !key.hasPrefix("com.apple."), key != request.ownBundle,
                !Protection.sensitiveData(id), !Protection.sensitiveData(name),
                Disk.checked(app.appending(path: "Contents/Frameworks/Electron Framework.framework"))?.folder == true
            else { continue }
            let dir = support.appending(path: name)
            guard Disk.checked(dir)?.folder == true else { continue }
            renderer(dir, name: name, id: id, kind: .renderer, lockRoot: dir)
        }
    }

    func renderer(_ dir: URL, name: String, id: String, kind: Category, lockRoot: URL) {
        // Most candidate directories contain none of the known render caches.
        // Test just the first component before walking every ancestor.
        for (path, label) in Rules.renderers {
            guard let first = path.split(separator: "/").first,
                Disk.info(dir.path + "/" + first)?.folder == true
            else { continue }
            let location = dir.appending(path: path)
            if Disk.checked(location)?.folder == true {
                queue(location, kind, name + " · " + label, owner: id, lockRoot: lockRoot)
            }
        }
    }

    // Cheap filename and type checks precede filesystem calls. Only standalone
    // files with one link qualify. The executing pass always checks the full path.
    func discover(_ dir: URL, info: stat, parent: Int32 = AT_FDCWD, depth: Int = 0) throws {
        guard depth < 48 else {
            report.skip(dir.path, "已达到文件夹层级上限")
            return
        }
        let root = dir.path
        if Protection.excluded(root, by: request.excluded, includingChildren: false) { return }
        let source = parent == AT_FDCWD ? root : dir.lastPathComponent
        let read = try Disk.enumerate(source, expected: info, parent: parent) { fd, name, type in
            try tree.tick(name)
            if type != DT_UNKNOWN && type != DT_REG && type != DT_DIR { return }
            var child = stat()
            if type != DT_DIR && type != DT_UNKNOWN {
                if request.tool == .developer || !matches(name) { return }
            }
            guard fstatat(fd, name, &child, AT_SYMLINK_NOFOLLOW) == 0, child.st_dev == info.st_dev,
                !child.placeholder
            else {
                report.skip(root + "/" + name, "不可读取、跨卷或尚未下载")
                return
            }
            if child.regular {
                guard child.st_nlink == 1, type == DT_REG || matches(name) else { return }
                if request.tool == .smart {
                    guard now - child.st_mtimespec.tv_sec >= request.logDays * 86400 else { return }
                }
                let snapshot = child.leaf(name)
                let path = root + "/" + name
                guard snapshot.bytes > 0, !Protection.excluded(path, by: request.excluded) else { return }
                if request.tool == .installers && name.lowercased().hasSuffix(".zip") {
                    guard try InstallerArchive.matches(fd: fd, name: name, expected: child) else { return }
                }
                let url = URL(filePath: path, directoryHint: .notDirectory)
                report.entries.append(
                    Entry(
                        url: url, name: name, category: request.tool == .smart ? .logs : .installer,
                        blocked: nil, related: [], snapshot: snapshot, owner: nil, parentApp: nil))
                return
            }
            guard child.folder else { return }
            let url = dir.appending(component: name, directoryHint: .isDirectory)
            if request.tool == .developer {
                func marker(_ entry: String) -> Bool {
                    var s = stat()
                    return fstatat(fd, entry, &s, AT_SYMLINK_NOFOLLOW) == 0 && s.regular && !s.placeholder
                }
                if let markers = Rules.artifacts[name], markers.contains(where: marker) {
                    queue(url, .build, dir.lastPathComponent + " / " + name)
                    return
                }
                if name == ".dart_tool" && marker("pubspec.yaml") {
                    queue(url.appending(path: "build"), .build, dir.lastPathComponent + " / .dart_tool/build")
                    return
                }
                if name == "node_modules" && marker("package.json") {
                    for part in [".cache", ".vite"] {
                        queue(url.appending(path: part), .build, dir.lastPathComponent + " / node_modules/" + part)
                    }
                    return
                }
                if name == ".angular" && marker("angular.json") {
                    queue(url.appending(path: "cache"), .build, dir.lastPathComponent + " / .angular/cache")
                    return
                }
            }
            if name.hasPrefix(".") || ["node_modules", "vendor", "Pods", "Library", "Applications"].contains(name)
                || Protection.packages.contains(url.pathExtension.lowercased())
            {
                return
            }
            if request.tool == .smart
                && (Protection.sensitiveData(name) || request.running.contains(name.lowercased()))
            {
                return
            }
            if depth == 0 && request.tool == .installers {
                work.append(.installers(url, child))
            } else {
                try discover(url, info: child, parent: fd, depth: depth + 1)
            }
        }
        if !read {
            if depth == 0 && request.tool != .smart { throw ScanError.unreadable }
            report.skip(dir.path, "读取目录时发生错误")
        }
    }

    func matches(_ name: String) -> Bool {
        if request.tool == .smart { return Rules.oldLog(name) }
        guard request.tool == .installers, !name.hasPrefix("."), let dot = name.lastIndex(of: ".") else {
            return false
        }
        let ext = name[name.index(after: dot)...].lowercased()
        return ext == "zip" || Rules.installerTypes.contains(ext)
    }
}
