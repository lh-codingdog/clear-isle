import IsleCore
import SwiftUI

struct LivingCoast: View {
    let model: Model
    let scene: Voyage
    let size: CGSize
    @Binding var dragDepth: Double
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @State private var basePan: Double?
    @State private var pointer: CGPoint?
    @State private var splash: CGPoint?
    @State private var tapped = Date.distantPast
    @State private var hovering = false
    @State private var gust = Date.distantPast
    @State private var movingFrom: CGPoint?
    @State private var moved = false
    @State private var tilt = 0.0
    @State private var pearlOpen = false
    @State private var epoch = Date.now

    private var dark: Bool { scheme == .dark }
    private var world: CoastWorld { CoastWorld(page: model.page) }
    private var interactive: Bool { model.page != .settings && model.page != .history }
    private var job: Job? { model.currentJob }
    private var depth: CGFloat { (scene.submerged ? 1 : 0) + dragDepth }
    private var width: CGFloat { size.width * 1.13 }
    private var offset: CGFloat { (size.width - width) * scene.pan }
    private var running: Bool { !reduced && phase == .active && interactive }
    private var active: Bool { job?.task != nil }
    private var position: CGPoint {
        let a = world.anchor
        return CGPoint(x: a.x * width, y: a.y * size.height)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                Image(nsImage: world.art(dark: dark)).resizable()
                    .frame(width: width, height: size.height)
                    .accessibilityHidden(true)
                if interactive {
                    backgroundGesture
                    TimelineView(.animation(minimumInterval: 1 / 30, paused: !running || scene.submerged)) { tick in
                        let t = running ? tick.date.timeIntervalSince(epoch) : 0
                        let elapsed = max(0, tick.date.timeIntervalSince(scene.departed))
                        let boat =
                            (moved ? nil : movingFrom) ?? scene.boatPosition(at: elapsed, moving: !reduced && !moved)
                        let balloon = (moved ? nil : movingFrom) ?? balloonPosition(t)
                        ZStack(alignment: .topLeading) {
                            SurfaceAnimation(
                                world: world, dark: dark, time: t, pointer: pointer,
                                focus: position, hover: hovering, gust: tick.date.timeIntervalSince(gust),
                                ripple: splash, sinceTap: tick.date.timeIntervalSince(tapped),
                                scanning: active, paused: model.statusPaused, moving: running
                            )
                            .frame(width: width, height: size.height)
                            .allowsHitTesting(false).accessibilityHidden(true)
                            if world == .lighthouse {
                                let forward = scene.boatPosition(at: elapsed + 0.05, moving: true).x >= boat.x
                                SailingBoat(
                                    time: t, dark: dark, forward: forward, wake: scene.sailing || movingFrom != nil,
                                    hover: hovering, heel: tilt
                                )
                                .frame(width: size.height * 0.167, height: size.height * 0.175)
                                .contentShape(Rectangle())
                                .gesture(objectDrag(boat, isBoat: true)).onHover { hovering = $0 }
                                .help("拖动帆船 · 点击抛锚或起航")
                                .accessibilityLabel(scene.sailing ? "抛锚" : "起航")
                                .accessibilityAddTraits(.isButton)
                                .accessibilityAction { toggleBoat(boat) }
                                .position(x: boat.x * width, y: (boat.y - 0.043) * size.height)
                            } else if world == .balloon {
                                Airship(time: t, dark: dark, hover: hovering, tilt: tilt)
                                    .frame(width: size.height * 0.425, height: size.height * 0.604)
                                    .contentShape(Capsule())
                                    .gesture(objectDrag(balloon, isBoat: false)).onHover { hovering = $0 }
                                    .help("拖动热气球 · 点击选择安装包文件夹")
                                    .accessibilityLabel("选择安装包文件夹").accessibilityAddTraits(.isButton)
                                    .accessibilityAction { activate() }
                                    .position(x: balloon.x * width, y: (balloon.y + 0.092) * size.height)
                            }
                        }.frame(width: width, height: size.height)
                    }
                    landmarks
                }
            }
            .frame(width: width, height: size.height)
            .offset(x: offset, y: -depth * size.height)
            .accessibilityHidden(scene.submerged)
            .allowsHitTesting(!scene.submerged)
            if interactive {
                ZStack(alignment: .topLeading) {
                    Image(nsImage: Art.reef).resizable().frame(width: width, height: size.height)
                        .brightness(dark ? -0.23 : 0).accessibilityHidden(true)
                    backgroundGesture
                    TimelineView(.animation(minimumInterval: 1 / 30, paused: !running || !scene.submerged)) { clock in
                        ReefSchool(
                            time: running ? clock.date.timeIntervalSince(epoch) : 0, cursor: pointer,
                            target: splash, fed: clock.date.timeIntervalSince(tapped),
                            palette: Page.navigation.firstIndex(of: model.page) ?? 0)
                    }.frame(width: width, height: size.height).allowsHitTesting(false).accessibilityHidden(true)
                    pearl
                }
                .frame(width: width, height: size.height)
                .offset(x: offset, y: (1 - depth) * size.height)
                .accessibilityHidden(!scene.submerged)
                .allowsHitTesting(scene.submerged)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading).clipped()
        .onChange(of: scene.submerged) { _, _ in
            pointer = nil
            splash = nil
            hovering = false
            pearlOpen = false
        }
        .onDisappear { dragDepth = 0 }
    }

    private var backgroundGesture: some View {
        Color.clear.frame(width: width, height: size.height).contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let point):
                    if scene.submerged || world == .compass || world == .observatory { pointer = point }
                case .ended: pointer = nil
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { value in
                        if basePan == nil { basePan = scene.pan }
                        let distance = value.translation
                        if abs(distance.width) > abs(distance.height) {
                            scene.pan = min(1, max(0, (basePan ?? 0.5) - distance.width / (width - size.width)))
                        } else {
                            dragDepth =
                                scene.submerged
                                ? max(-1, min(0, -distance.height / size.height))
                                : min(1, max(0, -distance.height / size.height))
                        }
                    }
                    .onEnded { value in
                        let d = value.translation
                        if hypot(d.width, d.height) < 5 {
                            splash = CGPoint(x: value.location.x - offset, y: value.location.y)
                            tapped = .now
                        }
                        let next = Voyage.dive(
                            from: scene.submerged, translation: d.height,
                            predicted: value.predictedEndTranslation.height, height: size.height)
                        withAnimation(reduced ? nil : .smooth(duration: 0.46)) {
                            if abs(d.height) > abs(d.width) { scene.submerged = next }
                            dragDepth = 0
                        }
                        basePan = nil
                    })
    }

    private var pearl: some View {
        let index = min(5, Page.navigation.firstIndex(of: model.page) ?? 0)
        let spots: [(Double, Double)] = [
            (0.77, 0.67), (0.27, 0.66), (0.65, 0.51), (0.48, 0.67), (0.29, 0.45), (0.73, 0.43),
        ]
        return Button {
            scene.foundPearl = true
            withAnimation(reduced ? nil : .spring(duration: 0.36)) { pearlOpen.toggle() }
        } label: {
            ZStack {
                Circle().fill(
                    RadialGradient(
                        colors: [.white, .mint, .blue], center: .topLeading, startRadius: 3, endRadius: 21)
                )
                .frame(width: 19, height: 19).shadow(color: .cyan, radius: 6)
                Circle().stroke(.white.opacity(0.7), lineWidth: 1).frame(width: 30, height: 30)
                if scene.foundPearl { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.black) }
            }.frame(width: 48, height: 48).contentShape(Circle())
        }.buttonStyle(.plain).help("拾取海底珍珠")
            .accessibilityLabel("海底珍珠")
            .overlay(alignment: .top) {
                if pearlOpen {
                    VStack(spacing: 7) {
                        Text(model.page.label + " · 珍珠 " + String(model.pearlCount) + "/6").font(.headline)
                        Text(world.tip).font(.callout).multilineTextAlignment(.center)
                    }.frame(width: 215).padding(14).foregroundStyle(.white)
                        .background(Color(hex: 0x053456).opacity(0.85), in: RoundedRectangle(cornerRadius: 18))
                        .offset(y: -88).allowsHitTesting(false)
                }
            }
            .position(x: width * spots[index].0, y: size.height * spots[index].1)
    }

    private func balloonPosition(_ t: Double) -> CGPoint {
        var p = scene.balloon ?? CGPoint(x: 0.764, y: 0.285)
        if movingFrom == nil && running {
            p.x += 0.022 * sin(t * 0.32)
            p.y += 0.024 * sin(t * 0.78)
        }
        return p
    }

    private func toggleBoat(_ p: CGPoint) {
        scene.boat = Voyage.berth(p)
        scene.sailing.toggle()
        scene.departed = .now
    }

    private func objectDrag(_ origin: CGPoint, isBoat: Bool) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                if movingFrom == nil { movingFrom = origin }
                guard let start = movingFrom else { return }
                let d = value.translation
                guard moved || hypot(d.width, d.height) > 4 else { return }
                moved = true
                let next = CGPoint(x: start.x + d.width / width, y: start.y + d.height / size.height)
                if isBoat { scene.boat = Voyage.berth(next) } else { scene.balloon = Voyage.flight(next) }
                if !reduced { tilt = min(9, max(-9, value.velocity.width * 0.012)) }
            }
            .onEnded { value in
                if !moved && hypot(value.translation.width, value.translation.height) < 5 {
                    if isBoat { toggleBoat(origin) } else { activate() }
                } else if isBoat {
                    scene.departed = .now
                }
                moved = false
                movingFrom = nil
                withAnimation(reduced ? nil : .spring(duration: 0.8, bounce: 0.54)) { tilt = 0 }
            }
    }

    private func activate() {
        guard !scene.submerged else { return }
        if world == .observatory {
            model.statusPaused.toggle()
            return
        }
        guard let job, job.task == nil else { return }
        switch world {
        case .lighthouse:
            if job.report != nil { job.showDetails = true } else { model.startSmart() }
        case .compass where job.report != nil:
            if job.detailsVisible { job.analysisView = job.analysisView == .map ? .list : .map }
            job.showDetails = true
        case .harbor where job.report == nil: model.scan(job)
        case .harbor:
            if job.detailsVisible { job.alphabetical.toggle() }
            job.showDetails = true
        case .windmill, .balloon, .compass: model.choose(job)
        case .observatory: break
        }
        scene.hidden = false
    }

    private var label: String {
        if active { return "正在扫描" }
        switch world {
        case .lighthouse: return job?.report == nil ? "智能扫描" : "查看结果"
        case .compass:
            if job?.report == nil { return "选择文件夹" }
            if job?.detailsVisible == false { return "查看结果" }
            return job?.analysisView == .map ? "查看列表" : "打开空间地图"
        case .harbor:
            if job?.report == nil { return "扫描应用" }
            if job?.detailsVisible == false { return "查看结果" }
            return job?.alphabetical == true ? "按占用排序" : "按名称排序"
        case .windmill: return "选择项目目录"
        case .balloon: return "选择文件夹"
        case .observatory: return model.statusPaused ? "继续采样" : "暂停采样"
        }
    }

    @ViewBuilder private var landmarks: some View {
        if world != .balloon {
            let lamp = world == .lighthouse
            Landmark(
                label: label, symbol: lamp ? "viewfinder" : "hand.tap",
                width: width * (lamp ? 0.073 : 0.18), height: size.height * (lamp ? 0.34 : 0.28), action: activate
            )
            .onHover { inside in
                if inside { gust = .now }
                if !lamp { hovering = inside }
            }
            .position(x: position.x, y: lamp ? size.height * 0.285 : position.y)
        }
    }
}
