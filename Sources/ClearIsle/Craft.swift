import SwiftUI

extension GraphicsContext {
    mutating func strokeLine(_ a: CGPoint, _ b: CGPoint, _ color: Color, _ width: CGFloat) {
        var p = Path()
        p.move(to: a)
        p.addLine(to: b)
        stroke(p, with: .color(color), lineWidth: width)
    }

    mutating func disc(_ x: Double, _ y: Double, _ r: Double, _ color: Color) {
        fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(color))
    }

    mutating func polygon(_ points: [CGPoint], _ color: Color) {
        var p = Path()
        p.addLines(points)
        p.closeSubpath()
        fill(p, with: .color(color))
    }
}

struct SailingBoat: View {
    let time: Double
    let dark, forward, wake, hover: Bool
    let heel: Double

    var body: some View {
        Canvas { g, size in
            let scale = size.height / 115
            g.translateBy(x: size.width / 2, y: size.height * 0.746)
            g.scaleBy(x: forward ? scale : -scale, y: scale)
            for i in 0..<12 {
                let k = Double(i)
                let x = sin(time * 3 + k * 1.7) * 6
                g.strokeLine(
                    .init(x: x - 13 + k * 0.7, y: k * 2.2 + 3), .init(x: x + 12 - k * 0.55, y: k * 2.2 + 3),
                    Color(hex: 0xFFDB86).opacity((12 - k) * 0.044), 1.5)
            }
            if wake {
                for i in 0..<18 {
                    let d = (Double(i) / 18 + time * 0.63).truncatingRemainder(dividingBy: 1)
                    let y = sin(Double(i) * 13) * d * 5 + 1
                    g.strokeLine(
                        .init(x: -16 - d * 35, y: y), .init(x: -8 - d * 35, y: y), .white.opacity(1 - d), 1.4)
                }
            }
            g.rotate(by: .degrees(sin(time * 2.4) * 2.6 + heel))
            let wood = Color(hex: 0x5C3722)
            g.strokeLine(.init(x: -3, y: -73), .init(x: -3, y: -3), wood, 1.55)
            g.polygon(
                [.init(x: -3, y: -72), .init(x: -17, y: -69 + sin(time * 6) * 1.5), .init(x: -3, y: -65)],
                Color(hex: hover ? 0xFFAC22 : 0xEF4927))
            var sail = Path()
            sail.move(to: .init(x: -5, y: -64))
            sail.addQuadCurve(to: .init(x: -31, y: -12), control: .init(x: -25 - sin(time * 2) * 2, y: -40))
            sail.addLine(to: .init(x: -5, y: -15))
            sail.closeSubpath()
            var jib = Path()
            jib.move(to: .init(x: -1, y: -60))
            jib.addQuadCurve(to: .init(x: 28, y: -10), control: .init(x: 9, y: -25))
            jib.addLine(to: .init(x: -1, y: -13))
            jib.closeSubpath()
            for cloth in [sail, jib] {
                g.fill(
                    cloth,
                    with: .linearGradient(
                        Gradient(colors: [.white, Color(hex: dark ? 0xFFDDAB : 0xFFF3CB), Color(hex: 0xB7D6E0)]),
                        startPoint: .init(x: -17, y: -42), endPoint: .init(x: 13, y: -23)))
                g.stroke(cloth, with: .color(.white.opacity(0.9)), lineWidth: 0.8)
            }
            g.strokeLine(.init(x: -29, y: -10), .init(x: 27, y: -9), wood, 1)
            g.polygon(
                [.init(x: -29, y: -8), .init(x: 32, y: -9), .init(x: 23, y: 0), .init(x: -21, y: 0)],
                Color(hex: 0x103A58))
            g.strokeLine(.init(x: -29, y: -7), .init(x: 31, y: -8), .white, 3.5)
            g.strokeLine(.init(x: -23, y: -3), .init(x: 25, y: -4), Color(hex: 0xDB6A3C), 1.6)
            for i in -2...2 { g.disc(Double(i) * 6, -6, 0.95, wood) }
            if dark || hover {
                g.disc(-3, -66, 3.1, .yellow.opacity(0.4))
                g.disc(-3, -66, 1.6, .white)
            }
        }
        .shadow(color: .black.opacity(0.24), radius: 2, y: 1)
        .scaleEffect(hover ? 1.1 : 1, anchor: .bottom)
        .animation(.easeOut(duration: 0.22), value: hover)
    }
}

