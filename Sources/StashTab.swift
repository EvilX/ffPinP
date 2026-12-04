import Cocoa

/// The little blurred "pull tab" drawn over the visible strip of a stashed PiP window.
final class StashTab {
    var onClick: (() -> Void)?

    private let panel: NSPanel
    private let chevron = NSImageView()
    private static let radius: CGFloat = 9

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let effect = NSVisualEffectView()
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.maskImage = Self.mask()
        panel.contentView = effect

        let click = ClickView()
        click.onClick = { [weak self] in self?.onClick?() }
        click.autoresizingMask = [.width, .height]
        click.frame = effect.bounds
        effect.addSubview(click)

        chevron.contentTintColor = .white
        chevron.imageScaling = .scaleProportionallyUpOrDown
        effect.addSubview(chevron, positioned: .below, relativeTo: click)
    }

    /// `strip` is the visible part of the stashed window, in CG coordinates.
    func show(over strip: CGRect, side: Side) {
        // Extend past the screen edge so that only the inner corners look rounded.
        var r = Geometry.flip(strip)
        r.size.width += Self.radius
        if side == .left { r.origin.x -= Self.radius }
        panel.setFrame(r, display: true)

        let name = side == .left ? "chevron.compact.right" : "chevron.compact.left"
        chevron.image = NSImage(systemSymbolName: name, accessibilityDescription: tr("tab.show"))?
            .withSymbolConfiguration(.init(pointSize: 26, weight: .medium))
        let w: CGFloat = 16, h: CGFloat = 36
        let cx = (side == .left ? Self.radius : 0) + (strip.width - w) / 2
        chevron.frame = NSRect(x: cx, y: (r.height - h) / 2, width: w, height: h)
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }

    private static func mask() -> NSImage {
        let d = radius * 2 + 1
        let image = NSImage(size: NSSize(width: d, height: d), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

private final class ClickView: NSView {
    var onClick: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}
