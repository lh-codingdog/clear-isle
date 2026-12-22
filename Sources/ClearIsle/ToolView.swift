import IsleCore
import SwiftUI

struct ToolView: View {
    let model: Model
    @Bindable var job: Job
    var folderTool: Bool { [.analysis, .installers, .developer].contains(job.tool) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Heading(title: job.tool.rawValue)
                Spacer()
                if let delta = job.changeTotal {
                    Text("较上次 " + (delta == 0 ? "无变化" : (delta > 0 ? "+" : "−") + abs(delta).sizeText))
                        .lineLimit(1).font(.callout).foregroundStyle(Color.sub)
                        .help("同一范围两次完整扫描的总占用之差，包含新增和移除的项目")
                } else if let report = job.report, job.tool == .smart {
                    Text("已检查 \(report.inspected.formatted()) 项  ·  " + String(format: "%.2f 秒", job.duration))
                        .font(.system(size: 12)).foregroundStyle(Color.sub).monospacedDigit()
                }
                if job.task == nil {
                    if job.tool == .developer && job.root != nil {
                        Button("工具缓存") { model.scan(job) }.buttonStyle(ActionStyle())
                    }
                    if folderTool && (job.report != nil || job.root != nil || job.tool == .developer) {
                        Button {
                            model.choose(job)
                        } label: {
                            Label(job.tool == .developer ? "选择项目目录" : "更换文件夹", systemImage: "folder")
                        }.buttonStyle(ActionStyle())
                    }
                    if job.report != nil {
                        Button {
                            reload()
                        } label: {
                            Label("重新扫描", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(ActionStyle())
                    }
                }
            }
            if let root = job.root {
                HStack(spacing: 8) {
                    if !job.trail.isEmpty {
                        GlyphButton(symbol: "arrow.backward", label: "返回上一级") {
                            if let last = job.trail.popLast() { model.scan(job, root: last, keepTrail: true) }
                        }.disabled(job.task != nil)
                    }
                    Image(systemName: "folder.fill").foregroundStyle(Color.sea)
                    Text(root.path.shortPath).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    GlyphButton(symbol: "arrow.up.forward.square", label: "在访达中打开") { NSWorkspace.shared.open(root) }
                }.foregroundStyle(Color.sub).frame(height: 26)
            }
            if job.task != nil {
                running
            } else if let issue = job.issue {
                VStack(spacing: 20) {
                    Blank(symbol: "exclamationmark.triangle", title: "未能完成扫描", detail: issue)
                    Button("重试") { reload() }.buttonStyle(ActionStyle(primary: true))
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let report = job.report {
                Results(model: model, job: job, report: report)
            } else {
                landing
            }
        }.padding(.horizontal, 20).padding(.vertical, 16)
    }

    func reload() { model.scan(job, root: job.root, keepTrail: true) }

    private var running: some View {
        VStack(spacing: 16) {
            ProgressView().controlSize(.large).padding(22).background(Color.foam, in: Circle())
            Text("正在扫描").font(.system(size: 20, weight: .semibold))
            Text("已检查 \(job.progress?.count ?? 0) 项").foregroundStyle(Color.sea).monospacedDigit()
            Text(job.progress?.name ?? "正在准备…").lineLimit(1).truncationMode(.middle)
                .foregroundStyle(Color.sub).frame(width: 370)
            Button("停止扫描") { job.stop() }.buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var landing: some View {
        VStack(spacing: 16) {
            ToolArt(tool: job.tool)
            Text("扫描已停止").font(.title2.bold())
            Button("重新扫描") { reload() }.buttonStyle(ActionStyle(primary: true, large: true))
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct Results: View {
    let model: Model
    @Bindable var job: Job
    let report: Report
    var analysis: Bool { job.tool == .analysis }
    var detail: String {
        switch job.tool {
        case .analysis: "点击文件夹逐层查看，文件可在访达中定位"
        case .apps: "关联文件需单独勾选，应用文档与偏好设置会保留"
        case .smart: smartTip
        case .developer: job.root == nil ? "可选择项目目录，单独查找项目构建缓存" : "仅查找有项目配置文件的构建缓存"
        case .installers: "磁盘映像可能含个人文件，请先核对。ZIP 需单独勾选。"
        }
    }

    var smartTip: String {
        switch job.scope {
        case .locked: "运行中的应用会锁定缓存。退出应用后点「重新扫描」。"
        case .review: "未找到对应应用，只列出 30 天未更新的缓存子目录。请逐项核对。"
        case .available: "浏览器与应用下次打开时会重新生成缓存。工具缓存可能需要重新下载。"
        case .selected: "正在查看已选项目。取消勾选即可从本次清理中移除。"
        case .all: "保留近 \(model.logDays) 天的日志。点上方分类，可单独查看正在使用的缓存。"
        }
    }

    var body: some View {
        let rows = job.visible
        let chosen = job.chosen
        let relevant = report.entries.filter { analysis || $0.canSelect }
        let bytes = relevant.reduce(Int64(0)) { $0 + $1.bytes }
        VStack(alignment: .leading, spacing: 9) {
            if job.tool == .smart {
                SmartSummary(job: job, report: report)
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                    Text(smartTip).lineLimit(2)
                    Spacer(minLength: 0)
                    if report.skipped > 0 {
                        ScanNotes(report: report)
                    }
                }.font(.system(size: 12)).foregroundStyle(Color.sub)
            } else {
                HStack(spacing: 15) {
                    Image(systemName: Page.tool(job.tool).symbol).font(.system(size: 23, weight: .medium))
                        .foregroundStyle(Color.sea)
                        .frame(width: 48, height: 48).background(Color.foam, in: RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline, spacing: 9) {
                            Text(bytes.sizeText).font(.system(size: 22, weight: .bold, design: .rounded))
                            Text(analysis ? "共 \(relevant.count) 项" : "\(relevant.count) 项可选")
                                .font(.system(size: 13, weight: .medium)).foregroundStyle(Color.sea)
                        }
                        Text(detail).foregroundStyle(Color.sub).font(.system(size: 12)).lineLimit(2)
                    }
                    Spacer()
                    if report.skipped > 0 {
                        ScanNotes(report: report)
                    }
                }.padding(10).surface()
            }
            if report.entries.isEmpty {
                Blank(
                    symbol: "checkmark.circle", title: analysis ? "没有可显示的项目" : "没有找到可清理的项目",
                    detail: job.tool == .developer && job.root == nil
                        ? "也可以选择项目目录，检查单个项目的构建缓存。" : "可更换扫描范围或在设置中检查忽略列表。"
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                bar
                VStack(spacing: 0) {
                    if !analysis { selectRow(rows) }
                    if rows.isEmpty {
                        Blank(symbol: "magnifyingglass", title: "没有匹配的项目", detail: "试试其他关键词或筛选条件。")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if analysis && job.analysisView == .map {
                        SpaceMap(model: model, job: job, rows: rows)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(rows) { item in
                                    EntryRow(model: model, job: job, item: item, total: bytes)
                                    Divider().padding(.horizontal, 16)
                                }
                            }
                        }.id(
                            "\(job.scope.rawValue)-\(job.largeFiles)-\(job.filter?.rawValue ?? "")-\(job.alphabetical)"
                        )
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 15)).surface()
                if !analysis {
                    HStack {
                        Text("已选 \(chosen.count) 项").foregroundStyle(Color.sub)
                        Text(chosen.reduce(Int64(0)) { $0 + $1.bytes }.sizeText)
                            .font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(Color.sea)
                        if !chosen.isEmpty {
                            Button(job.scope == .selected ? "查看全部" : "查看已选") {
                                job.show(.selected)
                            }.buttonStyle(.plain).foregroundStyle(Color.sea)
                            Button("取消选择") {
                                job.selection.removeAll()
                                if job.scope == .selected { job.show(.all) }
                            }.buttonStyle(.plain).foregroundStyle(Color.sub)
                        }
                        Spacer()
                        Button {
                            model.confirmation = Plan(tool: job.tool, entries: chosen)
                        } label: {
                            Label(job.tool == .apps ? "检查卸载项" : "检查清理项", systemImage: "checklist")
                        }.buttonStyle(ActionStyle(primary: true, large: true)).disabled(chosen.isEmpty)
                    }
                }
            }
        }
    }

    private var bar: some View {
        HStack(spacing: 10) {
            if analysis {
                Picker("查看", selection: $job.analysisView) {
                    Text("空间地图").tag(Job.AnalysisView.map)
                    Text("列表").tag(Job.AnalysisView.list)
                    Text("大文件").tag(Job.AnalysisView.large)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 215)
                if job.largeFiles {
                    Picker("最小占用", selection: $job.minMB) {
                        ForEach([50, 100, 500, 1000], id: \.self) { mb in Text("≥ \(mb) MB").tag(mb) }
                    }.labelsHidden().frame(width: 112)
                }
            } else {
                let totals = Dictionary(grouping: report.entries, by: \.category).mapValues {
                    $0.reduce(Int64(0)) { $0 + $1.bytes }
                }
                let categories = IsleCore.Category.allCases.filter { totals[$0] != nil }
                if categories.count > 1 {
                    Picker("筛选", selection: $job.filter) {
                        Text("全部类别").tag(IsleCore.Category?.none)
                        ForEach(categories, id: \.self) { c in
                            Text(c.rawValue + " · " + (totals[c] ?? 0).sizeText).tag(Optional(c))
                        }
                    }.labelsHidden().frame(width: 190)
                } else {
                    Text(job.tool == .apps ? "已安装应用" : "扫描结果").font(.headline)
                }
            }
            if job.changeTotal != nil && !job.largeFiles && job.scope != .selected {
                Button {
                    job.growthOnly.toggle()
                } label: {
                    Image(
                        systemName: job.growthOnly
                            ? "chart.line.uptrend.xyaxis.circle.fill" : "chart.line.uptrend.xyaxis.circle"
                    )
                    .font(.system(size: 19)).foregroundStyle(job.growthOnly ? Color.sea : Color.sub)
                }.buttonStyle(.plain).help(job.growthOnly ? "显示全部变化" : "只看新增或占用增长的项目")
                    .accessibilityLabel(job.growthOnly ? "显示全部变化" : "只看新增或增长")
                    .accessibilityAddTraits(job.growthOnly ? .isSelected : [])
            }
            if !analysis && (job.scope != .all || job.growthOnly || job.filter != nil || !job.query.isEmpty) {
                Button("重置筛选") { job.show(.all) }.buttonStyle(.plain).foregroundStyle(Color.sea)
            }
            Spacer()
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.sub)
                TextField("搜索名称或路径", text: $job.query).textFieldStyle(.plain)
                if !job.query.isEmpty {
                    Button {
                        job.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Color.faint)
                    }.buttonStyle(.plain).accessibilityLabel("清空搜索")
                }
            }.padding(.horizontal, 10).frame(width: 185, height: 31).surface(9)
            if !analysis || job.analysisView != .map {
                Menu {
                    Picker("排序方式", selection: $job.alphabetical) {
                        Text("按占用从大到小").tag(false)
                        Text("按名称排序").tag(true)
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                }
                .menuStyle(.borderlessButton).fixedSize().help("排序方式")
            }
        }
    }

    func selectRow(_ rows: [Entry]) -> some View {
        let allowed = rows.filter { $0.canSelect && !$0.individualOnly }
        let selected = allowed.filter { job.selection.contains($0.id) }.count
        return HStack {
            if job.tool != .apps && job.scope != .locked && job.scope != .review {
                Button {
                    if selected == allowed.count {
                        job.selection.subtract(allowed.map(\.id))
                    } else {
                        job.selection.formUnion(allowed.map(\.id))
                    }
                    if job.scope == .selected && job.selection.isEmpty { job.show(.all) }
                } label: {
                    HStack(spacing: 9) {
                        Image(
                            systemName: selected == 0
                                ? "square" : selected == allowed.count ? "checkmark.square.fill" : "minus.square.fill"
                        )
                        .font(.system(size: 16)).foregroundStyle(selected == 0 ? Color.sub : .sea)
                        Text("全选可用项").help("只勾选当前列表中的可批量项目，不含需单独确认的项目。")
                    }
                }.buttonStyle(.plain).disabled(allowed.isEmpty)
            }
            Text("\(rows.count) 项").foregroundStyle(Color.sub)
            if job.tool == .smart && job.scope != .selected && allowed.contains(where: \.recommended) {
                Divider().frame(height: 13)
                Button("勾选建议项") { job.selection.formUnion(allowed.filter(\.recommended).map(\.id)) }
                    .buttonStyle(.plain).foregroundStyle(Color.sea)
                    .help("追加勾选当前列表中的旧日志，以及至少 7 天未更新的应用、浏览器和渲染缓存。")
            }
            Spacer()
            Text("磁盘占用").foregroundStyle(Color.sub).padding(.trailing, 76)
        }.font(.system(size: 12)).padding(.horizontal, 16).frame(height: 36).background(Color.rail)
    }
}

struct EntryRow: View {
    let model: Model
    @Bindable var job: Job
    let item: Entry
    let total: Int64
    @State private var hovered = false
    @State private var appImage: NSImage?
    var analysis: Bool { job.tool == .analysis }
    var expanded: Bool { job.expanded.contains(item.id) }
    var selected: Bool { job.selection.contains(item.id) }
    var symbol: String {
        switch item.category {
        case .app: "app.dashed"
        case .logs: "doc.text"
        case .cache: "externaldrive"
        case .renderer: "cpu"
        case .residual: "eye"
        case .browser: "globe"
        case .build, .developer: "terminal"
        case .installer: "shippingbox"
        case .folder: "folder.fill"
        default: "doc.fill"
        }
    }

    private func check(_ entry: Entry) -> some View {
        Toggle(
            entry.name, isOn: Binding(get: { job.selection.contains(entry.id) }, set: { job.toggle(entry, on: $0) })
        )
        .labelsHidden().toggleStyle(.checkbox).disabled(!entry.canSelect)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                if !analysis { check(item) }
                if let appImage {
                    Image(nsImage: appImage).resizable().frame(width: 34, height: 34)
                } else {
                    Image(systemName: symbol).font(.system(size: 17, weight: .medium))
                        .foregroundStyle(item.category == .folder ? Color.blue : Color.sea)
                        .frame(width: 34, height: 34).background(Color.rail, in: RoundedRectangle(cornerRadius: 9))
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(item.name).font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
                        if let blocked = item.blocked {
                            Text(blocked).foregroundStyle(Color.sub).font(.caption).fixedSize()
                        } else if item.individualOnly && job.tool != .apps {
                            Text("单独确认").font(.caption).foregroundStyle(Color.orange)
                        } else if job.tool == .smart {
                            Text(item.category.rawValue).font(.caption).foregroundStyle(Color.sea)
                        }
                    }
                    if analysis && !job.largeFiles {
                        GeometryReader { geo in
                            Capsule().fill(Color.rail).overlay(alignment: .leading) {
                                Capsule().fill(Color.mainGradient)
                                    .frame(width: geo.size.width * Double(item.bytes) / Double(max(1, total)))
                            }
                        }.frame(height: 5).padding(.top, 3)
                    } else {
                        Text(item.id.shortPath).font(.system(size: 11.5)).foregroundStyle(Color.sub)
                            .lineLimit(1).truncationMode(.middle)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).revealable(item.url)
                if !item.related.isEmpty {
                    Button {
                        if expanded { job.expanded.remove(item.id) } else { job.expanded.insert(item.id) }
                    } label: {
                        HStack(spacing: 5) {
                            Text("\(item.related.count) 项关联")
                            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        }.foregroundStyle(Color.sea).font(.caption)
                    }.buttonStyle(.plain)
                }
                VStack(alignment: .trailing, spacing: 4) {
                    Text((item.complete ? "" : "≥ ") + item.bytes.sizeText)
                        .font(.system(size: 13, weight: .medium)).monospacedDigit()
                    if let delta = job.changes[item.id], !job.largeFiles {
                        Text((delta > 0 ? "+" : "−") + abs(delta).sizeText)
                            .font(.caption).foregroundStyle(delta > 0 ? Color.orange : Color.sea)
                            .help("相对上次扫描的占用变化")
                    } else if !analysis && job.tool != .apps {
                        Text(item.modified, format: .dateTime.year().month(.twoDigits).day(.twoDigits))
                            .font(.system(size: 11)).foregroundStyle(Color.faint)
                            .help("最近更新 " + item.modified.formatted())
                    }
                }.frame(minWidth: 82, alignment: .trailing)
                HStack(spacing: 4) {
                    GlyphButton(symbol: "magnifyingglass", label: "在访达中显示") { reveal(item.url) }
                    if analysis {
                        if item.category == .folder {
                            GlyphButton(symbol: "chevron.right", label: "查看文件夹占用") { drill() }
                        } else {
                            Color.clear.frame(width: 28, height: 28)
                        }
                    } else {
                        Menu {
                            Button("在访达中显示") { reveal(item.url) }
                            Button("始终忽略此路径") { model.ignore(item.id, adding: true) }
                        } label: {
                            Image(systemName: "ellipsis").frame(width: 24, height: 24).contentShape(Rectangle())
                        }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("更多操作")
                    }
                }.frame(width: 62)
            }.padding(.horizontal, 16).frame(height: 65).contentShape(Rectangle())
                .onTapGesture {
                    if analysis {
                        if item.category == .folder { drill() } else { reveal(item.url) }
                    } else {
                        job.toggle(item, on: !selected)
                    }
                }
            if expanded {
                ForEach(item.related) { file in
                    HStack {
                        check(file).disabled(!selected)
                        Text(file.id.shortPath).lineLimit(1).truncationMode(.middle).help(file.id)
                        Spacer()
                        Text(file.blocked ?? file.bytes.sizeText)
                        GlyphButton(symbol: "magnifyingglass", label: "在访达中显示") { reveal(file.url) }
                    }.foregroundStyle(Color.sub).font(.caption).padding(.leading, 44).padding(.trailing, 14).padding(
                        .bottom, 9)
                }
            }
        }.background(selected ? Color.foam.opacity(0.4) : hovered ? Color.rail.opacity(0.55) : .clear)
            .onHover { hovered = $0 }
            .onAppear {
                if item.category == .app && appImage == nil { appImage = NSWorkspace.shared.icon(forFile: item.id) }
            }
    }

    func drill() {
        model.explore(item, in: job)
    }
}
