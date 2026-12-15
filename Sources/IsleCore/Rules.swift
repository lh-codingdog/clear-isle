import Foundation

enum Rules {
    // Paths are relative to ~/Library/Caches. Alternative browser channels have
    // separate owners: closing one must not unlock the others.
    static let browsers = [
        "Google/Chrome": ("Google Chrome", "com.google.Chrome"),
        "Google/Chrome Beta": ("Chrome Beta", "com.google.Chrome.beta"),
        "Google/Chrome Canary": ("Chrome Canary", "com.google.Chrome.canary"),
        "Google/Chrome Dev": ("Chrome Dev", "com.google.Chrome.dev"),
        "com.microsoft.edgemac": ("Microsoft Edge", "com.microsoft.edgemac"),
        "Microsoft Edge": ("Microsoft Edge", "com.microsoft.edgemac"),
        "Microsoft Edge Beta": ("Edge Beta", "com.microsoft.edgemac.Beta"),
        "company.thebrowser.Browser": ("Arc", "company.thebrowser.Browser"),
        "company.thebrowser.dia": ("Dia", "company.thebrowser.dia"),
        "BraveSoftware/Brave-Browser": ("Brave", "com.brave.Browser"),
        "Chromium": ("Chromium", "org.chromium.Chromium"),
        "com.vivaldi.Vivaldi": ("Vivaldi", "com.vivaldi.Vivaldi"),
        "Vivaldi": ("Vivaldi", "com.vivaldi.Vivaldi"),
        "com.operasoftware.Opera": ("Opera", "com.operasoftware.Opera"),
    ]
    static let profiles = [
        "Google/Chrome", "Google/Chrome Beta", "Google/Chrome Dev", "Google/Chrome Canary",
        "Microsoft Edge", "Microsoft Edge Beta", "BraveSoftware/Brave-Browser", "Chromium", "Vivaldi",
    ]
    static let renderers = [
        "Cache/Cache_Data": "网页缓存", "Code Cache/js": "脚本缓存", "Code Cache/wasm": "WebAssembly 缓存",
        "GPUCache": "图形缓存", "DawnGraphiteCache": "图形缓存", "DawnWebGPUCache": "图形缓存",
    ]
    static let tools = [
        "Library/Caches/Homebrew/downloads": "Homebrew 下载缓存",
        "Library/Caches/pip/http-v2": "pip 下载缓存",
        "Library/Caches/pip/http": "pip 旧版下载缓存",
        "Library/Caches/pip/wheels": "pip 构建缓存",
        "Library/Caches/go-build": "Go 构建缓存",
        "Library/Caches/Yarn/v6": "Yarn 模块缓存",
        "Library/Caches/org.swift.swiftpm/repositories": "SwiftPM 依赖缓存",
        "Library/Caches/org.swift.swiftpm/manifests": "SwiftPM 清单缓存",
        "Library/Caches/pypoetry/artifacts": "Poetry 构建缓存",
        "Library/Caches/pypoetry/cache": "Poetry 下载缓存",
        "Library/Caches/pdm/wheels": "PDM 构建缓存",
        "Library/Caches/pdm/http": "PDM 下载缓存",
        "Library/Caches/uv/archive-v0": "uv 依赖缓存",
        "Library/Caches/uv/wheels-v5": "uv 构建缓存",
        "Library/Developer/Xcode/DerivedData/ModuleCache.noindex": "Xcode 模块缓存",
        "Library/Developer/Xcode/DerivedData/SDKStatCaches.noindex": "Xcode SDK 缓存",
        ".npm/_cacache": "npm 下载缓存",
        ".cache/pip/http-v2": "pip 下载缓存",
        ".cache/pip/wheels": "pip 构建缓存",
        ".cache/uv/archive-v0": "uv 依赖缓存",
        ".cache/uv/wheels-v5": "uv 构建缓存",
        ".cache/go-build": "Go 构建缓存",
        ".cache/yarn/v6": "Yarn 模块缓存",
    ]
    static let artifacts = [
        ".next": ["package.json"], ".nuxt": ["package.json"], ".parcel-cache": ["package.json"],
        ".turbo": ["package.json", "turbo.json"], ".svelte-kit": ["package.json"],
        ".build": ["Package.swift"], ".pytest_cache": ["pyproject.toml", "requirements.txt", "pytest.ini"],
        ".mypy_cache": ["pyproject.toml", "requirements.txt"], ".ruff_cache": ["pyproject.toml", "ruff.toml"],
        ".vite": ["package.json"], ".astro": ["package.json"], ".zig-cache": ["build.zig"],
    ]
    static let installerTypes: Set<String> = ["dmg", "pkg", "mpkg", "xip"]

    static func hasBuildMarker(_ url: URL) -> Bool {
        let parent = url.deletingLastPathComponent()
        let dir = parent.lastPathComponent
        let leaf = url.lastPathComponent
        let base: URL
        let markers: [String]
        switch (dir, leaf) {
        case ("node_modules", ".cache"), ("node_modules", ".vite"):
            base = parent.deletingLastPathComponent()
            markers = ["package.json"]
        case (".angular", "cache"):
            base = parent.deletingLastPathComponent()
            markers = ["angular.json"]
        case (".dart_tool", "build"):
            base = parent.deletingLastPathComponent()
            markers = ["pubspec.yaml"]
        case (_, "Build"), (_, "Index.noindex"):
            base = parent
            markers = ["info.plist"]
        default:
            base = parent
            markers = artifacts[leaf] ?? []
        }
        return markers.contains { Disk.checked(base.appending(path: $0))?.regular == true }
    }

    static func profile(_ name: String) -> Bool {
        if name == "Default" { return true }
        let suffix = name.dropFirst(8)
        return name.hasPrefix("Profile ") && !suffix.isEmpty && suffix.utf8.allSatisfy { (48...57).contains($0) }
    }

    // A bounded grammar for rotations. Avoid matching backups such as notes.log.zip.
    static func oldLog(_ name: String) -> Bool {
        guard !name.hasPrefix(".") else { return false }
        var stem = name.lowercased()[...]
        if stem.hasSuffix(".gz") { stem = stem.dropLast(3) }
        guard let dot = stem.lastIndex(of: ".") else { return false }
        let suffix = stem[stem.index(after: dot)...]
        switch suffix {
        case "log", "ips", "crash", "spin", "hang", "diag": return true
        default:
            return stem[..<dot].hasSuffix(".log") && !suffix.isEmpty && suffix.count <= 10
                && suffix.utf8.allSatisfy { (48...57).contains($0) }
        }
    }
}
