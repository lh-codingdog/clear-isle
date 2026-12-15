import IsleCore
import SwiftUI

// Dedicated artwork for the four tools, rendered at the window's native scale.
struct ToolArt: View {
    let tool: Tool
    private func fade(_ a: Int, _ b: Int) -> LinearGradient {
        LinearGradient(colors: [Color(hex: a), Color(hex: b)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    var body: some View {
        ZStack {
            switch tool {
            case .analysis:
                Circle().trim(from: 0.02, to: 0.73)
                    .stroke(fade(0x7ADFFE, 0x2975EE), style: StrokeStyle(lineWidth: 15, lineCap: .butt))
                    .frame(width: 38, height: 38).rotationEffect(.degrees(4))
                    .shadow(color: Color.blue.opacity(0.25), radius: 3, y: 3)
                Circle().trim(from: 0.75, to: 0.995)
                    .stroke(fade(0x77F6E1, 0x0CBAB8), lineWidth: 15)
                    .frame(width: 38, height: 38).offset(x: 3, y: -3)
                    .shadow(color: Color.teal.opacity(0.22), radius: 2, y: 1)
            case .apps:
                RoundedRectangle(cornerRadius: 12).fill(fade(0xAD8AFF, 0x6756DC))
                    .frame(width: 42, height: 42).rotationEffect(.degrees(-13)).offset(x: -4, y: 2)
                RoundedRectangle(cornerRadius: 12).fill(fade(0xDDB8FF, 0x8464F6))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.42), lineWidth: 1))
                    .frame(width: 43, height: 43)
                    .overlay(
                        Image(systemName: "square.grid.2x2.fill").font(.system(size: 22)).foregroundStyle(.white)
                    )
                    .offset(x: 3, y: -3).shadow(color: Color.purple.opacity(0.24), radius: 3, y: 3)
                Circle().fill(fade(0xFF9389, 0xFF5068)).frame(width: 21, height: 21)
                    .overlay(Capsule().fill(.white).frame(width: 11, height: 3))
                    .overlay(Circle().stroke(.white, lineWidth: 1.6)).offset(x: 19, y: 16)
            case .installers:
                Canvas { ctx, _ in
                    func face(_ coords: [(Double, Double)], _ start: Int, _ end: Int) {
                        var p = Path()
                        p.addLines(coords.map { CGPoint(x: $0.0, y: $0.1) })
                        p.closeSubpath()
                        let b = p.boundingRect
                        ctx.fill(
                            p,
                            with: .linearGradient(
                                .init(colors: [Color(hex: start), Color(hex: end)]),
                                startPoint: .init(x: b.minX, y: b.minY), endPoint: .init(x: b.maxX, y: b.maxY)))
                    }
                    face([(6, 18), (32, 5), (58, 18), (32, 31)], 0xFFE29E, 0xFFC16D)
                    face([(6, 18), (32, 31), (32, 59), (6, 45)], 0xFFC16C, 0xF59936)
                    face([(32, 31), (58, 18), (58, 45), (32, 59)], 0xFFAA42, 0xE87424)
                    face([(17, 12.5), (25, 8.5), (51, 21.5), (43, 25.5)], 0xFFF5CB, 0xFFE2AB)
                    face([(43, 25.5), (51, 21.5), (51, 34), (43, 38)], 0xFFDD95, 0xFFCA78)
                    face([(11, 34), (22, 40), (22, 44), (11, 38)], 0xFFF2CC, 0xFFDEA6)
                }.shadow(color: Color.orange.opacity(0.26), radius: 3, y: 3)
            case .developer:
                RoundedRectangle(cornerRadius: 12).fill(fade(0x62E2C4, 0x109D91))
                    .frame(width: 51, height: 43).rotationEffect(.degrees(-9)).offset(x: -1, y: -2)
                RoundedRectangle(cornerRadius: 11).fill(fade(0x28C8AB, 0x087D82))
                    .frame(width: 52, height: 42).overlay {
                        ZStack {
                            RoundedRectangle(cornerRadius: 11).stroke(.white.opacity(0.35), lineWidth: 1)
                            HStack(spacing: 4) {
                                ForEach(0..<3) { _ in Circle().fill(.white.opacity(0.76)).frame(width: 3.5) }
                            }.offset(x: -10, y: -13)
                            Image(systemName: "chevron.right").font(.system(size: 15, weight: .heavy)).offset(
                                x: -10, y: 4)
                            Capsule().fill(.white).frame(width: 13, height: 3).offset(x: 7, y: 10)
                        }.foregroundStyle(.white)
                    }.offset(x: 2, y: 3).shadow(color: Color.teal.opacity(0.26), radius: 3, y: 3)
            case .smart: Image(systemName: "sparkles").font(.largeTitle).foregroundStyle(Color.sea)
            }
        }.frame(width: 64, height: 64).accessibilityHidden(true)
    }
}
