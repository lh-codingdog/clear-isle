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
        .defaultSize(width: 1080, height: 648)
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .appSettings) {
                Button("设置…") { model.go(.settings) }.keyboardShortcut(",")
            }
            CommandMenu("前往") {
                ForEach(Array(Page.navigation.enumerated()), id: \.offset) { index, page in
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
    var body: some View {
        IslandWindow(model: model)
            .background(Color.canvas)
            .foregroundStyle(Color.ink)
            .tint(Color.sea)
            .ignoresSafeArea(.container, edges: .top)
            .sheet(item: $model.confirmation, onDismiss: model.finishedReview) { plan in
                Confirmation(model: model, plan: plan).interactiveDismissDisabled(model.moving)
            }
            .sheet(item: $model.receipt) { record in ReceiptView(model: model, receipt: record) }
            .alert("提示", isPresented: Binding(get: { model.warning != nil }, set: { if !$0 { model.warning = nil } }))
        {
            Button("好") { model.warning = nil }
        } message: {
            Text(model.warning ?? "")
        }
    }

}
