import AppKit
import IsleCore
import SwiftUI

enum Page: Hashable {
    case tool(Tool)
    case history, settings, status
    static let navigation: [Page] = [
        .tool(.smart), .tool(.analysis), .tool(.apps), .tool(.installers),
        .tool(.developer), .status, .history, .settings,
    ]
    var label: String {
        switch self {
        case .status: "运行状态"
        case .tool(let tool): tool.rawValue
        case .history: "清理记录"
        case .settings: "设置"
        }
    }

    var symbol: String {
        switch self {
        case .status: "waveform.path.ecg"
        case .history: "clock.arrow.circlepath"
        case .settings: "gearshape"
        case .tool(.smart): "sparkles"
        case .tool(.analysis): "chart.pie"
        case .tool(.apps): "square.stack.3d.up"
        case .tool(.installers): "shippingbox"
        case .tool(.developer): "terminal"
        }
    }
}

extension Tool {
    var subtitle: String {
        switch self {
        case .smart: "查找应用缓存、浏览器缓存和过期日志"
        case .analysis: "查看文件夹占用，定位大文件"
        case .apps: "移除应用和关联文件"
        case .installers: "查找下载后留存的安装包"
        case .developer: "清理工具缓存与项目构建文件"
        }
    }
}

struct Volume {
    var name = "Macintosh HD"
    var total: Int64 = 0
    var free: Int64 = 0
    var fraction: Double { total > 0 ? Double(total - free) / Double(total) : 0 }
    init() {
        if let disk = try? FileManager.default.homeDirectoryForCurrentUser.resourceValues(
            forKeys: [.volumeNameKey, .volumeAvailableCapacityKey, .volumeTotalCapacityKey])
        {
            name = disk.volumeName ?? name
            total = Int64(disk.volumeTotalCapacity ?? 0)
            free = min(total, Int64(disk.volumeAvailableCapacity ?? 0))
        }
    }
}

extension Int64 {
    var storage: (String, String) {
        let units = ["B", "KB", "MB", "GB", "TB", "PB"]
        var value = Double(self)
        var i = 0
        while value >= 1000 && i < units.count - 1 {
            value /= 1000
            i += 1
        }
        return (String(format: i == 0 ? "%.0f" : "%.1f", value), units[i])
    }
    var sizeText: String {
        let (n, u) = storage
        return n + " " + u
    }
}
extension String {
    var shortPath: String { (self as NSString).abbreviatingWithTildeInPath }
}

enum Scope: String {
    case all = "全部"
    case available = "可批量选择"
    case review = "需逐项确认"
    case locked = "暂不可选"
    case selected = "已选项目"
}

@Observable @MainActor
final class Job {
    let tool: Tool
    var root: URL?
    var trail: [URL] = []
    var task: Task<Void, Never>?
    var token = UUID()
    var report: Report?
    var issue: String?
    var progress: ScanProgress?
    var selection: Set<String> = []
    var expanded: Set<String> = []
    var scope = Scope.all
    var duration = 0.0
    var showDetails = false
    var hasDetails: Bool { report != nil || task != nil || issue != nil || root != nil }
    var detailsVisible: Bool { showDetails && hasDetails }
    var query = ""
    var filter: IsleCore.Category?
    var alphabetical = false
    enum AnalysisView { case map, list, large }
    var analysisView = AnalysisView.map
    var largeFiles: Bool { analysisView == .large }
    var changes: [String: Int64] = [:]
    var changeTotal: Int64?
    var growthOnly = false
    var scannedAt: Date?
    var comparable: Bool { tool == .analysis || tool == .apps || tool == .smart }

    func compare(_ current: Report, with prior: Report?) {
        changes.removeAll()
        changeTotal = nil
        guard comparable, let prior, prior.skipped == 0, current.skipped == 0 else { return }
        let old = Dictionary(prior.entries.map { ($0.id, $0.bytes) }, uniquingKeysWith: max)
        for entry in current.entries {
            let delta = entry.bytes - (old[entry.id] ?? 0)
            if delta != 0 { changes[entry.id] = delta }
        }
        changeTotal = current.entries.reduce(Int64(0)) { $0 + $1.bytes } - old.values.reduce(0, +)
    }
    var minMB = 100

    init(_ tool: Tool) { self.tool = tool }

