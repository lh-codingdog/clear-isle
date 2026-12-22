import SwiftUI

struct ReefSchool: View {
    let time: Double
    let cursor, target: CGPoint?
    let fed: Double
    let palette: Int
    private let colors = [0xFF8829, 0xFFE05E, 0x54E4EE, 0xFF647E, 0x91FABB, 0xC8ABFF]

    var body: some View {
        Canvas { g, size in
            for i in 0..<45 {
                let k = Double(i)
                let x = size.width * (0.5 + 0.43 * sin(47 * k)) + sin(1.8 * time + k) * 8
                let age = (time * 0.12 + k / 45).truncatingRemainder(dividingBy: 1)
                let y = (1 - age) * size.height
                let r = 1.7 + k.truncatingRemainder(dividingBy: 5)
                g.stroke(
                    Path(ellipseIn: .init(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                    with: .color(.white.opacity(sin(age * .pi) * 0.46)), lineWidth: 0.8)
                g.disc(x - r / 2, y - r / 2, 0.9, .white.opacity(0.72))
            }
            let pull = min(1, max(0, fed * 2.2)) * min(1, max(0, 4.5 - fed))
            if let target, pull > 0 {
                for j in 0..<9 {
                    let k = Double(j)
                    g.disc(target.x + sin(k * 17) * fed * 9, target.y + fed * (k * 2 + 5), 2, .yellow.opacity(pull))
                }
            }
            for i in 0..<18 {
                let k = Double(i)
                let angle = time * 0.43 + k * 0.29 + Double(palette)
                var x = size.width * (0.48 + sin(angle) * 0.29 + 0.021 * cos(k * 17))
                var y = size.height * (0.44 + sin(k * 11.7 + time * 0.68) * 0.12 + cos(k * 1.32) * 0.074)
                var facing = cos(angle)
                if let target, pull > 0 {
                    let tx = target.x + cos(angle * 4) * (k + 11) * 3
                    let ty = target.y + sin(angle * 4) * (k + 11) * 2 + fed * 8
                    facing = facing * (1 - pull) + pull * cos(angle * 4 + .pi / 2)
                    x += pull * (tx - x)
                    y += pull * (ty - y)
                } else if let cursor {
                    let dx = x - cursor.x
                    let dy = y - cursor.y
                    let distance = max(1, hypot(dx, dy))
                    let avoid = max(0, 102 - distance) / distance
                    x += dx * avoid
                    y += dy * avoid
                }
                var fish = g
                let scale = 0.5 + k / 24
                fish.translateBy(x: x, y: y)
                fish.scaleBy(x: (facing < 0 ? -1 : 1) * scale * (0.47 + 0.53 * abs(facing)), y: scale)
                fish.rotate(by: .degrees(sin(k + time * 2) * 7))
                drawFish(
                    &fish, tint: Color(hex: colors[(palette + i % 2) % colors.count]), tail: sin(time * 9 + k) * 4)
            }
        }
    }

    private func drawFish(_ fish: inout GraphicsContext, tint: Color, tail: Double) {
        fish.polygon([.init(x: -11, y: 0), .init(x: -24, y: tail - 8), .init(x: -22, y: tail + 8)], tint)
        fish.polygon([.init(x: -10, y: -6), .init(x: -6, y: -13), .init(x: 6, y: -6)], tint)
        var body = Path()
        body.move(to: .init(x: -16, y: 0))
        body.addCurve(to: .init(x: 16, y: 0), control1: .init(x: -5, y: -13), control2: .init(x: 10, y: -12))
        body.addCurve(to: .init(x: -16, y: 0), control1: .init(x: 10, y: 11), control2: .init(x: -7, y: 10))
        fish.fill(
            body,
            with: .linearGradient(
                Gradient(colors: [.white, tint, tint, .white.opacity(0.82)]),
                startPoint: .init(x: 0, y: -10), endPoint: .init(x: 0, y: 10)))
        fish.clip(to: body)
        for x in [-7.0, 3] { fish.strokeLine(.init(x: x, y: -9), .init(x: x + 2, y: 10), .white.opacity(0.88), 3.5) }
        fish.disc(10, -1, 2.5, .white)
        fish.disc(10, -1, 1.7, Color(hex: 0x073657))
        fish.disc(10.5, -1.6, 0.6, .white)
    }
}