struct Airship: View {
    let time: Double
    let dark, hover: Bool
    let tilt: Double
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let swing = sin(time * 1.37) * 2.5 - tilt * 0.7
            ZStack(alignment: .top) {
                Canvas { g, size in
                    g.translateBy(x: w * 0.5, y: h * 0.67)
                    g.scaleBy(x: w / 250, y: h / 360)
                    let drift = sin(swing * .pi / 180) * 82
                    for n in [-1.0, 1.0] {
                        for x in [30.0, 53, 94] {
                            let endX = n * (x == 30 ? 21 : 34) - drift
                            let start = CGPoint(x: n * x, y: x == 94 ? -67 : -22)
                            let end = CGPoint(x: endX, y: 77)
                            g.strokeLine(start, end, Color(hex: 0x603820), 1.65)
                            g.strokeLine(start, end, Color(hex: 0xF7D28E), 0.66)
                        }
                    }
                    g.rotate(by: .degrees(swing))
                    let basket = Path(roundedRect: CGRect(x: -37, y: 76, width: 74, height: 38), cornerRadius: 9)
                    g.fill(
                        basket,
                        with: .linearGradient(
                            Gradient(colors: [Color(hex: 0xFFD892), Color(hex: 0xB7702C), Color(hex: 0x64331E)]),
                            startPoint: .init(x: -36, y: 95), endPoint: .init(x: 36, y: 95)))
                    g.stroke(basket, with: .color(Color(hex: 0x703F22)), lineWidth: 1.6)
                    for j in 0..<7 {
                        let y = Double(j) * 4.2 + 83
                        g.strokeLine(.init(x: -35, y: y), .init(x: 35, y: y), .black.opacity(0.24), 1)
                    }
                    for j in -6...6 {
                        let x = Double(j) * 5
                        g.strokeLine(.init(x: x, y: 80), .init(x: x, y: 112), .white.opacity(0.28), 2)
                    }
                    for i in -1...1 {
                        let x = Double(i) * 20
                        let y = i == 0 ? 48.0 : 60
                        g.fill(
                            Path(roundedRect: CGRect(x: x - 11, y: y, width: 22, height: 79 - y), cornerRadius: 2),
                            with: .color(Color(hex: i == 0 ? 0xD78B41 : 0xF1B66F)))
                        g.strokeLine(.init(x: x, y: y), .init(x: x, y: 77), .white.opacity(0.88), 3)
                        g.strokeLine(.init(x: x - 11, y: y + 6), .init(x: x + 11, y: y + 6), .white.opacity(0.82), 2)
                    }
                    g.strokeLine(.init(x: -39, y: 78), .init(x: 39, y: 78), Color(hex: 0x663215), 8)
                    g.strokeLine(.init(x: -39, y: 76), .init(x: 39, y: 76), Color(hex: 0xFFBE6F), 3)
                    for x in [-32.0, 32] { g.disc(x, 78, 4, Color(hex: 0xE69740)) }
                }
                Image(nsImage: Art.envelope).resizable()
                    .frame(width: w, height: h * 0.705)
                    .colorMultiply(dark ? Color(hex: 0xF39E60) : .white)
                    .overlay {
                        RadialGradient(
                            colors: [.yellow, .orange, .clear], center: UnitPoint(x: 0.5, y: 0.78),
                            startRadius: 1, endRadius: w * 0.44
                        )
                        .opacity((hover ? 0.85 : dark ? 0.64 : 0.19) + sin(time * 5) * 0.09)
                        .blendMode(.plusLighter)
                        .mask(Image(nsImage: Art.envelope).resizable())
                    }
            }
            .rotationEffect(.degrees(tilt + sin(time * 0.84) * 1.5), anchor: .init(x: 0.5, y: 0.34))
        }
        .shadow(color: .black.opacity(0.12), radius: 5, y: 4)
    }
}
