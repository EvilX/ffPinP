import Cocoa
import ApplicationServices

// Private but long-stable API (used by most window managers) mapping an AX window to its CGWindowID.
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

enum Settings {
    private static let d = UserDefaults.standard
    static var enabled: Bool {
        get { d.object(forKey: "enabled") as? Bool ?? true }
        set { d.set(newValue, forKey: "enabled") }
    }
    /// Gap between the PiP window and the edges of the usable screen area.
    static var margin: CGFloat {
        get { CGFloat(d.object(forKey: "margin") as? Double ?? 20) }
        set { d.set(Double(newValue), forKey: "margin") }
    }
    /// Width of the part of a stashed window that stays on screen.
    static var strip: CGFloat { CGFloat(d.object(forKey: "strip") as? Double ?? 28) }
    static var verbose = CommandLine.arguments.contains("--verbose")
}

func log(_ message: @autoclosure () -> String) {
    if Settings.verbose { FileHandle.standardError.write(Data((message() + "\n").utf8)) }
}

private final class Tracked {
    let id: CGWindowID
    let element: AXUIElement
    var stash: Side?
    var animation: Timer?
    /// Frame the window had when we last finished settling it; we leave it alone until it changes.
    var restFrame: CGRect?
    lazy var tab = StashTab()
    var tabCreated = false

    init(id: CGWindowID, element: AXUIElement) {
        self.id = id
        self.element = element
    }

    var frame: CGRect? {
        var p: CFTypeRef?, s: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &p) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &s) == .success,
              let p, let s else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &origin)
        AXValueGetValue(s as! AXValue, .cgSize, &size)
        return CGRect(origin: origin, size: size)
    }

    func move(to origin: CGPoint) {
        var o = origin
        if let v = AXValueCreate(.cgPoint, &o) {
            AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, v)
        }
    }

    func stopAnimation() {
        animation?.invalidate()
        animation = nil
    }

    func hideTab() { if tabCreated { tab.hide() } }
}

final class PiPController {
    private static let extraBundleIDs: Set<String> = [
        "app.zen-browser.zen", "io.gitlab.librewolf-community", "net.waterfox.waterfox", "org.torproject.torbrowser",
    ]

    private var tracked: [CGWindowID: Tracked] = [:]
    private var scanTimer: Timer?
    private var monitors: [Any] = []
    private var dragSamples: [(time: TimeInterval, point: CGPoint)] = []

    func start() {
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.scan() }
        RunLoop.main.add(timer, forMode: .common)
        scanTimer = timer

