import Foundation

#if SWIFT_PACKAGE
import Testing
@testable import IsleCore

@Test func scannerChecks() async throws {
    try await Checks.run()
}
#else
@main enum Runner {
    static func main() async {
        do { try await Checks.run() } catch {
            print("Test failed: \(error)")
            exit(1)
        }
    }
}
#endif

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

enum Checks {
    static func run() async throws {
        let fm = FileManager.default
        let fixture = URL(filePath: fm.currentDirectoryPath).appending(path: ".build/fixtures-" + UUID().uuidString)
        try fm.createDirectory(at: fixture, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: fixture) }
        var passed = 0
        func check(_ condition: Bool, _ label: String) throws {
            if !condition { throw Failure(label) }
            passed += 1
            print("✓ " + label)
        }
        @discardableResult
        func put(_ relative: String, days: Int = 0, data: Data = Data(repeating: 0xAB, count: 16384)) throws -> URL {
            let url = fixture.appending(path: relative)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url)
            if days > 0 {
                try fm.setAttributes(
                    [.modificationDate: Date(timeIntervalSinceNow: Double(-days * 86400))], ofItemAtPath: url.path)
            }
            return url
        }
        func app(_ name: String, _ id: String) throws {
            let plist = try PropertyListSerialization.data(
                fromPropertyList: ["CFBundleIdentifier": id], format: .xml, options: 0)
            try put("Apps/\(name).app/Contents/Info.plist", data: plist)
        }

        let scanner = Scanner(home: fixture, appRoots: [fixture.appending(path: "Apps")])
        try app("Example", "org.test.Example")
        try app("Protected", "com.apple.Example")
        try app("Official", "com.jamf.agent")
        try app("Running", "org.test.Running")
        try app("Isle", "local.clearisle.mac")
        try app("Bad", "../escape")
        try app("Secure", "com.1password.sample")
        try put("Library/Caches/org.test.Example/image")
        try put("Library/Caches/org.test.Example.helper/other")
        try put("Library/Caches/org.test.Running/image")
        try put("Library/Caches/com.1password.sample/secrets")
        try put("Library/Caches/Google/Chrome/Default/cache")
        let old = try put("Library/Logs/old.log", days: 10)
        try put("Library/Logs/recent.log", days: 2)
        try put("Library/Logs/personal.txt", days: 20)
        try put("Library/Logs/ChatGPT/preserved.log", days: 30)
        let running: Set<String> = ["org.test.Running", "com.google.Chrome"]
        let req = ScanRequest(.smart, running: running)
        let smart = try await scanner.scan(req)
        try check(smart.entries.filter { $0.category == .logs }.map(\.id) == [old.path], "Only expired eligible logs")
        try check(
            smart.entries.filter { $0.category == .cache && $0.canSelect }.map(\.name) == ["Example"],
            "Exact installed app cache, no broad or sensitive matches")
        try check(smart.entries.filter { $0.blocked == "正在运行" }.count == 2, "Running browsers and apps blocked")
        let later = try await scanner.scan(ScanRequest(.smart, logDays: 14))
        try check(!later.entries.contains { $0.category == .logs }, "Retention period applied")
        try check(
            later.entries.contains { $0.category == .browser && $0.canSelect }, "Closed browser available immediately"
        )
        let ignored = try await scanner.scan(
            ScanRequest(
                .smart, excluded: [old.path, fixture.appending(path: "Library/Caches/org.test.Example/image").path]))
        try check(
            !ignored.entries.contains { $0.id == old.path || $0.name == "Example" },
            "Ignore both item and protected child")
        let apps = try await scanner.scan(ScanRequest(.apps, running: running))
        try check(
            Set(apps.entries.filter(\.canSelect).map(\.name)) == ["Example", "Secure"],
            "Apple, self, malformed, vendor-managed and running apps not selectable")
        guard let example = apps.entries.first(where: { $0.name == "Example" }) else { throw Failure("No app") }
        try check(
            example.related.count == 1 && example.related.first?.url.lastPathComponent == "org.test.Example",
            "Exact bundle association")
        try check(apps.entries.first { $0.name == "Secure" }?.related.isEmpty == true, "Keep password manager data")
        let failedApp = await scanner.execute(
            [example] + example.related, request: ScanRequest(.apps), running: { [] },
            trash: { _ in throw Failure("Denied") })
        try check(
            failedApp.moved == 0 && failedApp.outcomes.last?.error == ScanError.appMoved.localizedDescription,
            "Failed app removal preserves its files")
        let active = await scanner.execute(
            [example], request: ScanRequest(.apps), running: { ["org.test.example"] }, trash: { _ in nil })
        try check(
            active.moved == 0 && active.outcomes.first?.error == ScanError.running.localizedDescription,
            "Recheck running applications")
        try app("Twin", "org.test.Example")
        let twins = try await scanner.scan(ScanRequest(.apps))
        try check(
            twins.entries.filter { ["Twin", "Example"].contains($0.name) }.allSatisfy { $0.related.isEmpty },
            "Duplicate app IDs preserve shared files")

        let dir = fixture.appending(path: "Downloads")
        let package = try put("Downloads/Sub/样本 1.DMG")
        let pkg = try put("Downloads/sample.pkg")
        try put("Downloads/document.zip")
        try put("Downloads/incomplete.dmg.download")
        try put("Downloads/Example.app/Contents/app.dmg")
        try put("Downloads/.hidden/hidden.dmg")
        try fm.createSymbolicLink(at: dir.appending(path: "alias.dmg"), withDestinationURL: pkg)
        try fm.createSymbolicLink(at: dir.appending(path: "escape"), withDestinationURL: fixture)
        let installReq = ScanRequest(.installers, root: dir)
        let packages = try await scanner.scan(installReq)
        try check(
            Set(packages.entries.map(\.id)) == [package.path, pkg.path],
            "Installer extensions, Unicode, bundles and symlinks")
        do {
            _ = try await scanner.scan(ScanRequest(.installers, root: dir.appending(path: "escape")))
            throw Failure("Symlink root was accepted")
        } catch ScanError.invalidRoot { try check(true, "Reject symlink root") }
        let analysis = try await scanner.scan(ScanRequest(.analysis, root: dir))
        try check(
            analysis.entries.allSatisfy { !$0.canSelect } && analysis.entries.count == 6,
            "Analysis stays read-only and ignores aliases")
        let readOnly = await scanner.execute(
            analysis.entries, request: installReq, running: { [] }, trash: { _ in nil })
        try check(readOnly.moved == 0, "Analysis entries cannot be moved")
        try put("Downloads/Sub/样本 1.DMG", data: Data(repeating: 2, count: 8192))
        let guarded = await scanner.execute(
            packages.entries, request: installReq, running: { [] }, trash: { _ in nil })
        try check(
            guarded.moved == 1 && guarded.outcomes.first(where: { $0.path == package.path })?.error != nil,
            "Detect changed files after preview")
        let guardedIgnore = await scanner.execute(
            packages.entries, request: ScanRequest(.installers, root: dir, excluded: [pkg.path]), running: { [] },
            trash: { _ in nil })
        try check(guardedIgnore.moved == 0, "Recheck ignores after preview")
        try fm.moveItem(at: pkg, to: dir.appending(path: "saved"))
        try fm.createSymbolicLink(at: pkg, withDestinationURL: old)
        let swapped = await scanner.execute(
            packages.entries, request: installReq, running: { [] }, trash: { _ in nil })
        try check(swapped.moved == 0, "Reject post-scan symlink swap")
        try put("Library/Caches/org.test.Example/image", data: Data(repeating: 3, count: 20000))
        let edited = await scanner.execute(
            smart.entries.filter { $0.name == "Example" }, request: req, running: { [] }, trash: { _ in nil })
        try check(edited.moved == 0, "Revalidate files nested in folders")

        let dev = fixture.appending(path: "Code")
        try put("Code/Project/package.json")
        try put("Code/Project/.next/file.cache")
        try put("Code/Project/node_modules/keep")
        try put("Code/Other/.next/not-a-project")
        try put("Code/Repo/Package.swift")
        try put("Code/Repo/.build/src/.git/HEAD")
        let projects = try await scanner.scan(ScanRequest(.developer, root: dev))
        try check(
            projects.entries.count == 1 && projects.entries.first?.url.lastPathComponent == ".next",
            "Project markers required and nested checkout protected")
        try check(projects.entries.first?.blocked != nil, "Recently changed builds locked")
        let media = try put("Space/sub/large.mov", data: Data(repeating: 0x77, count: 52_000_000))
        let spaceRoot = fixture.appending(path: "Space")
        try fm.linkItem(at: media, to: media.deletingLastPathComponent().appending(path: "hardlink.mov"))
        let breakdown = try await scanner.scan(ScanRequest(.analysis, root: spaceRoot))
        try check(
            breakdown.large.count == 1 && breakdown.large[0].bytes == breakdown.entries[0].bytes,
            "Large files and hard link deduplication")
        let hidden = try await scanner.scan(
            ScanRequest(.analysis, root: spaceRoot, excluded: [media.deletingLastPathComponent().path]))
        try check(hidden.entries.isEmpty && hidden.large.isEmpty, "Ignored directories absent from analysis")
        let peer = spaceRoot.appending(path: "another")
        try fm.createDirectory(at: peer, withIntermediateDirectories: true)
        try fm.linkItem(at: media, to: peer.appending(path: "other.mov"))
        let cross = try await scanner.scan(ScanRequest(.analysis, root: spaceRoot))
        try check(
            cross.large.count == 1 && cross.entries.count == 2
                && cross.entries.reduce(Int64(0)) { $0 + $1.bytes } == breakdown.entries[0].bytes
                && cross.entries.first?.name == "another",
            "Shared blocks across parallel directories are attributed once in path order")
        try fm.linkItem(at: media, to: spaceRoot.appending(path: "direct.mov"))
        let top = try await scanner.scan(ScanRequest(.analysis, root: spaceRoot))
        try check(
            top.large.count == 1 && top.large.first?.name == "direct.mov"
                && top.entries.reduce(Int64(0)) { $0 + $1.bytes } == breakdown.entries[0].bytes,
            "Top-level hard link takes precedence over child directories")
        let oldCopy = fixture.appending(path: "old-copy.log")
        try fm.linkItem(at: old, to: oldCopy)
        let changedLog = await scanner.execute(
            smart.entries.filter { $0.id == old.path }, request: req, running: { [] }, trash: { _ in nil })
        try check(changedLog.moved == 0 && changedLog.outcomes.count == 1, "Log linked after preview stays in place")
        try fm.removeItem(at: oldCopy)
        try put("Library/Caches/Homebrew/downloads/package")
        let toolReport = try await scanner.scan(ScanRequest(.smart))
        try check(
            toolReport.entries.contains { $0.category == .developer && !$0.canSelect },
            "Recently written tool caches protected")
        let many = Task.detached {
            while !Task.isCancelled { await Task.yield() }
            return try await scanner.scan(req)
        }
        many.cancel()
        do {
            _ = try await many.value
            throw Failure("Did not cancel")
        } catch is CancellationError { try check(true, "Cancellation") }
        let saved = try JSONEncoder().encode(guarded)
        let loaded = try JSONDecoder().decode(Receipt.self, from: saved)
        try check(
            loaded.moved == 1 && loaded.bytes == guarded.bytes && loaded.outcomes.count == 2,
            "Receipt preserves partial successes")

        try put("Library/Logs/demo.log.2.gz", days: 14)
        try put("Library/Logs/err.log.gz", days: 14)
        try put("Library/Logs/error.spin", days: 14)
        try put("Library/Logs/report.log.old.zip", days: 40)
        try put("Library/Logs/recent.log.1", days: 1)
        try put(".npm/_logs/debug.log", days: 10)
        let chrome = "Library/Application Support/Google/Chrome"
        try put(chrome + "/Profile 1/Code Cache/js/code")
        try put(chrome + "/Profile 1/Cache/Cache_Data/page")
        try put(chrome + "/Default/GPUCache/file")
        for path in [
            "Default/Local Storage/db", "Default/IndexedDB/content", "Default/Service Worker/CacheStorage/page",
            "Profile 1/Cookies", "Profile A/Code Cache/js/page", "Other/GPUCache/custom", "Default/History",
        ] {
            try put(chrome + "/" + path)
        }
        try app("Render", "org.test.Render")
        try put("Apps/Render.app/Contents/Frameworks/Electron Framework.framework/file")
        try put("Library/Application Support/Render/Code Cache/wasm/data")
        try put("Library/Application Support/Render/Local Storage/private")
        try put("Library/Application Support/Example/GPUCache/file")
        try put("Library/Caches/org.test.Render/pending/update")
        let residual = try put("Library/Caches/org.test.Gone/GPUCache/cache", days: 42)
        try fm.setAttributes(
            [.modificationDate: Date(timeIntervalSinceNow: -42 * 86400)],
            ofItemAtPath: residual.deletingLastPathComponent().path)
        try put("Library/Caches/org.test.Gone/Personal/document")
        try put("Library/Caches/org.test.Recent/GPUCache/cache")
        try put("Library/Caches/org.test.Alias/custom")
        try fm.createSymbolicLink(
            at: fixture.appending(path: "Library/Caches/org.test.Alias/GPUCache"),
            withDestinationURL: residual.deletingLastPathComponent())
        let expanded = try await scanner.scan(ScanRequest(.smart))
        let logNames = Set(expanded.entries.filter { $0.category == .logs }.map(\.name))
        try check(
            logNames == ["old.log", "demo.log.2.gz", "err.log.gz", "error.spin", "debug.log"],
            "Rotations, compression and age checks")
        let leaves = expanded.entries.filter { $0.id.hasPrefix(fixture.appending(path: chrome).path) }
        try check(
            Set(leaves.map { $0.url.lastPathComponent }) == ["GPUCache", "js", "Cache_Data"] && leaves.count == 3,
            "Recognized browser profiles only, no offline stores, personal data or sessions")
        try check(
            expanded.entries.filter { $0.category == .renderer }.map { $0.url.lastPathComponent } == ["wasm"],
            "Explicit Electron proof required for renderer caches")
        try check(
            !expanded.entries.contains { $0.id.hasSuffix("/org.test.Render") }, "Preserve pending installer updates")
        let stale = expanded.entries.filter { $0.category == .residual }
        try check(
            stale.count == 1 && stale[0].id == residual.deletingLastPathComponent().path
                && stale[0].individualOnly && !stale[0].recommended,
            "Only stale, generated orphan leaves require manual review")
        let again = try await scanner.scan(ScanRequest(.smart))
        try check(
            again.entries.map(\.id) == expanded.entries.map(\.id) && again.inspected == expanded.inspected,
            "Concurrent scans have stable order and counts")
        try check(Set(again.entries.map(\.id)).count == again.entries.count, "Each target is unique")
        let omitted = try await scanner.scan(
            ScanRequest(.smart, excluded: [fixture.appending(path: chrome + "/Profile 1").path]))
        try check(!omitted.entries.contains { $0.id.contains("/Profile 1/") }, "Browser profiles honor ignored paths")
        let rechecked = await scanner.execute(
            leaves, request: ScanRequest(.smart), running: { ["com.google.chrome"] }, trash: { _ in nil })
        try check(
            rechecked.moved == 0
                && rechecked.outcomes.allSatisfy { $0.error == ScanError.running.localizedDescription },
            "Browser opened after scan")
        try fm.createSymbolicLink(
            atPath: fixture.appending(path: chrome + "/SingletonLock").path, withDestinationPath: "missing-lock")
        let locked = try await scanner.scan(ScanRequest(.smart))
        try check(
            !locked.entries.filter { $0.category == .browser }.contains(where: \.canSelect),
            "Dangling Chromium locks still protect browser data")
        let acquired = await scanner.execute(
            leaves, request: ScanRequest(.smart), running: { [] }, trash: { _ in nil })
        try check(acquired.moved == 0, "Recheck lock at execution")
        try app("Reinstalled", "org.test.Gone")
        let regained = await scanner.execute(
            stale, request: ScanRequest(.smart), running: { [] }, trash: { _ in nil })
        try check(regained.moved == 0, "Reinstall after review protects orphan caches")
        try put("Code/Project/node_modules/.vite/index", days: 2)
        try put("Code/Project/node_modules/.cache/repository/.git/HEAD", days: 2)
        try put("Code/Project/node_modules/other/dependency")
        try put("Code/Other/node_modules/.cache/not-a-project")
        let vite = dev.appending(path: "Project/node_modules/.vite")
        try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -172800)], ofItemAtPath: vite.path)
        let extra = try await scanner.scan(ScanRequest(.developer, root: dev))
        try check(
            extra.entries.filter(\.canSelect).map(\.id) == [vite.path],
            "Keep dependencies and nested checkouts, target only rebuildable subfolders")
        try fm.moveItem(at: dev.appending(path: "Project/package.json"), to: dev.appending(path: "Project/renamed"))
        let after = await scanner.execute(
            extra.entries, request: ScanRequest(.developer, root: dev), running: { [] }, trash: { _ in nil })
        try check(after.moved == 0, "Missing project marker aborts cleanup")
        try put("ZipSource/Utility.app/Contents/Info.plist")
        try put("ZipSource/notes.txt")
        try put("ZipSource/Demo.pkg")
        let zipDir = fixture.appending(path: "Archives")
        try fm.createDirectory(at: zipDir, withIntermediateDirectories: true)
        func archive(_ name: String, _ entries: [String]) throws {
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/zip")
            process.currentDirectoryURL = fixture.appending(path: "ZipSource")
            process.arguments = ["-q", "-r", zipDir.appending(path: name).path] + entries
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus != 0 { throw Failure("Could not prepare test archive") }
        }
        try archive("utility.zip", ["Utility.app"])
        try archive("package.zip", ["Demo.pkg"])
        try archive("mixed.zip", ["Utility.app", "notes.txt"])
        try archive("notes.zip", ["notes.txt"])
        try put("Archives/bad.zip")
        let zips = try await scanner.scan(ScanRequest(.installers, root: zipDir))
        try check(
            Set(zips.entries.map(\.name)) == ["utility.zip", "package.zip"],
            "Only single-app and single-installer archives qualify")
        try check(
            zips.entries.allSatisfy { $0.individualOnly && !$0.recommended }, "ZIP archives cannot be bulk selected")

        if CommandLine.arguments.contains("--trash-smoke") {
            let tmp = try put("TrashSmoke/清屿测试-" + UUID().uuidString + ".pkg")
            let request = ScanRequest(.installers, root: tmp.deletingLastPathComponent())
            let preview = try await scanner.scan(request)
            guard preview.entries.map(\.id) == [tmp.path] else { throw Failure("Invalid test fixture") }
            let receipt = await scanner.moveToTrash(preview.entries, request: request, running: { [] })
            guard let item = receipt.outcomes.first, item.canRestore, let location = item.location else {
                throw Failure("Failed to trash generated fixture")
            }
            defer {
                if !fm.fileExists(atPath: tmp.path) {
                    try? fm.moveItem(at: URL(filePath: location.path), to: tmp)
                }
            }
            try check(!fm.fileExists(atPath: tmp.path), "Real Trash of a generated fixture")
            let replacement = Data("replacement".utf8)
            try replacement.write(to: tmp)
            do {
                try item.restore()
                throw Failure("Overwrote a replacement file")
            } catch RestoreError.occupied {
                try check(try Data(contentsOf: tmp) == replacement, "Undo cannot overwrite a replacement")
            }
            try fm.removeItem(at: tmp)
            try item.restore()
            try check(fm.fileExists(atPath: tmp.path), "Restore from real Trash")
            do {
                try item.restore()
                throw Failure("Restored twice")
            } catch RestoreError.unavailable { try check(true, "Reject stale undo") }
        }
        print("Passed \(passed) checks")
    }
}
