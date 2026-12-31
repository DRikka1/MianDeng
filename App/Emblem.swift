import CoreGraphics

/// The same two paths are used for the app icon, menu item and status view.
/// Coordinates are top-left based, in a square with a side of 100 units.
enum Emblem {
    static func moon(in bounds: CGRect) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 46.2, y: 0.4))
        p.addCurve(
            to: CGPoint(x: 0, y: 50),
            control1: CGPoint(x: 20.4, y: 2.1), control2: CGPoint(x: 0, y: 23.6))
        p.addCurve(
            to: CGPoint(x: 50, y: 100),
            control1: CGPoint(x: 0, y: 77.6), control2: CGPoint(x: 22.4, y: 100))
        p.addCurve(
            to: CGPoint(x: 99.6, y: 53.8),
            control1: CGPoint(x: 76.4, y: 100), control2: CGPoint(x: 97.9, y: 79.6))
        p.addCurve(
            to: CGPoint(x: 94.6, y: 51.2),
            control1: CGPoint(x: 99.9, y: 50.8), control2: CGPoint(x: 97, y: 49.4))
        p.addCurve(
            to: CGPoint(x: 48.8, y: 5.4),
            control1: CGPoint(x: 64.9, y: 71.8), control2: CGPoint(x: 28.2, y: 35.1))
        p.addCurve(
            to: CGPoint(x: 46.2, y: 0.4),
            control1: CGPoint(x: 50.6, y: 3), control2: CGPoint(x: 49.2, y: 0.1))
        p.closeSubpath()
        var transform = CGAffineTransform(translationX: bounds.minX, y: bounds.minY)
            .scaledBy(x: bounds.width / 100, y: bounds.height / 100)
        return p.copy(using: &transform)!
    }

    static func light(in bounds: CGRect) -> CGRect {
        CGRect(
            x: bounds.minX + bounds.width * 0.612, y: bounds.minY + bounds.height * 0.082,
            width: bounds.width * 0.306, height: bounds.height * 0.306)
    }
}
