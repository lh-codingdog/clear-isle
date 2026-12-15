import IsleCore
import SwiftUI

struct Overview: View {
    let model: Model
    static let platform: String = {
        var count = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &count, nil, 0)
        var chip = [CChar](repeating: 0, count: max(count, 1))
        let ok = sysctlbyname("machdep.cpu.brand_string", &chip, &count, nil, 0) == 0
        let name =
            ok ? String(decoding: chip.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }, as: UTF8.self) : ""
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let system = "macOS \(v.majorVersion).\(v.minorVersion)" + (v.patchVersion == 0 ? "" : ".\(v.patchVersion)")
        return name.hasPrefix("Apple") ? name + "   ·   " + system : system
    }()
    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let gap = max(16.0, min(28.0, h * 0.038))
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    Heading(title: "存储概览")
                    Spacer()
                    Label(Self.platform, systemImage: "laptopcomputer")
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(Color.sub)
                }.padding(.bottom, gap * 0.85)
                StorageBanner(model: model)
                    .frame(height: min(336, max(230, h * 0.399)))
                Text("常用工具").font(.system(size: 18, weight: .semibold))
                    .padding(.top, gap * 1.15).padding(.bottom, 16)
                VStack(spacing: 16) {
                    HStack(spacing: 16) {
                        feature(.analysis)
                        feature(.apps)
                    }
                    HStack(spacing: 16) {
                        feature(.installers)
                        feature(.developer)
                    }
                }
            }
            .padding(.horizontal, min(54, geo.size.width * 0.043))
            .padding(.top, 34).padding(.bottom, 34)
            .frame(maxWidth: 1140, maxHeight: 850)
            .frame(width: geo.size.width, height: h)
        }
    }
    func feature(_ tool: Tool) -> some View {
        Button {
            model.go(.tool(tool))
        } label: {
            HStack(spacing: 14) {
                ToolArt(tool: tool)
                VStack(alignment: .leading, spacing: 7) {
                    Text(tool.rawValue).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ink)
                    Text(tool.subtitle).font(.system(size: 13)).foregroundStyle(Color.sub)
                        .lineLimit(1).minimumScaleFactor(0.87)
                }.layoutPriority(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(
                    Color.faint)
            }.padding(.horizontal, 19).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }.buttonStyle(FeatureStyle())
    }
}

private struct FeatureStyle: ButtonStyle {
    @State private var over = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.surface(18)
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(
                    Color.sea.opacity(over ? 0.35 : 0))
            )
            .shadow(color: Color.sea.opacity(over ? 0.07 : 0), radius: 9, y: 4)
            .offset(y: over ? -1 : 0).scaleEffect(configuration.isPressed ? 0.98 : 1)
            .onHover { over = $0 }.animation(.easeOut(duration: 0.15), value: over)
    }
}

private struct StorageBanner: View {
    let model: Model
    @Environment(\.colorScheme) var scheme
    var disk: Volume { model.volume }
    var dark: Bool { scheme == .dark }
    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width
            let tall = geo.size.height
            ZStack(alignment: .leading) {
                Image(nsImage: dark ? Art.night : Art.island).resizable().frame(width: wide, height: tall)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Image(systemName: "internaldrive.fill").font(.system(size: 17))
                        Text(disk.name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                        Button {
                            model.volume = Volume()
                        } label: {
                            Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .semibold))
                                .frame(width: 22, height: 22).contentShape(Rectangle())
                        }.buttonStyle(.plain).foregroundStyle(.secondary).help("刷新容量").accessibilityLabel("刷新容量")
                    }
                    Spacer(minLength: 5)
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(disk.total > 0 ? disk.free.storage.0 : "—")
                            .font(.system(size: min(tall * 0.186, 53), weight: .bold, design: .rounded)).tracking(-1)
                        Text(disk.free.storage.1).font(.system(size: 24, weight: .semibold, design: .rounded))
                        Text("可用").font(.system(size: 15, weight: .medium)).opacity(0.74)
                    }.lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 7)
                    GeometryReader { bar in
                        Capsule().fill(Color.sea.opacity(0.14))
                            .overlay(alignment: .leading) {
                                Capsule().fill(Color.mainGradient).frame(width: bar.size.width * disk.fraction)
                            }
                    }.frame(height: 7)
                    HStack {
                        Text("已用 " + (disk.total - disk.free).sizeText)
                        Spacer()
                        Text("共 " + disk.total.sizeText)
                    }.font(.system(size: 12, weight: .medium)).opacity(0.78).padding(.top, 9)
                    Spacer(minLength: 12)
                    Button {
                        model.startSmart()
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: "viewfinder").font(.system(size: 17, weight: .semibold))
                            Text("智能扫描")
                        }
                    }.buttonStyle(ActionStyle(primary: true, large: true))
                }
                .frame(width: min(316, wide * 0.39), alignment: .leading)
                .padding(.vertical, min(tall * 0.12, 38)).padding(.leading, min(42, wide * 0.047))
                .foregroundStyle(dark ? Color.white : Color(hex: 0x144358))
            }
        }.clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.sea.opacity(0.07)))
    }
}
