import IsleCore
import SwiftUI

@main
struct ClearIsleApp: App {
    @State private var model = Model()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        Window("清屿", id: "main") {
            Root(model: model)
                .frame(minWidth: 890, minHeight: 596)
                .preferredColorScheme(model.scheme)
                .onChange(of: phase) { _, phase in
                    if phase == .active { model.volume = Volume() }
                }
        }
        .defaultSize(width: 1016, height: 664)
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .appSettings) {
                Button("设置…") { model.go(.settings) }.keyboardShortcut(",")
            }
            CommandMenu("前往") {
                ForEach(Array(Root.navigation.enumerated()), id: \.offset) { index, page in
                    Button(page.label) { model.go(page) }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
                }
                Divider()
                Button("重新扫描") {
                    if case .tool(let tool) = model.page, let job = model.jobs[tool] {
                        model.scan(job, root: job.root, keepTrail: true)
                    }
                }.keyboardShortcut("r").disabled(!canReload)
            }
        }
    }

    var canReload: Bool {
        guard case .tool(let tool) = model.page, let job = model.jobs[tool] else { return false }
        return !model.moving && model.confirmation == nil && job.task == nil
            && (job.root != nil || ![.installers, .analysis].contains(tool))
    }
}

struct Root: View {
    @Bindable var model: Model
    static let navigation: [Page] = [
        .overview, .tool(.smart), .tool(.analysis), .tool(.apps),
        .tool(.installers), .tool(.developer), .history,
    ]
    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Color.edge.frame(width: 1)
            Group {
                switch model.page {
                case .overview: Overview(model: model)
                case .tool(let tool):
                    if let job = model.jobs[tool] { ToolView(model: model, job: job).id(tool) }
                case .history: HistoryView(model: model)
                case .settings: Preferences(model: model)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.canvas)
        .foregroundStyle(Color.ink)
        .tint(Color.sea)
        .ignoresSafeArea(.container, edges: .top)
        .sheet(item: $model.confirmation, onDismiss: model.finishedReview) { plan in
            Confirmation(model: model, plan: plan).interactiveDismissDisabled(model.moving)
        }
        .sheet(item: $model.receipt) { record in ReceiptView(model: model, receipt: record) }
        .alert("提示", isPresented: Binding(get: { model.warning != nil }, set: { if !$0 { model.warning = nil } })) {
            Button("好") { model.warning = nil }
        } message: {
            Text(model.warning ?? "")
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(nsImage: Art.icon).resizable().frame(width: 51, height: 51)
                Text("清屿").font(.system(size: 22, weight: .bold)).tracking(1)
            }.padding(.leading, 5).padding(.top, 45).padding(.bottom, 22)
            ForEach(Self.navigation.prefix(2), id: \.self) { page in NavItem(model: model, page: page) }
            Text("专项工具").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.faint)
                .padding(.leading, 14).padding(.top, 22).padding(.bottom, 6)
            ForEach(Self.navigation[2..<6], id: \.self) { page in NavItem(model: model, page: page) }
            Spacer(minLength: 16)
            NavItem(model: model, page: .history)
            NavItem(model: model, page: .settings)
        }.padding(.horizontal, 14).padding(.bottom, 22)
            .frame(width: 194).frame(maxHeight: .infinity).background(Color.rail)
    }
}

struct NavItem: View {
    let model: Model
    let page: Page
    @State private var hovering = false
    var selected: Bool { model.page == page }
    var body: some View {
        Button {
            model.go(page)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: page.symbol).symbolVariant(selected ? .fill : .none)
                    .font(.system(size: 16, weight: .medium)).frame(width: 21)
                Text(page.label).font(.system(size: 14, weight: selected ? .semibold : .medium))
                Spacer()
                if case .tool(let tool) = page, model.jobs[tool]?.task != nil {
                    ProgressView().controlSize(.small)
                }
            }
            .padding(.horizontal, 14).frame(height: 41)
            .foregroundStyle(selected ? Color.sea : Color(day: 0x435365, night: 0xC4D1DB))
            .background(
                selected ? Color.foam : hovering ? Color.sub.opacity(0.08) : .clear,
                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
            )
            .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hovering = $0 }
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
