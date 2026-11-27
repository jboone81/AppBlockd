// Renders the stop sign icon at every size macOS needs.
// Usage: swift scripts/make-icon.swift <output.iconset folder>
import AppKit

let outDir = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func octagon(in rect: NSRect) -> NSBezierPath {
    let c = NSPoint(x: rect.midX, y: rect.midY)
    let r = min(rect.width, rect.height) / 2
    let p = NSBezierPath()
    for i in 0..<8 {
        let a = (Double(i) * 45 + 22.5) * .pi / 180   // flat top and bottom
        let pt = NSPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
        if i == 0 { p.move(to: pt) } else { p.line(to: pt) }
    }
    p.close()
    return p
}

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let s = CGFloat(px)
    let sign = NSRect(x: 0, y: 0, width: s, height: s).insetBy(dx: s * 0.08, dy: s * 0.08) // standard icon margin

    NSColor.white.setFill()
    octagon(in: sign).fill()
    NSColor(red: 0.80, green: 0.07, blue: 0.10, alpha: 1).setFill()
    octagon(in: sign.insetBy(dx: sign.width * 0.05, dy: sign.width * 0.05)).fill()

    let text = NSAttributedString(string: "STOP", attributes: [
        .font: NSFont.systemFont(ofSize: sign.width * 0.26, weight: .heavy),
        .foregroundColor: NSColor.white,
    ])
    let ts = text.size()
    text.draw(at: NSPoint(x: sign.midX - ts.width / 2, y: sign.midY - ts.height / 2))

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let sizes: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for (name, px) in sizes {
    try! render(px).write(to: URL(fileURLWithPath: "\(outDir)/\(name).png"))
}
print("Icon images written to \(outDir)")
