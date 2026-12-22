import Darwin
import Foundation

enum Protection {
    // Compile constant rules once. Retain fnmatch for wildcard syntax.
    private struct Patterns {
        let exact: Set<String>
        let globs: [String]

        init(_ patterns: [String]) {
            var names = Set<String>()
            var wildcards = [String]()
            for value in patterns {
                let pattern = value.lowercased()
                if pattern.contains(where: { "*?[\\".contains($0) }) {
                    wildcards.append(pattern)
                } else {
                    names.insert(pattern)
                }
            }
            exact = names
            globs = wildcards
        }

        func matches(_ name: String) -> Bool {
            exact.contains(name) || globs.contains { fnmatch($0, name, 0) == 0 }
        }
    }

    private static let critical = Patterns(MoleProtection.critical)
    private static let sensitive = Patterns(MoleProtection.sensitive)
    static let vendors: [([String], [String])] = MoleProtection.uninstallers.compactMap { rule in
        let parts = rule.lowercased().split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        return (parts[1].split(separator: ",").map(String.init), parts[2].split(separator: ",").map(String.init))
    }

    static func vendor(_ id: String, _ name: String) -> Bool {
        let bundle = id.lowercased()
        let lower = name.lowercased()
        return bundle.hasPrefix("com.microsoft.wdav") || bundle.hasPrefix("com.microsoft.defender")
            || vendors.contains { prefixes, names in
                prefixes.contains { bundle.hasPrefix($0) } || names.contains { lower.contains($0) }
            }
    }

    static func restrictApp(id: String, name: String, request: ScanRequest) -> String? {
        if id.lowercased() == request.ownBundle { return "清屿自身" }
        if id.lowercased().hasPrefix("com.apple.") || critical.matches(id.lowercased()) { return "系统保护" }
        if vendor(id, name) { return "请用官方卸载器" }
        if request.running.contains(id.lowercased()) { return "正在运行" }
        return nil
    }

    static func sensitiveData(_ name: String) -> Bool {
        let key = name.lowercased()
        return sensitive.matches(key) || critical.matches(key) || vendor(key, key)
    }

    static func validID(_ id: String) -> Bool {
        id.contains(".") && !id.hasPrefix(".") && !id.hasSuffix(".") && !id.contains("..")
            && id.utf8.allSatisfy {
                (48...57).contains($0) || (65...90).contains($0)
                    || (97...122).contains($0) || [45, 46, 95].contains($0)
            }
    }

    static func contains(_ parent: String, _ child: String) -> Bool {
        child == parent || child.hasPrefix(parent + "/")
    }

    static func excluded(_ path: String, by rules: Set<String>, includingChildren: Bool = true) -> Bool {
        rules.contains { contains($0, path) || (includingChildren && contains(path, $0)) }
    }

    static let packages: Set<String> = [
        "app", "framework", "bundle", "photoslibrary", "photolibrary", "musiclibrary", "appex", "plugin",
        "xcodeproj", "xcworkspace", "pages", "numbers", "key", "rtfd", "vmwarevm", "pvm", "utm", "sparsebundle",
    ]

    static func folderAllowed(_ url: URL, home: URL, readOnly: Bool) -> Bool {
        let path = url.path
        let banned = [
            "/System", "/private", "/Library", "/usr", "/bin", "/sbin", "/dev", "/etc", "/var",
            "/opt", "/cores", "/.Trash", home.path + "/.Trash", home.path + "/Library/CloudStorage",
            home.path + "/Library/Mobile Documents",
        ]
        if ["/", "/Users", "/Volumes"].contains(path) || banned.contains(where: { contains($0, path) }) {
            return false
        }
        if !readOnly
            && (path == home.path || contains("/Applications", path) || contains(home.path + "/Library", path))
        {
            return false
        }
        return !url.pathComponents.contains { packages.contains(($0 as NSString).pathExtension.lowercased()) }
    }
}
