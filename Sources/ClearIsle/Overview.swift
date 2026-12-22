import IsleCore
import SwiftUI

struct IslandWindow: View {
    let model: Model
    static let platform: String = {
        var count = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &count, nil, 0)
        var chip = [CChar](repeating: 0, count: max(count, 1))
        let ok = sysctlbyname("machdep.cpu.brand_string", &chip, &count, nil, 0) == 0
        let name =
            ok ? String(decoding: chip.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }, as: UTF8.self) : ""
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let system = "macOS \(v.majorVersion).\(v.minorVersion)" + (v.patchVersion == 0 ? "" : ".\(v.patchVersion)")
        return name.hasPrefix("Apple") ? name + "   ·   " + system : system
    }()
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityReduceTransparency) private var solid
    @State private var dropping = false
    @State private var refreshed = 0
    @State private var showDisk = false
    @State private var dragDepth = 0.0
    private var scene: Voyage { model.scene }
    private var depth: Double { scene.submerged ? 1 + dragDepth : dragDepth }
    private var smart: Bool { model.page == .tool(.smart) }
    private var canDrop: Bool {
        model.page == .tool(.analysis) && !scene.submerged && !model.moving && model.confirmation == nil
    }
    private var canExplore: Bool { model.page != .history && model.page != .settings }
    private var dark: Bool { scheme == .dark }
    private var navy: Color { Color(hex: 0x053456) }

    private var openSky: Bool { model.currentJob?.detailsVisible == false }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let unit = min(112, max(80, min(size.width * 0.087, size.height * 0.155)))
            if let job = model.jobs[.smart] {
                ZStack {
                    LivingCoast(model: model, scene: scene, size: size, dragDepth: $dragDepth)
                        .id(model.page)
                        .frame(width: size.width, height: size.height)
                    VStack(spacing: 0) {
                        HStack(spacing: 13) {
                            Text("清屿").font(.system(size: 23, weight: .bold, design: .serif)).tracking(1.5)
                                .help(Self.platform)
                            if smart && job.detailsVisible && !scene.submerged && !scene.hidden {
                                Button("收起结果") { job.showDetails = false }
                                    .buttonStyle(.plain).font(.headline)
                            }
                            Spacer()
                            if canExplore {
                                if scene.moved && !scene.submerged {
                                    control("arrow.uturn.backward", "还原场景位置") { scene.reset() }
                                }
                                if !scene.submerged {
                                    control(scene.hidden ? "eye.slash" : "eye", scene.hidden ? "显示工具" : "隐藏工具，欣赏风景") {
                                        scene.hidden.toggle()
                                    }
                                }
                                Button {
                                    withAnimation(reduced ? nil : .smooth(duration: 0.64)) {
                                        scene.submerged.toggle()
                                    }
                                } label: {
                                    Label(
                                        scene.submerged ? "上浮" : "下潜",
                                        systemImage: scene.submerged ? "chevron.up" : "water.waves"
                                    )
                                    .font(.system(size: 13, weight: .semibold))
                                    .padding(.horizontal, 12).frame(height: 29)
                                    .background(
                                        (dark || scene.submerged ? Color.black : .white).opacity(0.34), in: Capsule())
                                }.buttonStyle(CoastButtonStyle()).help("拖动风景上下探索，左右平移")
                            }
                            control(dark ? "sun.max" : "moon.stars", dark ? "切换到日景" : "切换到夜景") {
                                model.appearance = dark ? 1 : 2
                            }
                            control("gearshape", "设置") { model.go(.settings) }
                            control("clock.arrow.circlepath", "清理记录") { model.go(.history) }
                        }
                        .foregroundStyle(dark || scene.submerged ? .white : navy)
                        .shadow(color: scene.submerged ? .black.opacity(0.8) : .clear, radius: 3)
                        .padding(.leading, 96).padding(.trailing, 25).frame(height: 48)
                        Spacer()
                        IslandDock(model: model, unit: openSky ? unit : min(unit, 80))
                            .padding(.bottom, openSky ? size.height * 0.065 : 15)
                    }
                    Group {
                        if smart && openSky {
                            VStack(alignment: .leading, spacing: unit * 0.2) {
                                HStack(spacing: 11) {
                                    Image(systemName: "internaldrive.fill")
                                    Text(model.volume.name).lineLimit(1)
                                    Button {
                                        model.volume = Volume()
                                        refreshed += 1
                                    } label: {
                                        Image(systemName: "arrow.clockwise")
                                            .font(.system(size: 16, weight: .medium))
                                            .rotationEffect(.degrees(reduced ? 0 : Double(refreshed) * 360))
                                            .animation(.easeOut(duration: 0.5), value: refreshed)
                                            .frame(width: 29, height: 29).contentShape(Rectangle())
                                    }.buttonStyle(.plain).help("刷新容量").accessibilityLabel("刷新容量")
                                }.font(.system(size: unit * 0.21, weight: .semibold))
                                overviewInfo(job, unit: unit)
                            }
                            .frame(width: min(size.width * 0.35, unit * 3.5), alignment: .leading)
                            .position(
                                x: size.width * 0.07 + min(size.width * 0.35, unit * 3.5) / 2, y: size.height * 0.343)
                        } else if openSky, let currentJob = model.currentJob {
                            toolLanding(currentJob)
                                .frame(width: 390, alignment: .leading)
                                .position(x: size.width * 0.07 + 195, y: size.height * 0.36)
                        } else {
                            let margin = min(48.0, size.width * 0.032)
                            let width = min(1080, max(684, size.width * 0.67))
                            let height = min(850, size.height - 168)
                            panel
                                .frame(width: width, height: height)
                                .foregroundStyle(Color.ink)
                                .background {
                                    let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
                                    shape.fill(.thinMaterial)
                                    shape.fill(Color.canvas.opacity(solid ? 1 : dark ? 0.65 : 0.66))
                                    shape.strokeBorder(.white.opacity(dark ? 0.18 : 0.78))
                                }
                                .shadow(color: .black.opacity(0.09), radius: 16, y: 8)
                                .position(x: margin + width / 2, y: (size.height - 64) / 2)
                        }
                    }
                    .opacity(scene.hidden ? 0 : max(0, 1 - depth * 2.3))
                    .allowsHitTesting(!scene.hidden && depth == 0)
                    .disabled(scene.hidden)
                    .accessibilityHidden(scene.hidden || scene.submerged)
                    .animation(reduced ? nil : .easeOut(duration: 0.25), value: scene.hidden)
                    if dropping {
                        RoundedRectangle(cornerRadius: 20).strokeBorder(.white, style: .init(lineWidth: 3, dash: [8]))
                            .padding(12).background(.black.opacity(0.2))
                        Label("松开以分析文件夹", systemImage: "folder").font(.title2)
                            .padding(24).background(.regularMaterial, in: Capsule())
                    }
                }
                .foregroundStyle(dark ? Color.white : navy)
                .frame(width: size.width, height: size.height).clipped()
                .animation(reduced ? nil : .easeInOut(duration: 0.26), value: model.page)
                .animation(reduced ? nil : .easeInOut(duration: 0.26), value: openSky)
                .onChange(of: model.page) { _, _ in dragDepth = 0 }
                .onChange(of: job.scannedAt) { _, _ in showDisk = false }
                .dropDestination(for: URL.self) { urls, _ in
                    guard canDrop else { return false }
                    guard let analysis = model.jobs[.analysis], urls.count == 1,
                        let url = urls.first, url.isFileURL,
                        url.hasDirectoryPath
                            || (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
                    else {
                        model.warning = "请拖入一个本地文件夹。"
                        return false
                    }
                    scene.hidden = false
                    model.scan(analysis, root: url)
                    return true
                } isTargeted: {
                    dropping = $0 && canDrop
                }
            }
        }
    }

    @ViewBuilder private var panel: some View {
        switch model.page {
        case .tool(let tool):
            if let job = model.jobs[tool] { ToolView(model: model, job: job).id(tool) }
        case .status: SystemStatus(model: model)
        case .history: HistoryView(model: model)
        case .settings: Preferences(model: model)
        }
    }

    func toolLanding(_ job: Job) -> some View {
        let copy: (detail: String, action: String, icon: String)
        switch job.tool {
        case .analysis:
            copy = ("拖入文件夹，查看空间地图和大文件。\n分析只读取文件信息。", "选择文件夹", "folder")
        case .installers:
            copy = ("查找 DMG、PKG、XIP 和安装归档。\n逐项核对后，再决定是否移入废纸篓。", "选择文件夹", "folder")
        case .developer:
            copy = ("检查开发工具缓存，或选择项目目录。\n最近一小时有更新的缓存会保留。", "扫描工具缓存", "terminal")
        case .apps:
            copy = ("查看应用占用，按需勾选关联缓存。\n保留文稿和偏好设置。", "扫描应用", "square.stack.3d.up")
        case .smart:
            copy = ("检查缓存和过期日志。", "智能扫描", "viewfinder")
        }
        return VStack(alignment: .leading, spacing: 18) {
            ToolArt(tool: job.tool)
            Text(job.tool.rawValue).font(.system(size: 35, weight: .bold))
            Text(copy.detail)
                .font(.system(size: 15, weight: .medium)).lineSpacing(5)
            HStack(spacing: 17) {
                Button {
                    if [.analysis, .installers].contains(job.tool) {
                        model.choose(job)
                    } else {
                        model.scan(job)
                    }
                } label: {
                    Label(copy.action, systemImage: copy.icon).font(.headline)
                        .padding(.horizontal, 25).frame(height: 44)
                        .foregroundStyle(dark ? navy : .white)
                        .background(dark ? Color.white : navy, in: Capsule())
                }.buttonStyle(CoastButtonStyle())
                if job.tool == .developer {
                    Button("选择项目目录") { model.choose(job) }.buttonStyle(.plain).font(.headline)
                } else if [.analysis, .installers].contains(job.tool) {
                    Button("扫描下载文件夹") {
                        model.scan(
                            job, root: FileManager.default.homeDirectoryForCurrentUser.appending(path: "Downloads"))
                    }.buttonStyle(.plain).font(.headline)
                }
            }.disabled(job.task != nil)
        }
    }

    @ViewBuilder func overviewInfo(_ job: Job, unit: CGFloat) -> some View {
        let disk = model.volume
        let busy = job.task != nil
        let report = job.report
        let total = showDisk ? nil : report?.entries.reduce(Int64(0)) { $0 + ($1.canSelect ? $1.bytes : 0) }
        if busy {
            Text("正在扫描").font(.system(size: unit * 0.45, weight: .bold))
            VStack(alignment: .leading, spacing: 7) {
                Text("已检查 \((job.progress?.count ?? 0).formatted()) 项").monospacedDigit()
                Text(job.progress?.name ?? "正在准备…").lineLimit(1).truncationMode(.middle)
            }.font(.system(size: 15, weight: .medium))
        } else if let issue = job.issue {
            Text("未能完成扫描").font(.title.bold())
            Text(issue).lineLimit(3)
        } else {
            let amount = (total ?? disk.free).storage
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(disk.total > 0 || total != nil ? amount.0 : "—")
                    .font(.system(size: unit * 0.68, weight: .bold, design: .rounded)).tracking(-1.6)
                    .contentTransition(.numericText())
                Text(amount.1).font(.system(size: unit * 0.32, weight: .semibold))
                Text(total == nil ? "可用" : "可选").font(.system(size: unit * 0.16, weight: .semibold))
                    .opacity(0.8)
            }.lineLimit(1).minimumScaleFactor(0.64)
            VStack(spacing: 9) {
                if let report, !showDisk {
                    HStack(spacing: 3) {
                        let available = report.entries.filter(\.canSelect).count
                        Text("共 \(report.entries.count) 项 · \(available) 项可选")
                        Spacer()
                        Button("重新扫描") { model.startSmart() }.buttonStyle(.plain)
                    }.font(.system(size: unit * 0.15, weight: .semibold))
                } else {
                    GeometryReader { bar in
                        Capsule().fill((dark ? Color.white : navy).opacity(0.16))
                            .overlay(alignment: .leading) {
                                Capsule().fill(dark ? Color.sea : Color(hex: 0x009FA5))
                                    .frame(width: bar.size.width * disk.fraction)
                            }
                    }.frame(height: unit * 0.089)
                    HStack {
                        Text("已用 " + (disk.total - disk.free).sizeText)
                        Spacer()
                        Text("共 " + disk.total.sizeText)
                    }.font(.system(size: unit * 0.15, weight: .semibold)).opacity(0.86)
                }
            }.frame(width: unit * 3.2)
        }
        HStack(spacing: 14) {
            Button {
                if busy { job.stop() } else { activate(job) }
            } label: {
                Label(
                    busy ? "停止扫描" : report != nil ? "查看结果" : job.issue == nil ? "智能扫描" : "重新扫描",
                    systemImage: busy ? "stop.fill" : report != nil ? "checklist" : "viewfinder"
                )
                .font(.system(size: unit * 0.195, weight: .semibold))
                .frame(width: unit * 1.87, height: unit * 0.535)
                .foregroundStyle(dark ? navy : .white)
                .background(dark ? Color.white : navy, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(CoastButtonStyle())
            .help(busy ? "停止本次扫描" : report != nil ? "查看各类占用并逐项核对" : "检查缓存和过期日志，不会自动删除文件")
            if report != nil {
                Button(showDisk ? "扫描概览" : "磁盘容量") {
                    withAnimation(reduced ? nil : .easeInOut(duration: 0.22)) { showDisk.toggle() }
                }.buttonStyle(.plain).font(.system(size: 13, weight: .semibold))
            }
        }
    }

    func activate(_ job: Job) {
        if job.report != nil { job.showDetails = true } else if job.task == nil { model.startSmart() }
    }

    func control(_ symbol: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 18, weight: .medium))
                .frame(width: 32, height: 32).contentShape(Circle())
                .shadow(color: (dark ? Color.black : .white).opacity(0.9), radius: 3)
        }.buttonStyle(CoastButtonStyle()).accessibilityLabel(name).help(name)
    }

}

private struct CoastButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var over = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .shadow(color: .black.opacity(over ? 0.19 : 0.08), radius: over ? 9 : 4, y: 3)
            .opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(reduced ? 1 : configuration.isPressed ? 0.97 : over ? 1.045 : 1)
            .onHover { over = $0 }.animation(.easeOut(duration: 0.16), value: over)
    }
}

struct Landmark: View {
    let label: String
    let symbol: String
    let width: CGFloat
    let height: CGFloat
    let action: () -> Void
    @State private var over = false

    var body: some View {
        Button(action: action) {
            Color.clear.frame(width: width, height: height).contentShape(Rectangle())
                .overlay(alignment: .top) {
                    if over {
                        Label(label, systemImage: symbol)
                            .font(.system(size: 12, weight: .semibold)).fixedSize()
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .foregroundStyle(.white).background(Color(hex: 0x053456).opacity(0.94), in: Capsule())
                            .offset(y: -28).allowsHitTesting(false)
                    }
                }
        }.buttonStyle(.plain).onHover { over = $0 }.animation(.easeOut(duration: 0.18), value: over)
            .accessibilityLabel(label)
    }
}
