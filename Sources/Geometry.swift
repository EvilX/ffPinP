import Cocoa

enum Side { case left, right }

/// All geometry here is in the global "CG" coordinate space used by the
/// Accessibility API and CGWindowList: origin at the top-left of the primary
/// display, y grows downwards.
struct ScreenInfo {
    let frame: CGRect
    let visible: CGRect
}

enum Geometry {
    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    /// Converts between AppKit (bottom-left origin) and CG (top-left origin). The mapping is its own inverse.
    static func flip(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    static func screens() -> [ScreenInfo] {
        NSScreen.screens.map { ScreenInfo(frame: flip($0.frame), visible: flip($0.visibleFrame)) }
    }

    static func screen(for rect: CGRect) -> ScreenInfo? {
        let all = screens()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        if let s = all.first(where: { $0.frame.contains(center) }) { return s }
        let byOverlap = all.max { area($0.frame.intersection(rect)) < area($1.frame.intersection(rect)) }
        if let s = byOverlap, area(s.frame.intersection(rect)) > 0 { return s }
        return all.min { distance(center, to: $0.frame) < distance(center, to: $1.frame) }
    }

    /// A window can only be tucked behind an edge that has no other display next to it.
    static func canStash(on screen: ScreenInfo, side: Side, y: CGFloat) -> Bool {
        let x = side == .left ? screen.frame.minX - 10 : screen.frame.maxX + 10
        let cy = min(max(y, screen.frame.minY + 1), screen.frame.maxY - 1)
        return !screens().contains { $0.frame.contains(CGPoint(x: x, y: cy)) }
    }

    static func corner(on screen: ScreenInfo, size: CGSize, left: Bool, top: Bool, margin: CGFloat) -> CGPoint {
        let v = screen.visible
        return CGPoint(x: left ? v.minX + margin : v.maxX - margin - size.width,
                       y: top ? v.minY + margin : v.maxY - margin - size.height)
    }

    static func nearestCorner(on screen: ScreenInfo, size: CGSize, to center: CGPoint, margin: CGFloat) -> CGPoint {
        let v = screen.visible
        return corner(on: screen, size: size, left: center.x < v.midX, top: center.y < v.midY, margin: margin)
    }

    static func stashOrigin(on screen: ScreenInfo, size: CGSize, side: Side, y: CGFloat,
                            strip: CGFloat, margin: CGFloat) -> CGPoint {
        let v = screen.visible
        let minY = v.minY + margin
        let maxY = max(minY, v.maxY - margin - size.height)
        return CGPoint(x: side == .left ? screen.frame.minX - size.width + strip : screen.frame.maxX - strip,
                       y: min(max(y, minY), maxY))
    }

    static func near(_ a: CGRect, _ b: CGRect, tolerance: CGFloat = 1.5) -> Bool {
        abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance &&
            abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }

    private static func area(_ r: CGRect) -> CGFloat { r.isNull ? 0 : r.width * r.height }

    private static func distance(_ p: CGPoint, to r: CGRect) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX)
        let dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return hypot(dx, dy)
    }
}