    var visible: [Entry] {
        guard let report else { return [] }
        let large = largeFiles && tool == .analysis
        var rows = large ? report.large.filter { $0.bytes >= Int64(minMB) * 1_000_000 } : report.entries
        if !large && growthOnly { rows = rows.filter { changes[$0.id, default: 0] > 0 } }
        switch scope {
        case .all: break
        case .available: rows = rows.filter { $0.canSelect && !$0.individualOnly }
        case .locked: rows = rows.filter { !$0.canSelect }
        case .review: rows = rows.filter { $0.canSelect && $0.individualOnly }
        case .selected: rows = rows.filter { selection.contains($0.id) }
        }
        if let filter { rows = rows.filter { $0.category == filter } }
        if !query.isEmpty {
            rows = rows.filter {
                $0.name.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query)
            }
        }
        if alphabetical && !(tool == .analysis && analysisView == .map) {
            rows.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        } else if tool != .analysis {
            rows = rows.filter(\.canSelect) + rows.filter { !$0.canSelect }
        }
        return rows
    }

    var chosen: [Entry] {
        (report?.entries ?? []).filter { selection.contains($0.id) && $0.canSelect }
            .flatMap { [$0] + $0.related.filter { $0.canSelect && selection.contains($0.id) } }
    }

    func show(_ scope: Scope) {
        self.scope = self.scope == scope ? .all : scope
        growthOnly = false
        query = ""
        filter = nil
    }

    func toggle(_ item: Entry, on: Bool) {
        guard item.canSelect else { return }
        if on {
            selection.insert(item.id)
        } else {
            selection.remove(item.id)
            selection.subtract(item.related.map(\.id))
            if selection.isEmpty && scope == .selected { scope = .all }
        }
    }

    func stop() {
        token = UUID()
        task?.cancel()
        task = nil
        progress = nil
    }
}

struct Plan: Identifiable {
    let id = UUID()
    let tool: Tool
    let entries: [Entry]
}

@Observable @MainActor
final class Model {
    var page: Page = .tool(.smart)
    private let scenes = Dictionary(
        uniqueKeysWithValues: Page.navigation.map { ($0, Voyage(initialPan: $0 == .tool(.smart) ? 0.87 : 0.5)) })
    var scene: Voyage { scenes[page]! }
    var pearlCount: Int { scenes.values.filter(\.foundPearl).count }
    var statusPaused = false
    var jobs = Dictionary(uniqueKeysWithValues: Tool.allCases.map { ($0, Job($0)) })
    var currentJob: Job? {
        guard case .tool(let tool) = page else { return nil }
        return jobs[tool]
    }
    var volume = Volume()
    var confirmation: Plan?
    var movedCount = 0
    var moving = false
    var receipt: Receipt?
    private var pendingReceipt: Receipt?
    var history: [Receipt] = []
    var ignored: Set<String> = []
    var warning: String?
    var appearance: Int = 0 { didSet { defaults.set(appearance, forKey: "appearance") } }
    var logDays: Int = 7 {
        didSet {
            defaults.set(logDays, forKey: "logDays")
            invalidate(.smart)
        }
    }
    var selectLogs = true {
        didSet {
            defaults.set(selectLogs, forKey: "selectLogs")
            invalidate(.smart)
        }
    }
    var scheme: ColorScheme? { appearance == 1 ? .light : (appearance == 2 ? .dark : nil) }
    private let defaults = UserDefaults.standard

    init() {
        defaults.register(defaults: ["logDays": 7, "selectLogs": true])
        appearance = defaults.integer(forKey: "appearance")
        logDays = defaults.integer(forKey: "logDays")
        selectLogs = defaults.bool(forKey: "selectLogs")
        ignored = Set(defaults.stringArray(forKey: "ignored") ?? [])
        if let saved = defaults.data(forKey: "history") {
            history = (try? JSONDecoder().decode([Receipt].self, from: saved)) ?? []
        }
    }

