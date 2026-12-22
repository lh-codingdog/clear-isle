import Foundation

public enum Tool: String, Codable, CaseIterable, Sendable {
    case smart = "智能清理"
    case analysis = "空间分析"
    case apps = "应用卸载"
    case installers = "安装包清理"
    case developer = "开发清理"
}

public enum Category: String, Sendable, CaseIterable {
    case cache = "应用缓存"
    case browser = "浏览器缓存"
    case renderer = "渲染缓存"
    case residual = "待核对缓存"
    case logs = "旧日志"
    case installer = "安装包"
    case developer = "工具缓存"
    case build = "构建缓存"
    case app = "应用程序"
    case related = "关联文件"
    case folder = "文件夹"
    case file = "文件"
}

public struct ScanRequest: Sendable {
    public let tool: Tool
    public let root: URL?
    public let excluded: Set<String>
    public let logDays: Int
    public let running: Set<String>
    public let ownBundle: String

    public init(
        _ tool: Tool, root: URL? = nil, excluded: Set<String> = [],
        logDays: Int = 7, running: Set<String> = [], ownBundle: String = "local.clearisle.mac"
    ) {
        self.tool = tool
        self.root = root?.standardizedFileURL
        self.excluded = excluded
        self.logDays = max(7, logDays)
        self.running = Set(running.map { $0.lowercased() })
        self.ownBundle = ownBundle.lowercased()
    }
}

struct Snapshot: Equatable, Sendable {
    let device: dev_t
    let inode: ino_t
    let digest: Int
    var bytes: Int64
    let newest: Int
    let complete: Bool
    let hasRepository: Bool
}

public struct Entry: Identifiable, Sendable {
    public let id: String
    public let url: URL
    public let name: String
    public let category: Category
    public var bytes: Int64 { snapshot.bytes }
    public var modified: Date { Date(timeIntervalSince1970: Double(snapshot.newest)) }
    public var complete: Bool { snapshot.complete }
    public let blocked: String?
    public let related: [Entry]
    var snapshot: Snapshot
    let owner: String?
    let parentApp: String?
    let lockRoot: URL?

    init(
        url: URL, name: String, category: Category, blocked: String?, related: [Entry], snapshot: Snapshot,
        owner: String?, parentApp: String?, lockRoot: URL? = nil
    ) {
        self.id = url.path
        self.url = url
        self.name = name
        self.category = category
        self.blocked = blocked
        self.related = related
        self.snapshot = snapshot
        self.owner = owner
        self.parentApp = parentApp
        self.lockRoot = lockRoot
    }

    public var individualOnly: Bool {
        category == .residual || category == .app
            || (category == .installer && url.pathExtension.lowercased() == "zip")
    }
    public var recommended: Bool {
        guard canSelect && !individualOnly else { return false }
        if category == .logs { return true }
        return [.cache, .browser, .renderer].contains(category) && modified.timeIntervalSinceNow <= -7 * 86400
    }
    public func sameSnapshot(as prior: Entry) -> Bool {
        id == prior.id && owner == prior.owner && category == prior.category && snapshot == prior.snapshot
    }
    public var canSelect: Bool { blocked == nil && category != .folder && category != .file }
}

public struct ScanNote: Sendable {
    public let path: String
    public let reason: String
}

public struct Report: Sendable {
    public internal(set) var entries: [Entry] = []
    public internal(set) var large: [Entry] = []
    public internal(set) var skipped = 0
    public internal(set) var inspected = 0
    public private(set) var notes: [ScanNote] = []

    mutating func skip(_ path: String, _ reason: String) {
        skipped += 1
        if notes.count < 24 { notes.append(ScanNote(path: path, reason: reason)) }
    }

    mutating func merge(_ output: Report) {
        entries.append(contentsOf: output.entries)
        large.append(contentsOf: output.large)
        skipped += output.skipped
        notes.append(contentsOf: output.notes.prefix(24 - notes.count))
    }
    public init() {}
}

public struct ScanProgress: Sendable {
    public let count: Int
    public let name: String
}

struct TrashLocation: Codable, Sendable {
    let path: String
    let device: dev_t
    let inode: ino_t
    let parent: ino_t
    let birth: Int
    let birthNanos: Int
}

public struct Outcome: Identifiable, Codable, Sendable {
    public var id: String { path }
    public let path: String
    public let bytes: Int64
    public let error: String?
    public var succeeded: Bool { error == nil }
    let location: TrashLocation?
    public var restoredAt: Date?
    public var canRestore: Bool { succeeded && location != nil && restoredAt == nil }
}

public struct Receipt: Identifiable, Codable, Sendable {
    public let id: UUID
    public let date: Date
    public let tool: Tool
    public var outcomes: [Outcome]
    public var moved: Int { outcomes.lazy.filter(\.succeeded).count }
    public var bytes: Int64 { outcomes.reduce(0) { $0 + ($1.succeeded ? $1.bytes : 0) } }
}

public enum ScanError: LocalizedError {
    case invalidRoot, unreadable, changed, blocked, appMoved, running, protected
    public var errorDescription: String? {
        switch self {
        case .invalidRoot: "请选择本地普通文件夹，避开系统目录、云端占位文件和符号链接。"
        case .unreadable: "无法读取此文件夹，请检查访问权限或选择其他文件夹。"
        case .changed: "文件已更改、被移动或无法完整读取，请重新扫描。"
        case .blocked: "项目受保护，已跳过。"
        case .appMoved: "应用未移入废纸篓，已保留关联文件。"
        case .running: "应用正在运行，请退出后重新扫描。"
        case .protected: "包含已忽略的路径，已跳过。"
        }
    }
}
