import SwiftUI

struct SurfaceAnimation: View {
    let world: CoastWorld
    let dark: Bool
    let time: Double
    let pointer: CGPoint?
    let focus: CGPoint
    let hover: Bool
    let gust: Double
    let ripple: CGPoint?
    let sinceTap: Double
    let scanning, paused, moving: Bool

    var body: some View {
        Canvas { g, size in
            if moving {
                shimmer(&g, size)
                if let ripple, sinceTap < 1.4 { rings(&g, ripple) }
            }
            switch world {
            case .windmill: rotor(&g, size)
            case .lighthouse: light(&g, size)
            case .compass: if moving { bearing(&g, size) }
            case .harbor: if moving { gulls(&g, size) }
            case .observatory: if moving && !paused { stars(&g, size) }
            case .balloon: break
            }
        }
    }

    private func shimmer(_ g: inout GraphicsContext, _ size: CGSize) {
        let limit = world == .compass ? 0.31 : 0.425
        for i in 1...70 {
            let k = Double(i)
            let pulse = sin(time * 1.7 + k * 59)
            if pulse < 0.25 { continue }
            let x = size.width * (0.06 + limit * abs(sin(k * 137.67))) + cos(time * 0.7 + k) * 6
            let y = size.height * (0.67 + 0.31 * abs(cos(k * 47.2))) + sin(time * 1.12 + k) * 1.7
            let alpha = (pulse - 0.25) * (dark ? 0.48 : 0.94)
            g.strokeLine(.init(x: x - 4, y: y), .init(x: x + 4, y: y), .white.opacity(alpha), 1.1)
            if i % 5 == 0 { g.strokeLine(.init(x: x, y: y - 3), .init(x: x, y: y + 3), .white.opacity(alpha), 0.9) }
        }
    }

    private func rings(_ g: inout GraphicsContext, _ point: CGPoint) {
        for i in 0...2 {
            let age = sinceTap - Double(i) * 0.15
            guard age > 0 && age < 1 else { continue }
            let r = 75 * sqrt(age)
            g.stroke(
                Path(ellipseIn: .init(x: point.x - r, y: point.y - r * 0.26, width: r * 2, height: r * 0.52)),
                with: .color(.white.opacity(1 - age)), lineWidth: 1.7)
        }
    }

    private func rotor(_ g: inout GraphicsContext, _ size: CGSize) {
        let hub = CGPoint(x: focus.x, y: focus.y + (dark ? 0.009 * size.height : 0))
        let r = min(size.height * 0.229, size.width * 0.138)
        let boost = moving ? min(1, max(0, gust / 2.5)) : 0
        // A gust adds one quarter revolution, so the resting phase matches all four sails.
        let angle = 45 + time * 32 + 90 * (boost * boost * (3 - 2 * boost))
        var mill = g
        mill.translateBy(x: hub.x, y: hub.y)
        mill.scaleBy(x: r / 135, y: r / 135)
        mill.rotate(by: .degrees(angle))
        let outline = Color(hex: dark ? 0x292337 : 0x824319)
        let wood = Color(hex: dark ? 0xAC9178 : 0xFFDA93)
        for _ in 0..<4 {
            mill.rotate(by: .degrees(90))
            let lattice = Path(CGRect(x: -11, y: -134, width: 22, height: 104))
            mill.fill(lattice, with: .color(wood.opacity(0.18)))
            for x in [-11.0, 0, 11] {
                let a = CGPoint(x: x, y: -135)
                let b = CGPoint(x: x, y: x == 0 ? 0 : -29)
                mill.strokeLine(a, b, outline, x == 0 ? 5.5 : 3.2)
                mill.strokeLine(a, b, wood, x == 0 ? 3.2 : 1.6)
            }
            for i in 0...13 {
                let y = Double(i) * 8 - 134
                mill.strokeLine(.init(x: -12, y: y), .init(x: 12, y: y), outline, 2.3)
                mill.strokeLine(.init(x: -12, y: y - 0.6), .init(x: 12, y: y - 0.6), wood, 1.35)
            }
        }
        mill.disc(0, 0, 11, outline)
        mill.disc(0, 0, 8.5, wood)
        mill.disc(0, 0, 4.3, outline)
        mill.disc(-1, -1, 1.9, .white)
        if moving && (hover || gust < 2.5) {
            for i in 0..<10 {
                let k = Double(i)
                let travel = (time * 0.55 + k / 10).truncatingRemainder(dividingBy: 1)
                var leaf = g
                leaf.translateBy(x: hub.x + (travel - 0.5) * r * 2.8, y: hub.y + sin(k * 9 + time * 2) * r * 0.68)
                leaf.rotate(by: .radians(k + time * 3))
                leaf.opacity = sin(travel * .pi)
                leaf.fill(
                    Path(ellipseIn: .init(x: -6, y: -2.5, width: 12, height: 5)),
                    with: .color(i % 2 == 0 ? .mint : .yellow))
            }
        }
    }

