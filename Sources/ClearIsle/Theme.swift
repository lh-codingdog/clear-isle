import IsleCore
import SwiftUI

extension Color {
    init(hex: Int) {
        self.init(
            .sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255,
            blue: Double(hex & 255) / 255)
    }
    init(day: Int, night: Int) {
        self.init(
            nsColor: NSColor(name: nil) { appearance in
                let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? night : day
                return NSColor(
                    srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                    blue: CGFloat(hex & 255) / 255, alpha: 1)
            })
    }
    static let canvas = Color(day: 0xFAFCFD, night: 0x181D23)
    static let panel = Color(day: 0xFFFFFF, night: 0x242B33)
    static let rail = Color(day: 0xF1F6F8, night: 0x1E252C)
    static let ink = Color(day: 0x1A2C3D, night: 0xF0F4F7)
    static let sub = Color(day: 0x657789, night: 0xA4B5C5)
    static let faint = Color(day: 0x8494A3, night: 0x93A5B4)
    static let edge = Color(day: 0xE2E9EE, night: 0x35404A)
    static let sea = Color(day: 0x007F82, night: 0x58DDD1)
    static let foam = Color(day: 0xD6F1EF, night: 0x18454B)
    static let mainGradient = LinearGradient(
        colors: [.init(hex: 0x0AB5AA), .init(hex: 0x008D9B)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
}
extension View {
    func surface(_ radius: CGFloat = 15, fill: Color = .panel) -> some View {
        background(fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.edge, lineWidth: 0.85)
            )
            .shadow(color: Color.black.opacity(0.023), radius: 5, y: 2)
    }
    func revealable(_ url: URL) -> some View {
        help(url.path.shortPath).contextMenu {
            Button("在访达中显示") { reveal(url) }
            Button("复制路径") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url.path, forType: .string)
            }
        }
    }
}

@MainActor func reveal(_ url: URL) {
    NSWorkspace.shared.activateFileViewerSelecting([url])
}

struct ActionStyle: ButtonStyle {
    var primary = false
    var large = false
    var danger = false
    @Environment(\.isEnabled) private var enabled
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: large ? 15 : 13, weight: .semibold))
            .lineLimit(1).fixedSize()
            .padding(.horizontal, large ? 24 : 15).frame(height: large ? 42 : 34)
            .foregroundStyle(primary ? .white : (danger ? Color.red : .ink))
            .background {
                if primary {
                    RoundedRectangle(cornerRadius: large ? 13 : 10, style: .continuous)
                        .fill(danger ? AnyShapeStyle(Color.red) : AnyShapeStyle(Color.mainGradient))
                        .shadow(
                            color: (danger ? Color.red : Color.sea).opacity(enabled ? 0.20 : 0.0), radius: 5, y: 3)
                } else {
                    Color.clear.surface(10, fill: hover ? .rail : .panel)
                }
            }
            .brightness(hover && primary ? 0.035 : 0)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(enabled ? 1 : 0.42)
            .onHover { hover = $0 }
            .animation(.easeOut(duration: 0.13), value: hover)
    }
}

struct GlyphButton: View {
    let symbol: String
    let label: String
    var action: () -> Void
    @State private var inside = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium))
                .frame(width: 28, height: 28).foregroundStyle(inside ? Color.sea : .sub)
                .background(inside ? Color.foam : .clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(label).accessibilityLabel(label).onHover { inside = $0 }
    }
}

struct Heading: View {
    let title: String
    var body: some View {
        Text(title).font(.system(size: 24, weight: .bold)).foregroundStyle(Color.ink)
    }
}

struct Blank: View {
    let symbol: String
    let title: String
    var detail: String = ""
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 30, weight: .medium))
                .foregroundStyle(Color.sea).frame(width: 72, height: 72).background(Color.foam, in: Circle())
            Text(title).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.ink)
            if !detail.isEmpty {
                Text(detail).foregroundStyle(Color.sub).multilineTextAlignment(.center)
                    .frame(maxWidth: 425).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

@MainActor enum Art {
    static func image(_ name: String) -> NSImage {
        let url =
            Bundle.main.url(forResource: name, withExtension: "png")
            ?? URL(filePath: FileManager.default.currentDirectoryPath).appending(path: "Assets/" + name + ".png")
        return NSImage(contentsOf: url) ?? NSImage(size: NSSize(width: 1, height: 1))
    }
    static let reef = image("Reef")
    static let envelope = image("Envelope")
    static let icon = image("AppIcon")
}
