import IsleCore
import SwiftUI

enum DockItem: String, CaseIterable, Identifiable {
    case smart = "清理"
    case analysis = "分析"
    case apps = "软件"
    case installers = "安装包"
    case developer = "开发"
    case status = "状态"

    var id: String { rawValue }
    var page: Page {
        switch self {
        case .smart: .tool(.smart)
        case .analysis: .tool(.analysis)
        case .apps: .tool(.apps)
        case .installers: .tool(.installers)
        case .developer: .tool(.developer)
        case .status: .status
        }
    }

    @MainActor private static let images = Dictionary(
        uniqueKeysWithValues: allCases.map { item in
            (item, Art.image("Dock" + String(describing: item).capitalized))
        })
    @MainActor var image: NSImage { Self.images[self] ?? Art.icon }
}

struct ToolArt: View {
    let tool: Tool
    var body: some View {
        let item = DockItem.allCases.first { $0.page == .tool(tool) }
        Image(nsImage: item?.image ?? Art.icon).resizable().scaledToFit().frame(width: 56, height: 56)
    }
}

struct IslandDock: View {
    let model: Model
    let unit: CGFloat
    @Environment(\.accessibilityReduceMotion) var reduced
    @Environment(\.accessibilityReduceTransparency) var solid
    @Environment(\.colorScheme) var scheme
    @State private var focus: DockItem?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(DockItem.allCases) { item in
                let active = focus == item
                let selected = model.page == item.page
                let hint = selected ? panelHint : nil
                Button {
                    model.go(item.page)
                } label: {
                    VStack(spacing: 5) {
                        Image(nsImage: item.image).resizable().scaledToFit()
                            .frame(width: unit * 0.64, height: unit * 0.64)
                            .shadow(color: Color.black.opacity(active ? 0.2 : 0.12), radius: 4, y: 4)
                            .scaleEffect(active && !reduced ? 1.19 : 1, anchor: .bottom)
                            .offset(y: active && !reduced ? -7 : 0)
                        Text(item.rawValue).font(.system(size: max(12, unit * 0.155), weight: .semibold))
                            .underline(active && !selected)
                            .foregroundStyle(selected ? Color.white : Color.primary)
                            .padding(.horizontal, 10).padding(.vertical, 2)
                            .background(selected ? Color(hex: 0x0B5369) : .clear, in: Capsule())
                    }
                    .frame(width: unit, height: unit * 1.08)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(hint ?? item.page.label).accessibilityLabel(item.page.label)
                .accessibilityHint(hint ?? "")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .onHover { inside in
                    if inside { focus = item } else if active { focus = nil }
                }
            }
        }
        .animation(reduced ? nil : .spring(duration: 0.27, bounce: 0.33), value: focus)
        .padding(.horizontal, unit * 0.23)
        .background {
            Rectangle().fill(.ultraThinMaterial).clipShape(Capsule())
            Capsule().fill(
                solid
                    ? Color.panel
                    : (scheme == .dark ? Color(hex: 0x072745).opacity(0.42) : Color(hex: 0xC1FAFA).opacity(0.5)))
            Capsule().strokeBorder(.white.opacity(scheme == .dark ? 0.32 : 0.76), lineWidth: 1.2)
        }
        .shadow(color: .black.opacity(0.13), radius: 12, y: 7)
    }

    private var panelHint: String? {
        if model.scene.hidden { return "显示工具" }
        if model.page == .status { return "收起面板" }
        guard let job = model.currentJob, job.hasDetails else { return nil }
        return job.detailsVisible ? "收起结果" : "展开结果"
    }
}
