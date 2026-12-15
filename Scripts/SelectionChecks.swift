import AppKit
import IsleCore

// Exercise the same @MainActor state used by the SwiftUI views without clicking
// or modifying a running copy of the application.
@main enum SelectionChecks {
    @MainActor static func main() async throws {
        let fm = FileManager.default
        let root = URL(filePath: fm.currentDirectoryPath).appending(
            path: ".build/choices-" + UUID().uuidString,
            directoryHint: .isDirectory)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let first = root.appending(path: "A.pkg")
        let second = root.appending(path: "B.dmg")
        try Data([1]).write(to: first)
        try Data([2]).write(to: second)
        let model = Model()
        let job = Job(.installers)
        func verify(_ condition: Bool, _ title: String) {
            guard condition else {
                print("Failed: " + title)
                exit(1)
            }
            print("✓ " + title)
        }
        model.scan(job, root: root)
        await job.task?.value
        verify(job.visible.count == 2 && job.chosen.isEmpty, "Installers start unchecked")
        guard let a = job.visible.first(where: { $0.id == first.path }) else { exit(1) }
        job.toggle(a, on: true)
        job.query = "B.dmg"
        verify(job.visible.count == 1 && job.chosen.map(\.id) == [first.path], "Search does not alter the plan")
        job.show(.selected)
        verify(job.visible.map(\.id) == [first.path] && job.query.isEmpty, "Show selected resets the search")
        model.scan(job, root: root)
        await job.task?.value
        verify(job.chosen.map(\.id) == [first.path], "Preserve unchanged choices on rescan")
        try Data(repeating: 3, count: 20000).write(to: first)
        model.scan(job, root: root)
        await job.task?.value
        verify(job.chosen.isEmpty, "Changed entries lose their selection")
        model.scan(job, root: root)
        job.stop()
        await Task.yield()
        verify(job.report == nil && job.task == nil, "Cancelled jobs cannot overwrite the visible report")
    }
}
