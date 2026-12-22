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
        let analysis = Job(.analysis)
        model.scan(analysis, root: root)
        await analysis.task?.value
        verify(analysis.changeTotal == nil, "First analysis has no comparison")
        let before = analysis.visible.reduce(Int64(0)) { $0 + $1.bytes }
        try Data(repeating: 9, count: 160000).write(to: first)
        model.scan(analysis, root: root)
        await analysis.task?.value
        let after = analysis.visible.reduce(Int64(0)) { $0 + $1.bytes }
        verify(after > before && analysis.changeTotal == after - before, "Rescan compares allocated bytes")
        analysis.growthOnly = true
        verify(analysis.visible.map(\.id) == [first.path], "Growth filter isolates changed item")
        let sub = root.appending(path: "Sub", directoryHint: .isDirectory)
        try fm.createDirectory(at: sub, withIntermediateDirectories: true)
        model.scan(analysis, root: sub)
        await analysis.task?.value
        verify(analysis.changeTotal == nil && !analysis.growthOnly, "Different root resets comparison")

        for tool in [Tool.apps, .developer, .installers, .analysis] {
            model.go(.tool(tool))
            verify(
                model.page == .tool(tool) && model.jobs[tool]?.task == nil, "Open \(tool.rawValue) without scanning")
        }
        let map = model.jobs[.analysis]!
        model.finishChoosing(map, url: root)
        let lastScan = map.token
        verify(map.detailsVisible && map.task != nil, "Choosing a folder opens the analysis panel")
        model.go(.tool(.analysis))
        verify(
            !map.detailsVisible && !model.scene.hidden && map.task != nil && map.token == lastScan,
            "Collapse to the analysis landing while its scan runs")
        await map.task?.value
        verify(
            !map.detailsVisible && map.root == root && map.visible.count == 3,
            "Analysis completes while collapsed")
        map.analysisView = .list
        map.query = "B.dmg"
        model.go(.tool(.analysis))
        verify(
            map.detailsVisible && !model.scene.hidden && map.token == lastScan && map.analysisView == .list
                && map.visible.map(\.id) == [second.path],
            "Reopen the same analysis results and search")
        map.query = ""
        model.finishChoosing(map, url: nil)
        verify(map.token == lastScan && map.visible.count == 3, "Cancel keeps the current map")
        model.go(.tool(.analysis))
        model.go(.status)
        model.finishChoosing(map, url: sub)
        verify(model.page == .status && map.token == lastScan, "Ignore late folder choices after switching scenes")
        model.go(.tool(.analysis))
        verify(
            !map.detailsVisible && !model.scene.hidden && map.token == lastScan,
            "Switching back keeps the landing")
        model.go(.tool(.analysis))
        verify(map.detailsVisible && map.token == lastScan, "Restore results after switching tools")
        model.invalidate(.analysis)
        model.finishChoosing(map, url: sub)
        verify(map.task == nil && model.jobs[.analysis]?.root == nil, "Discard stale folder panel responses")

        verify(
            Page.navigation.count == 8 && Set(Page.navigation).count == 8,
            "Six tools, history and settings have distinct destinations")
        for page in Page.navigation {
            model.go(page)
            let local = model.scene
            local.pan = 0.74
            local.submerged = true
            model.go(page)
            if let job = model.currentJob {
                verify(!local.hidden && !job.showDetails, "Keep the unscanned landing for " + page.label)
                job.report = Report()
                model.go(page)
                verify(job.detailsVisible, "Open existing results for " + page.label)
                model.go(page)
                verify(!job.detailsVisible && !local.hidden, "Return to the landing for " + page.label)
            } else if page == .status {
                verify(local.hidden, "Repeated activation collapses " + page.label)
                model.go(page)
            }
            verify(
                !local.hidden && model.page == page && model.scene === local && local.pan == 0.74 && local.submerged,
                "Repeated activation keeps the scene for " + page.label)
        }
        model.go(.tool(.smart))
        let sea = model.scene
        sea.boat = Voyage.berth(.init(x: 0.28, y: 0.71))
        sea.sailing = false
        sea.foundPearl = true
        model.go(.tool(.installers))
        let sky = model.scene
        sky.balloon = Voyage.flight(.init(x: 0.6, y: 0.36))
        verify(sky.boat == nil && !sky.foundPearl && model.pearlCount == 1, "Page-local objects and pearl collection")
        model.go(.tool(.smart))
        verify(
            model.scene.boatPosition(at: 900, moving: true) == sea.boat && model.scene.balloon == nil,
            "Anchoring preserves a dragged position across navigation")
        sea.reset()
        verify(
            !sea.moved && sea.sailing && sky.balloon != nil && sea.foundPearl,
            "Reset only affects the current camera and craft")
        let passage = (0...2000).map { sea.boatPosition(at: Double($0) / 10, moving: true) }
        verify(
            passage.allSatisfy { (0.14...0.48).contains($0.x) && (0.65...0.74).contains($0.y) }
                && passage[1].x > passage[0].x && passage[80].x < passage[79].x,
            "Boat tacks before reaching the rocks")
        verify(
            sea.boatPosition(at: 100, moving: false) == sea.boatPosition(at: 0, moving: false),
            "Reduced motion keeps the ship still")
        let high = Voyage.flight(.init(x: -20, y: -30))
        let low = Voyage.berth(.init(x: 20, y: 20))
        verify(
            high.x > 0 && high.y > 0.25 && low.y < 0.77 && low.x <= Voyage.easternLimit(at: low.y),
            "Drags stay within sailing and flight limits")
        verify(
            Voyage.dive(from: false, translation: -235, predicted: -246, height: 648)
                && !Voyage.dive(from: true, translation: 222, predicted: 249, height: 648)
                && !Voyage.dive(from: false, translation: -3, predicted: -10, height: 648),
            "Dive, surface and reject accidental clicks")
    }
}