    static func runningIDs() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier?.lowercased() })
    }

    func invalidate(_ tool: Tool) {
        jobs[tool]?.stop()
        jobs[tool] = Job(tool)
    }

    func ignore(_ path: String, adding: Bool) {
        if adding { ignored.insert(path) } else { ignored.remove(path) }
        defaults.set(Array(ignored), forKey: "ignored")
        for tool in Tool.allCases {
            guard let job = jobs[tool] else { continue }
            if page == .tool(tool) { scan(job, root: job.root, keepTrail: true) } else { invalidate(tool) }
        }
    }

    func go(_ page: Page) {
        guard !moving, confirmation == nil else { return }
        if page == self.page {
            if page == .status {
                scene.hidden.toggle()
            } else if let job = currentJob {
                if scene.hidden {
                    scene.hidden = false
                } else if job.hasDetails {
                    job.showDetails.toggle()
                }
            }
            return
        }
        self.page = page
        if page == .tool(.smart) || page == .status { volume = Volume() }
    }

    func choose(_ job: Job) {
        // A click can be delivered while this single-window app is not key.
        let host = NSApp.mainWindow ?? NSApp.windows.first { $0.isVisible && $0.canBecomeMain }
        guard let window = host ?? NSApp.keyWindow,
            window.attachedSheet == nil, !moving, confirmation == nil
        else { return }
        if !NSApp.isActive { NSApp.activate() }
        window.makeKeyAndOrderFront(nil)
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.resolvesAliases = true
        panel.directoryURL = job.root ?? FileManager.default.homeDirectoryForCurrentUser
        panel.prompt = "扫描此文件夹"
        panel.beginSheetModal(for: window) { [weak self] response in
            self?.finishChoosing(job, url: response == .OK ? panel.url : nil)
        }
    }

    func finishChoosing(_ job: Job, url: URL?) {
        guard let url, jobs[job.tool] === job, page == .tool(job.tool),
            !moving, confirmation == nil, job.task == nil
        else { return }
        scan(job, root: url)
    }

    func scan(_ job: Job, root: URL? = nil, keepTrail: Bool = false) {
        let prior = job.root == root ? job.report : nil
        let previousChoices = prior == nil ? Set<String>() : job.selection
        let started = DispatchTime.now()
        job.stop()
        let id = job.token
        job.root = root
        if job.tool != .smart { job.showDetails = true }
        if !keepTrail { job.trail = [] }
        if job.largeFiles && prior == nil { job.analysisView = .map }
        job.growthOnly = false
        job.changes = [:]
        job.changeTotal = nil
        job.selection = []
        job.show(.all)
        job.issue = nil
        job.report = nil
        job.expanded = []
        let req = ScanRequest(job.tool, root: root, excluded: ignored, logDays: logDays, running: Self.runningIDs())
        let work = Task.detached(priority: .userInitiated) {
            try await IsleCore.Scanner().scan(req) { state in
                Task { @MainActor in
                    if job.token == id && job.task != nil && state.count > (job.progress?.count ?? 0) {
                        job.progress = state
                    }
                }
            }
        }
        job.task = Task {
            do {
                let report = try await withTaskCancellationHandler {
                    try await work.value
                } onCancel: {
                    work.cancel()
                }
                guard job.token == id else { return }
                job.compare(report, with: prior)
                job.scannedAt = .now
                job.report = report
                job.duration = Double(DispatchTime.now().uptimeNanoseconds - started.uptimeNanoseconds) / 1e9
                if let prior {
                    let previous = Dictionary(
                        prior.entries.flatMap { [$0] + $0.related }.map { ($0.id, $0) },
                        uniquingKeysWith: { a, _ in a })
                    var kept = Set<String>()
                    for item in report.entries where item.canSelect {
                        if let old = previous[item.id] {
                            if previousChoices.contains(item.id) && item.sameSnapshot(as: old) {
                                kept.insert(item.id)
                                for file in item.related where file.canSelect && previousChoices.contains(file.id) {
                                    if let prev = previous[file.id], file.sameSnapshot(as: prev) {
                                        kept.insert(file.id)
                                    }
                                }
                            }
                        } else if selectLogs && item.category == .logs {
                            kept.insert(item.id)
                        }
                    }
                    job.selection = kept
                } else if selectLogs {
                    job.selection = Set(report.entries.filter { $0.category == .logs && $0.canSelect }.map(\.id))
                }
            } catch {
                guard job.token == id else { return }
                if !(error is CancellationError) { job.issue = error.localizedDescription }
            }
            job.task = nil
            job.progress = nil
        }
    }

    func startSmart() {
        guard !moving, confirmation == nil else { return }
        guard page == .tool(.smart) else { return }
        if let job = jobs[.smart], job.task == nil { scan(job) }
    }

    func explore(_ item: Entry, in job: Job) {
        guard job.tool == .analysis, job.task == nil else { return }
        guard item.category == .folder else {
            NSWorkspace.shared.activateFileViewerSelecting([item.url])
            return
        }
        if let root = job.root { job.trail.append(root) }
        scan(job, root: item.url, keepTrail: true)
    }

    func perform(_ plan: Plan) {
        guard !moving, confirmation?.id == plan.id else { return }
        moving = true
        movedCount = 0
        let req = ScanRequest(plan.tool, excluded: ignored, logDays: logDays, running: Self.runningIDs())
        let root = jobs[plan.tool]?.root
        Task {
            let result = await IsleCore.Scanner().moveToTrash(
                plan.entries, request: req,
                running: {
                    await Model.runningIDs()
                },
                progress: { index in
                    if index.isMultiple(of: 16) || index == plan.entries.count || plan.entries.count < 100 {
                        Task { @MainActor in
                            if self.confirmation?.id == plan.id { self.movedCount = max(index, self.movedCount) }
                        }
                    }
                })
            history.insert(result, at: 0)
            history = Array(history.prefix(30))
            saveHistory()
            moving = false
            pendingReceipt = result
            confirmation = nil
            volume = Volume()
            for tool in Tool.allCases { invalidate(tool) }
            if let job = jobs[plan.tool] { scan(job, root: root) }
        }
    }

    func finishedReview() {
        if let pendingReceipt {
            receipt = pendingReceipt
            self.pendingReceipt = nil
        }
    }

    func restore(_ item: Outcome, in id: UUID) throws {
        guard let record = history.firstIndex(where: { $0.id == id }),
            let index = history[record].outcomes.firstIndex(where: { $0.id == item.id })
        else { throw RestoreError.unavailable }
        try history[record].outcomes[index].restore()
        history[record].outcomes[index].restoredAt = .now
        saveHistory()
        for tool in Tool.allCases {
            if page == .tool(tool), let job = jobs[tool] {
                scan(job, root: job.root, keepTrail: true)
            } else {
                invalidate(tool)
            }
        }
        volume = Volume()
    }

    func saveHistory() {
        if let data = try? JSONEncoder().encode(history) { defaults.set(data, forKey: "history") }
    }

    func showTrash() {
        if let url = URL(string: "trash://"), NSWorkspace.shared.open(url) { return }
        warning = "请从程序坞打开废纸篓。"
    }
}
