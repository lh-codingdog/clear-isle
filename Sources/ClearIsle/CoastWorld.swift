import IsleCore
import SwiftUI

enum CoastWorld: String {
    case lighthouse = "Coast"
    case compass = "Compass"
    case harbor = "Harbor"
    case balloon = "Balloon"
    case windmill = "Windmill"
    case observatory = "Observatory"

    init(page: Page) {
        switch page {
        case .tool(.analysis): self = .compass
        case .tool(.apps): self = .harbor
        case .tool(.installers): self = .balloon
        case .tool(.developer): self = .windmill
        case .status: self = .observatory
        default: self = .lighthouse
        }
    }

    @MainActor private static let cache = NSCache<NSString, NSImage>()
    @MainActor func art(dark: Bool) -> NSImage {
        let layered = self == .lighthouse || self == .windmill || self == .balloon
        let key = (layered ? "Layer" : "") + rawValue + (dark ? "Night" : self == .lighthouse ? "Day" : "")
        if let image = Self.cache.object(forKey: key as NSString) { return image }
        let image = Art.image(key)
        Self.cache.countLimit = 4
        Self.cache.setObject(image, forKey: key as NSString)
        return image
    }

    var tip: String {
        switch self {
        case .lighthouse: "点击帆船可以抛锚，再点一次就能起航。"
        case .compass: "拖入文件夹，点罗盘可切换地图和列表。"
        case .harbor: "点集装箱扫描应用，再点一次切换排序。"
        case .balloon: "拖动气球改变航线，轻点选择文件夹。"
        case .windmill: "鼠标掠过叶片会起风，点击可选择项目。"
        case .observatory: "点天文台，暂停或继续绘制实时曲线。"
        }
    }

    var anchor: UnitPoint {
        switch self {
        case .lighthouse: .init(x: 0.81, y: 0.174)
        case .compass: .init(x: 0.835, y: 0.53)
        case .harbor: .init(x: 0.804, y: 0.455)
        case .balloon: .init(x: 0.804, y: 0.43)
        case .windmill: .init(x: 0.806, y: 0.261)
        case .observatory: .init(x: 0.873, y: 0.236)
        }
    }
}
