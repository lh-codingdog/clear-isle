import AppKit

// Artwork coordinates use a 1024 pt canvas with the origin at bottom left.
func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func gradient(_ shape: NSBezierPath, _ a: Int, _ b: Int, _ angle: CGFloat = -90) {
    NSGradient(starting: color(a), ending: color(b))!.draw(in: shape, angle: angle)
}
func fill(_ shape: NSBezierPath, _ hex: Int, _ alpha: CGFloat = 1) {
    color(hex, alpha).setFill()
    shape.fill()
}
func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat = 0) -> NSBezierPath {
    NSBezierPath(roundedRect: .init(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
}
func poly(_ pairs: [(CGFloat, CGFloat)]) -> NSBezierPath {
    let p = NSBezierPath()
    p.move(to: .init(x: pairs[0].0, y: pairs[0].1))
    for (x, y) in pairs.dropFirst() { p.line(to: .init(x: x, y: y)) }
    p.close()
    return p
}
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
    isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let bg = rect(100, 100, 824, 824, 188)
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowBlurRadius = 23
shadow.shadowOffset = .init(width: 0, height: -12)
shadow.shadowColor = color(0x082E42, 0.26)
shadow.set()
fill(bg, 0x318BAF)
NSGraphicsContext.restoreGraphicsState()
bg.addClip()
gradient(bg, 0x20B5DE, 0xAEF7EA, -72)
fill(NSBezierPath(ovalIn: .init(x: 227, y: 515, width: 235, height: 235)), 0xFFFADE)
func wave(_ y: CGFloat, _ diff: CGFloat) -> NSBezierPath {
    let p = NSBezierPath()
    p.move(to: .init(x: 80, y: y))
    p.curve(
        to: .init(x: 944, y: y + diff * 0.35), controlPoint1: .init(x: 410, y: y + diff),
        controlPoint2: .init(x: 568, y: y - diff))
    p.line(to: .init(x: 944, y: 80))
    p.line(to: .init(x: 80, y: 80))
    p.close()
    return p
}
gradient(wave(393, -180), 0x2AB694, 0x027C8B)
fill(rect(545, 731, 24, 103, 12), 0x145471)
fill(rect(472, 602, 170, 131, 12), 0x12596C)
gradient(rect(501, 626, 112, 85, 9), 0xFFB449, 0xFFFBD5)
gradient(poly([(385, 292), (442, 581), (671, 581), (726, 292)]), 0xFEFFFF, 0xC0F4FA, 0)
fill(poly([(385, 292), (442, 581), (581, 581), (595, 292)]), 0xFFFFFF)
gradient(poly([(416, 714), (543, 804), (571, 804), (697, 714)]), 0xFFAB5A, 0xF04C3F, -30)
fill(rect(417, 706, 280, 28, 14), 0xF75E42)
gradient(rect(384, 567, 345, 54, 23), 0x196884, 0x0C455F)
fill(rect(520, 416, 67, 102, 33), 0x1B8191)
gradient(wave(376, 142), 0x49ECD2, 0x008EA3)
gradient(wave(281, -180), 0x0FAAC7, 0x036793)
let rim = rect(104, 104, 816, 816, 185)
rim.lineWidth = 8
color(0xFFFFFF, 0.35).setStroke()
rim.stroke()
NSGraphicsContext.current?.flushGraphics()
try rep.representation(using: .png, properties: [:])!.write(to: URL(filePath: CommandLine.arguments[1]))
