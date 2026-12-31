import AppKit
import CoreGraphics
import ImageIO

private func rgb(_ value: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
        blue: CGFloat(value & 255) / 255, alpha: alpha)
}

private func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors as CFArray, locations: nil)!
}

private func canvas(_ w: Int, _ h: Int, _ scale: Int, at path: String, draw: (CGContext) -> Void) {
    let g = CGContext(
        data: nil, width: w * scale, height: h * scale, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    g.translateBy(x: 0, y: CGFloat(h * scale))
    g.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
    draw(g)
    let dest = CGImageDestinationCreateWithURL(
        URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, g.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(dest))
}

private func fill(_ g: CGContext, _ path: CGPath, _ colors: [CGColor]) {
    let r = path.boundingBoxOfPath
    g.saveGState()
    g.addPath(path)
    g.clip()
    g.drawLinearGradient(
        gradient(colors), start: CGPoint(x: r.midX, y: r.minY),
        end: CGPoint(x: r.midX, y: r.maxY), options: [.drawsAfterEndLocation])
    g.restoreGState()
}

private func glow(_ g: CGContext, at p: CGPoint, radius: CGFloat, center: CGColor, edge: CGColor) {
    g.drawRadialGradient(
        gradient([center, edge]), startCenter: p, startRadius: 0,
        endCenter: p, endRadius: radius, options: [])
}

// Continuous corners with long, flat sides, aligned to the macOS icon grid.
private func tile(_ r: CGRect) -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: r.midX, y: r.minY))
    for turn in 0..<4 {
        let a = CGFloat(turn) * .pi / 2
        let t = CGAffineTransform(translationX: r.midX, y: r.midY).rotated(by: a)
            .scaledBy(x: r.width / 200, y: r.height / 200)
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y).applying(t) }
        p.addLine(to: pt(39, -100))
        p.addCurve(to: pt(88, -88), control1: pt(67.5, -100), control2: pt(77.5, -98.5))
        p.addCurve(to: pt(100, -39), control1: pt(98.5, -77.5), control2: pt(100, -67.5))
        p.addLine(to: pt(100, 0))
    }
    p.closeSubpath()
    return p
}

private func icon(_ g: CGContext, points: Int, scale: Int) {
    let k = CGFloat(points) / 256
    let small = points * scale <= 32
    let px = k * CGFloat(scale)
    g.scaleBy(x: k, y: k)
    let box = CGRect(x: 24, y: 24, width: 208, height: 208)
    let shape = tile(box)
    g.saveGState()
    g.setShadow(offset: CGSize(width: 0, height: -3 * px), blur: 5.5 * px, color: rgb(0x061a1e, 0.30))
    g.addPath(shape)
    g.setFillColor(rgb(0x132626))
    g.fillPath()
    g.restoreGState()
    fill(g, shape, [rgb(0x29494b), rgb(0x142e32), rgb(0x0b1b21)])
    g.saveGState()
    g.addPath(shape)
    g.clip()
    glow(g, at: CGPoint(x: 179, y: 60), radius: 148, center: rgb(0x43b695, 0.17), edge: rgb(0x43b695, 0))
    g.setLineWidth(2.2)
    g.setStrokeColor(rgb(0xdffff4, 0.26))
    g.addPath(tile(box.insetBy(dx: 1, dy: 1)))
    g.strokePath()
    g.restoreGState()

    let symbol = box.insetBy(dx: small ? 33 : 38, dy: small ? 33 : 38)
    let moon = Emblem.moon(in: symbol)
    let spot = Emblem.light(in: symbol)
    g.saveGState()
    g.setShadow(offset: CGSize(width: 0, height: -2 * px), blur: 4 * px, color: rgb(0x030e12, 0.30))
    g.setFillColor(rgb(0xe4f4f0))
    g.addPath(moon)
    g.fillPath()
    g.restoreGState()
    fill(g, moon, [rgb(0xffffff), rgb(0xf2fffb), rgb(0xbde2df)])
    if !small {
        g.setStrokeColor(rgb(0xffffff, 0.54))
        g.setLineWidth(0.9)
        g.addPath(moon)
        g.strokePath()
        glow(
            g, at: CGPoint(x: spot.midX, y: spot.midY), radius: spot.width * 1.15,
            center: rgb(0x55efbc, 0.35), edge: rgb(0x55efbc, 0))
    }
    fill(g, CGPath(ellipseIn: spot, transform: nil), [rgb(0xafffe1), rgb(0x4ce0b3)])
}

private func label(
    _ g: CGContext, _ string: String, at x: CGFloat, _ y: CGFloat, size: CGFloat,
    weight: NSFont.Weight, color: Int
) {
    let text = NSAttributedString(
        string: string,
        attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: NSColor(cgColor: rgb(color))!,
        ])
    let line = CTLineCreateWithAttributedString(text)
    let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    g.saveGState()
    g.translateBy(x: x - width / 2, y: y)
    g.scaleBy(x: 1, y: -1)
    g.textMatrix = .identity
    g.textPosition = .zero
    CTLineDraw(line, g)
    g.restoreGState()
}

private func installer(_ g: CGContext) {
    // Finder adds the two draggable icons and localized captions.
    g.setFillColor(rgb(0xf5f8f7))
    g.fill(CGRect(x: 0, y: 0, width: 640, height: 368))
    label(g, "MianDeng  眠灯", at: 320, 43, size: 24, weight: .semibold, color: 0x192e31)
    label(
        g, "Drag MianDeng to Applications, then open it there.", at: 320, 73,
        size: 14, weight: .medium, color: 0x354f4d)
    label(
        g, "将眠灯拖入“应用程序”，然后从那里打开", at: 320, 95,
        size: 13, weight: .regular, color: 0x4e6867)
    g.setStrokeColor(rgb(0x248772))
    g.setLineWidth(3.2)
    g.setLineCap(.round)
    g.setLineJoin(.round)
    g.move(to: CGPoint(x: 295, y: 192))
    g.addLine(to: CGPoint(x: 344, y: 192))
    g.move(to: CGPoint(x: 331, y: 179))
    g.addLine(to: CGPoint(x: 344, y: 192))
    g.addLine(to: CGPoint(x: 331, y: 205))
    g.strokePath()
    label(
        g, "Choose “Authorize & Enable” to install the helper.", at: 320, 314,
        size: 13, weight: .regular, color: 0x546966)
    label(
        g, "首次打开后，点“授权并启用”安装控灯组件", at: 320, 336,
        size: 13, weight: .regular, color: 0x546966)
}

@main enum Artwork {
    static func main() throws {
        let folder = CommandLine.arguments[1]
        try FileManager.default.createDirectory(
            atPath: folder + "/MianDeng.iconset", withIntermediateDirectories: true)
        for factor in [1, 2] {
            let suffix = factor == 1 ? "" : "@2x"
            canvas(640, 368, factor, at: folder + "/Installer" + suffix + ".png", draw: installer)
            for size in [16, 32, 128, 256, 512] {
                let path = folder + "/MianDeng.iconset/icon_\(size)x\(size)\(suffix).png"
                canvas(size, size, factor, at: path) { icon($0, points: size, scale: factor) }
            }
        }
    }
}