        let add = { (mask: NSEvent.EventTypeMask, handler: @escaping (NSEvent) -> Void) in
            if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: handler) { self.monitors.append(m) }
        }
        add(.leftMouseDown) { [weak self] _ in
            // The user grabbed something: never fight them for the window.
            self?.dragSamples.removeAll()
            self?.tracked.values.forEach { $0.stopAnimation() }
        }
        add(.leftMouseDragged) { [weak self] event in
            guard let self, !self.tracked.isEmpty else { return }
            self.dragSamples.append((event.timestamp, NSEvent.mouseLocation))
            self.dragSamples.removeAll { event.timestamp - $0.time > 0.12 }
        }
        add(.leftMouseUp) { [weak self] event in
            guard let self, !self.tracked.isEmpty else { return }
            let velocity = self.releaseVelocity(at: event.timestamp)
            self.dragSamples.removeAll()
            // Give Firefox a moment to commit the final position of the drag.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                guard Settings.enabled else { return }
                self.tracked.values.forEach { self.settle($0, release: velocity) }
            }
        }
        scan()
    }

    /// Brings every stashed window back on screen (used when disabling or quitting).
    func restoreAll() {
        for t in tracked.values {
            t.stopAnimation()
            t.hideTab()
            guard t.stash != nil, let frame = t.frame, let screen = Geometry.screen(for: frame) else { continue }
            t.stash = nil
            t.move(to: Geometry.nearestCorner(on: screen, size: frame.size,
                                              to: CGPoint(x: frame.midX, y: frame.midY), margin: Settings.margin))
            t.restFrame = nil
        }
    }

    /// Forces all windows to be re-laid out, e.g. after the margin setting changed.
    func invalidate() {
        tracked.values.forEach { $0.restFrame = nil }
        scan()
    }

    // MARK: - Discovery

    private func scan() {
        guard Settings.enabled, AXIsProcessTrusted() else { return }

        var found: [CGWindowID: pid_t] = [:]
        let pids = Set(NSWorkspace.shared.runningApplications.filter(Self.isTarget).map(\.processIdentifier))
        if !pids.isEmpty,
           let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] {
            for w in list {
                // Firefox's PiP window is its only "always on top" (floating level) window.
                guard let pid = w[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid),
                      w[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.floatingWindow)),
                      let id = w[kCGWindowNumber as String] as? CGWindowID,
                      let b = w[kCGWindowBounds as String] as? [String: CGFloat],
                      b["Width"] ?? 0 >= 100, b["Height"] ?? 0 >= 56 else { continue }
                found[id] = pid
            }
        }

        for (id, t) in tracked where found[id] == nil {
            log("lost window \(id)")
            t.stopAnimation()
            t.hideTab()
            tracked[id] = nil
        }
        for (id, pid) in found where tracked[id] == nil {
            guard let element = Self.axWindow(id: id, pid: pid) else {
                log("window \(id): no matching AX element yet")
                continue
            }
            AXUIElementSetMessagingTimeout(element, 0.25)
            let t = Tracked(id: id, element: element)
            if let frame = t.frame, let screen = Geometry.screen(for: frame) {
                // Recognise a window we stashed earlier (other Space, app restart, …).
                if frame.minX < screen.frame.minX - 1 { t.stash = .left }
                if frame.maxX > screen.frame.maxX + 1 { t.stash = .right }
                log("tracking window \(id) frame=\(frame) stash=\(String(describing: t.stash))")
            }
            tracked[id] = t
        }

        if NSEvent.pressedMouseButtons == 0 {
            tracked.values.forEach { settle($0, release: nil) }
        }
    }

    private static func isTarget(_ app: NSRunningApplication) -> Bool {
        guard let id = app.bundleIdentifier, app.activationPolicy == .regular else { return false }
        return id.hasPrefix("org.mozilla.") || extraBundleIDs.contains(id)
    }

    private static func axWindow(id: CGWindowID, pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        for attribute in [kAXWindowsAttribute, kAXChildrenAttribute] {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, attribute as CFString, &value) == .success,
                  let windows = value as? [AXUIElement] else { continue }
            for w in windows {
                var wid: CGWindowID = 0
                if _AXUIElementGetWindow(w, &wid) == .success, wid == id { return w }
            }
        }
        return nil
    }

    // MARK: - Layout

    /// Moves a window to where it belongs. `release` is the pointer velocity (CG points/s) when the call
    /// follows a mouse-up, nil for periodic checks.
    private func settle(_ t: Tracked, release: CGVector?) {
        guard t.animation == nil, let frame = t.frame, let screen = Geometry.screen(for: frame) else { return }
        if let rest = t.restFrame, Geometry.near(rest, frame) { return }
        // Firefox can take its PiP window full screen (double click); leave that alone.
        if frame.width >= screen.frame.width - 2, frame.height >= screen.frame.height - 2 { return }

        let margin = Settings.margin
        let center = CGPoint(x: frame.midX, y: frame.midY)
        var aim = center

        if let v = release {
            // Like the system PiP: the window continues in the direction it was thrown.
            aim = CGPoint(x: center.x + v.dx * 0.2, y: center.y + v.dy * 0.2)
            t.stash = nil
            if frame.minX < screen.frame.minX - 1, aim.x < screen.frame.minX,
               Geometry.canStash(on: screen, side: .left, y: center.y) {
                t.stash = .left
            } else if frame.maxX > screen.frame.maxX + 1, aim.x > screen.frame.maxX,
                      Geometry.canStash(on: screen, side: .right, y: center.y) {
                t.stash = .right
            }
        } else if let side = t.stash, !Geometry.canStash(on: screen, side: side, y: center.y) {
            t.stash = nil // display arrangement changed
        }

        let target: CGPoint
        if let side = t.stash {
            target = Geometry.stashOrigin(on: screen, size: frame.size, side: side, y: frame.minY,
                                          strip: Settings.strip, margin: margin)
        } else {
            target = Geometry.nearestCorner(on: screen, size: frame.size, to: aim, margin: margin)
        }
        log("settle \(t.id): \(frame.origin) -> \(target) stash=\(String(describing: t.stash))")
        animate(t, from: frame.origin, to: target)
    }

    private func animate(_ t: Tracked, from: CGPoint, to: CGPoint) {
        t.hideTab()
        let distance = hypot(to.x - from.x, to.y - from.y)
        guard distance > 1.5 else {
            finish(t)
            return
        }
        let duration = min(0.38, max(0.18, Double(distance) / 2200))
        let started = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self, weak t] timer in
            guard let self, let t else {
                timer.invalidate()
                return
            }
            let p = min(1, (CACurrentMediaTime() - started) / duration)
            let e = CGFloat(1 - pow(1 - p, 3))
            t.move(to: CGPoint(x: from.x + (to.x - from.x) * e, y: from.y + (to.y - from.y) * e))
            if p >= 1 {
                t.stopAnimation()
                self.finish(t)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        t.animation = timer
    }

    private func finish(_ t: Tracked) {
        // Remember where the window actually ended up, so a browser that refuses a position
        // can't make us retry forever.
        t.restFrame = t.frame
        guard let side = t.stash, let frame = t.restFrame, let screen = Geometry.screen(for: frame) else {
            t.hideTab()
            return
        }
        let strip = frame.intersection(screen.frame)
        guard !strip.isNull, strip.width >= 4 else { return }
        t.tabCreated = true
        t.tab.onClick = { [weak self, weak t] in
            guard let self, let t else { return }
            t.stash = nil
            t.restFrame = nil
            self.settle(t, release: nil)
        }
        t.tab.show(over: strip, side: side)
    }

    private func releaseVelocity(at time: TimeInterval) -> CGVector {
        guard let first = dragSamples.first, let last = dragSamples.last,
              time - last.time < 0.08, last.time - first.time > 0.01 else { return .zero }
        let dt = CGFloat(last.time - first.time)
        // AppKit's y axis points up, ours points down.
        var v = CGVector(dx: (last.point.x - first.point.x) / dt, dy: -(last.point.y - first.point.y) / dt)
        let speed = hypot(v.dx, v.dy), limit: CGFloat = 6000
        if speed > limit { v = CGVector(dx: v.dx / speed * limit, dy: v.dy / speed * limit) }
        return v
    }
}