    private func light(_ g: inout GraphicsContext, _ size: CGSize) {
        if dark {
            var plaque = g
            plaque.translateBy(x: size.width * 0.943, y: size.height * 0.513)
            plaque.rotate(by: .degrees(-3))
            plaque.draw(
                Text("潮汐观测站").font(.system(size: size.width * 0.010, weight: .bold, design: .serif))
                    .foregroundColor(Color(hex: 0x432614)), at: .zero)
        }
        guard moving else { return }
        g.translateBy(x: focus.x, y: focus.y)
        g.disc(0, 0, 12 + sin(time * 3) * 3, .yellow.opacity(0.22))
        let radius = size.width * 0.54
        let strong = scanning || gust < 2.8
        g.rotate(by: .degrees(-18 + sin(time * (strong ? 3 : 0.73)) * 22))
        var beam = Path()
        beam.addLines([.zero, .init(x: -radius, y: -65), .init(x: -radius, y: 65)])
        let alpha = strong ? 0.81 : dark ? 0.38 : 0.22
        g.addFilter(.blur(radius: 6))
        g.fill(
            beam,
            with: .linearGradient(
                Gradient(colors: [Color.yellow.opacity(alpha), .clear]),
                startPoint: .zero, endPoint: .init(x: -radius, y: 0)))
    }

    private func bearing(_ g: inout GraphicsContext, _ size: CGSize) {
        let angle = pointer.map { atan2($0.y - focus.y, $0.x - focus.x) } ?? time * 0.84
        let r = size.height * 0.142
        g.translateBy(x: focus.x, y: focus.y)
        g.scaleBy(x: 1.12, y: 0.94)
        g.rotate(by: .radians(angle))
        for i in 0..<21 {
            let a = Double(i) * 0.036
            g.disc(cos(a) * r, -sin(a) * r, 2.5, .yellow.opacity(1 - a * 1.35))
        }
        g.disc(r, 0, 4.2, .white)
        g.strokeLine(.zero, .init(x: r, y: 0), .white.opacity(0.78), 1.3)
    }

    private func gulls(_ g: inout GraphicsContext, _ size: CGSize) {
        let startled = gust < 3 ? sin(gust * .pi / 3) : 0
        for i in 0..<6 {
            let k = Double(i)
            let x = size.width * (0.71 + 0.14 * sin(time * 0.29 + k * 0.41)) + k * 10
            let y = size.height * (0.39 + k * 0.026 + 0.043 * sin(k * 12 + time)) - startled * (90 + k * 10)
            let wing = sin(time * 4.5 + k) * 5 - 2
            var bird = Path()
            bird.move(to: .init(x: x - 12, y: y + wing))
            bird.addQuadCurve(to: .init(x: x, y: y), control: .init(x: x - 6, y: y - 6))
            bird.addQuadCurve(to: .init(x: x + 12, y: y + wing), control: .init(x: x + 6, y: y - 6))
            g.stroke(bird, with: .color(.white.opacity(0.94)), lineWidth: 1.9)
        }
    }

    private func stars(_ g: inout GraphicsContext, _ size: CGSize) {
        let phase = (time * 0.43).truncatingRemainder(dividingBy: 1)
        let lens = CGPoint(x: size.width * 0.78, y: size.height * 0.211)
        let target = pointer ?? CGPoint(x: size.width * (0.54 + 0.15 * sin(time * 0.51)), y: size.height * 0.096)
        g.strokeLine(lens, target, .white.opacity(0.36), 1)
        let r = 5 + phase * 21
        g.stroke(
            Path(ellipseIn: .init(x: target.x - r, y: target.y - r, width: r * 2, height: r * 2)),
            with: .color(.white.opacity(1 - phase)), lineWidth: 1.6)
        g.disc(target.x, target.y, 2, .white)
        for i in 0...2 {
            let k = Double(i)
            let p = ((time + k * 1.6) / (hover ? 1.4 : 4.8)).truncatingRemainder(dividingBy: 1)
            let x = size.width * (0.93 - k * 0.12 - p * 0.28)
            let y = size.height * (0.02 + 0.23 * p)
            g.strokeLine(.init(x: x, y: y), .init(x: x + 44, y: y - 18), .white.opacity(sin(p * .pi) * 0.68), 1.35)
            g.disc(x, y, 2.4, .white.opacity(sin(p * .pi)))
        }
    }
}
