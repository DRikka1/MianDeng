import AppKit
import CoreGraphics
import ImageIO

typealias C = CGFloat
func rgb(_ value: Int, _ alpha: C = 1) -> CGColor {
    CGColor(
        srgbRed: C((value >> 16) & 255) / 255, green: C((value >> 8) & 255) / 255, blue: C(value & 255) / 255,
        alpha: alpha)
}
func gradient(_ colors: [CGColor], _ stops: [C]? = nil) -> CGGradient {
    CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors as CFArray, locations: stops)!
}
func rect(_ x: C, _ y: C, _ w: C, _ h: C, _ r: C) -> CGPath {
    CGPath(
        roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
}
func canvas(_ w: Int, _ h: Int, _ scale: Int = 3, draw: (CGContext) -> Void, at path: String) {
    let g = CGContext(
        data: nil, width: w * scale, height: h * scale, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    g.translateBy(x: 0, y: C(h * scale))
    g.scaleBy(x: C(scale), y: -C(scale))
    draw(g)
    let dest = CGImageDestinationCreateWithURL(
        URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, g.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(dest))
}
func glow(_ g: CGContext, _ x: C, _ y: C, _ radius: C, _ color: Int, _ alpha: C) {
    let p = CGPoint(x: x, y: y)
    g.drawRadialGradient(
        gradient([rgb(color, alpha), rgb(color, 0)]), startCenter: p, startRadius: 0, endCenter: p,
        endRadius: radius, options: [])
}
func star(_ g: CGContext, _ x: C, _ y: C, _ radius: C, _ opacity: C) {
    let s = CGMutablePath()
    s.move(to: CGPoint(x: 0, y: -radius))
    for i in 0...3 {
        let dir = C(i) * C.pi / 2
        s.addQuadCurve(
            to: CGPoint(x: radius * cos(dir), y: radius * sin(dir)), control: CGPoint(x: x * 0, y: 0))
    }
    var t = CGAffineTransform(translationX: x, y: y)
    g.setFillColor(rgb(0xfdfcff, opacity))
    g.addPath(s.copy(using: &t)!)
    g.fillPath()
}
func moon(_ g: CGContext, _ x: C, _ y: C, _ size: C) {
    g.saveGState()
    g.translateBy(x: x, y: y)
    g.scaleBy(x: size / 100, y: size / 100)
    glow(g, 0, 0, 100, 0xffdb99, 0.18)
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 3, y: -48))
    p.addCurve(to: CGPoint(x: 43, y: 23), control1: CGPoint(x: -39, y: -22), control2: CGPoint(x: -5, y: 39))
    p.addCurve(to: CGPoint(x: -50, y: 1), control1: CGPoint(x: 17, y: 68), control2: CGPoint(x: -48, y: 53))
    p.addCurve(to: CGPoint(x: 3, y: -48), control1: CGPoint(x: -51, y: -28), control2: CGPoint(x: -27, y: -51))
    g.setShadow(offset: CGSize(width: 0, height: 0), blur: 18, color: rgb(0xffdf96, 0.28))
    g.setFillColor(rgb(0xffdda2))
    g.addPath(p)
    g.fillPath()
    g.addPath(p)
    g.clip()
    g.drawLinearGradient(
        gradient([rgb(0xfff6de), rgb(0xffd88c)]), start: CGPoint(x: 0, y: -51), end: CGPoint(x: 0, y: 47),
        options: [.drawsAfterEndLocation])
    g.restoreGState()
}
func fillGradient(
    _ g: CGContext, _ path: CGPath, _ colors: [CGColor], horizontal: Bool = false, stops: [C]? = nil
) {
    let r = path.boundingBoxOfPath
    g.saveGState()
    g.addPath(path)
    g.clip()
    g.drawLinearGradient(
        gradient(colors, stops), start: CGPoint(x: r.minX, y: r.minY),
        end: CGPoint(x: horizontal ? r.maxX : r.minX, y: horizontal ? r.minY : r.maxY),
        options: [.drawsAfterEndLocation])
    g.restoreGState()
}
func connector(_ g: CGContext, _ x: C, _ y: C, _ scale: C, _ angle: C, _ light: Int?) {
    g.saveGState()
    g.translateBy(x: x, y: y)
    g.scaleBy(x: scale, y: scale)
    g.rotate(by: angle)
    g.setShadow(offset: CGSize(width: 0, height: 6), blur: 10, color: rgb(0x081237, 0.40))
    g.setFillColor(rgb(0x3a4162))
    g.addPath(rect(0, -16.5, 74, 33, 7))
    g.fillPath()
    g.setShadow(offset: .zero, blur: 0, color: nil)
    fillGradient(
        g, rect(60, -7, 280, 14, 6), [rgb(0x9299ba), rgb(0xe7e8fa), rgb(0xb4bad7), rgb(0x727da6)],
        stops: [0, 0.27, 0.63, 1])
    g.saveGState()
    g.addPath(rect(60, -6.9, 280, 13.8, 6))
    g.clip()
    for i in 0...80 {
        let q = C(i) * 2.65 + 83
        for dir: C in [-1, 1] {
            g.setLineWidth(0.46)
            g.setStrokeColor(rgb(dir > 0 ? 0xffffff : 0x515d81, 0.26))
            g.move(to: CGPoint(x: q, y: -7))
            g.addLine(to: CGPoint(x: q + dir * 8, y: 7))
            g.strokePath()
        }
    }
    g.restoreGState()
    fillGradient(g, rect(66, -8.8, 23, 17.6, 3), [rgb(0xaaaeca), rgb(0xf7f7ff), rgb(0xc2c9df), rgb(0x7f8aad)])
    fillGradient(g, rect(60, -9.5, 12, 19, 2), [rgb(0x787e9e), rgb(0xc3cadf), rgb(0x878ba2), rgb(0x505c7b)])
    fillGradient(g, rect(-6.2, -13, 12, 26, 2), [rgb(0xabb5c8), rgb(0xfafaff), rgb(0x67718e), rgb(0xdbdfec)])
    fillGradient(g, rect(-7.2, -11.7, 3, 23.4, 1.2), [rgb(0x989fb1), rgb(0x47506b), rgb(0x1a233f)])
    fillGradient(
        g, rect(-1, -17, 70, 34, 5.5),
        [rgb(0xd7deef), rgb(0xf7f9ff), rgb(0xbac4dc), rgb(0x858eae), rgb(0x535e81)],
        stops: [0, 0.065, 0.55, 0.90, 1])
    fillGradient(
        g, rect(0, -15.7, 68, 30.8, 4.7), [rgb(0xe5e9f4), rgb(0xd1d8ed), rgb(0xb0bad5), rgb(0x949fbe)])
    g.saveGState()
    g.addPath(rect(0, -15.7, 68, 30.8, 4.7))
    g.clip()
    g.drawLinearGradient(
        gradient([rgb(0xffffff, 0.37), rgb(0xffffff, 0), rgb(0x6072a1, 0.18)]), start: CGPoint(x: 2, y: -5),
        end: CGPoint(x: 67, y: 4), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    g.restoreGState()
    let dot = CGRect(x: 30, y: -4, width: 8, height: 8)
    g.setFillColor(rgb(0xffffff, 0.6))
    g.fillEllipse(in: dot.offsetBy(dx: 0, dy: 0.65))
    g.setFillColor(rgb(0x586482))
    g.fillEllipse(in: dot)
    if let color = light {
        glow(g, 34, 0, 13, color, 0.7)
        g.setFillColor(rgb(color))
        g.fillEllipse(in: dot.insetBy(dx: 0.65, dy: 0.65))
        g.setFillColor(rgb(0xfffee3, 0.3))
        g.fillEllipse(in: dot.insetBy(dx: 1.8, dy: 1.8))
    } else {
        g.setFillColor(rgb(0x3e475e))
        g.fillEllipse(in: dot.insetBy(dx: 0.68, dy: 0.68))
    }
    g.restoreGState()
}
func sky(_ g: CGContext, _ w: C, _ h: C) {
    g.drawLinearGradient(
        gradient([rgb(0x151e3c), rgb(0x293460), rgb(0x5966a1)]), start: .zero, end: CGPoint(x: w, y: h),
        options: [])
    glow(g, w * 0.78, h * 1.3, w * 0.5, 0xa197fa, 0.27)
    glow(g, w * 0.95, h * 0.95, w * 0.22, 0xf5bcad, 0.20)
}
let folder = CommandLine.arguments[1]
try! FileManager.default.createDirectory(
    atPath: folder + "/MianDeng.iconset", withIntermediateDirectories: true)
// The installer uses the same sky motif. Finder draws the two actual draggable
// items over this background, so their labels are localized by the system.
func installerText(
    _ g: CGContext, _ string: String, x: C, baseline: C, size: C,
    weight: NSFont.Weight, color: Int
) {
    let text = NSAttributedString(
        string: string,
        attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: NSColor(cgColor: rgb(color))!,
        ])
    let line = CTLineCreateWithAttributedString(text)
    g.saveGState()
    g.translateBy(x: x, y: baseline)
    g.scaleBy(x: 1, y: -1)
    g.textMatrix = .identity
    g.textPosition = .zero
    CTLineDraw(line, g)
    g.restoreGState()
}
for scale in [1, 2] {
    canvas(
        640, 368, scale,
        draw: { g in
            sky(g, 640, 368)
            for i in 0..<100 {
                let radius: C = 0.42 + C(i % 3) * 0.13
                g.setFillColor(rgb(0xeaeaff, 0.22 + C(i % 4) * 0.09))
                g.fillEllipse(
                    in: CGRect(
                        x: C((i * 509 + 2) % 305) + 336, y: C((i * 467 + 9) % 124),
                        width: radius * 2, height: radius * 2))
            }
            glow(g, 511, 63, 230, 0x899bff, 0.28)
            star(g, 447, 54, 5, 0.9)
            star(g, 565, 80, 4.6, 0.92)
            star(g, 602, 36, 3.5, 0.8)
            star(g, 390, 90, 3, 0.9)
            moon(g, 524, 58, 63)
            installerText(g, "眠灯", x: 44, baseline: 54, size: 28, weight: .bold, color: 0xffffff)
            installerText(g, "MianDeng", x: 113, baseline: 52, size: 15, weight: .medium, color: 0xbac7ff)
            installerText(
                g, "将眠灯拖到右侧的“应用程序”文件夹", x: 45, baseline: 85,
                size: 15, weight: .medium, color: 0xe0e5ff)
            for (x, opacity) in [(278, 0.38), (305, 0.66), (332, 1.0)] {
                g.setStrokeColor(rgb(0xd4dcff, opacity))
                g.setLineWidth(4)
                g.setLineCap(.round)
                g.setLineJoin(.round)
                g.move(to: CGPoint(x: x, y: 181))
                g.addLine(to: CGPoint(x: x + 14, y: 195))
                g.addLine(to: CGPoint(x: x, y: 209))
                g.strokePath()
            }
            g.setFillColor(rgb(0xeaeaff, 0.24))
            g.fill(CGRect(x: 44, y: 309, width: 552, height: 1))
            installerText(
                g, "首次打开时，点击“授权并启用”以控制指示灯。", x: 45, baseline: 339,
                size: 13, weight: .regular, color: 0xdbe2ff)
            installerText(g, "MagSafe 3", x: 523, baseline: 339, size: 13, weight: .semibold, color: 0xffffff)
        }, at: folder + (scale == 1 ? "/Installer.png" : "/Installer@2x.png"))
}
for (name, led): (String, Int?) in [("Dark", nil), ("Green", 0x5aff98), ("Amber", 0xffb43c)] {
    canvas(
        420, 146,
        draw: { g in
            sky(g, 420, 146)
            for i in 0..<63 {
                let x = C((i * 1103 + 11) % 225) + 196
                let y = C((i * 631 + 7) % 112)
                let r = C(i % 4) * 0.13 + 0.3
                g.setFillColor(rgb(0xe7eeff, 0.24 + C(i % 4) * 0.11))
                g.fillEllipse(in: CGRect(x: x, y: y, width: r * 2, height: r * 2))
            }
            star(g, 252, 55, 3.7, 0.85)
            star(g, 369, 34, 5.6, 0.95)
            star(g, 305, 16, 2.6, 0.7)
            star(g, 288, 71, 2.8, 0.9)
            moon(g, 332, 43, 50)
            for j in 0..<3 {
                let path = CGMutablePath()
                path.move(to: CGPoint(x: 0, y: 146))
                let h: C = 89 + C(j) * 19
                path.addLine(to: CGPoint(x: 174, y: 146))
                path.addCurve(
                    to: CGPoint(x: 300, y: h + 8), control1: CGPoint(x: 202, y: h + 82),
                    control2: CGPoint(x: 254, y: h + 6))
                path.addCurve(
                    to: CGPoint(x: 420, y: h - C(j) * 6), control1: CGPoint(x: 378, y: h + 14),
                    control2: CGPoint(x: 382, y: h - 25 + C(j) * 4))
                path.addLine(to: CGPoint(x: 420, y: 146))
                path.closeSubpath()
                g.setFillColor(rgb([0x454d83, 0x343f74, 0x25315d][j], 0.63))
                g.addPath(path)
                g.fillPath()
            }
            connector(g, 270, 114, 1.07, -0.21, led)
        }, at: folder + "/Sky" + name + ".png")
}
for s in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let suffix = factor == 1 ? "" : "@2x"
        let path = folder + "/MianDeng.iconset/icon_\(s)x\(s)\(suffix).png"
        canvas(
            s, s, factor,
            draw: { g in
                let k = C(s) / 256
                g.scaleBy(x: k, y: k)
                let shape = rect(22, 22, 212, 212, 46)
                g.setShadow(offset: CGSize(width: 0, height: 3), blur: 7, color: rgb(0x0a1433, 0.38))
                g.addPath(shape)
                g.setFillColor(rgb(0x273156))
                g.fillPath()
                g.setShadow(offset: .zero, blur: 0, color: nil)
                g.addPath(shape)
                g.clip()
                sky(g, 220, 260)
                glow(g, 54, 12, 178, 0x879cfe, 0.32)
                moon(g, 112, 103, 112)
                star(g, 160, 73, 15, 1)
                star(g, 188, 104, 8, 0.88)
                star(g, 62, 156, 6, 0.92)
                connector(g, 72, 192, 1.42, -0.22, 0xffc134)
                g.setStrokeColor(rgb(0xffffff, 0.28))
                g.setLineWidth(2)
                g.addPath(shape)
                g.strokePath()
            }, at: path)
    }
}
