import Cocoa
import ServiceManagement

/// Looks a string up in Resources/<language>.lproj/Localizable.strings; macOS picks the language.
func tr(_ key: String) -> String { NSLocalizedString(key, comment: "") }

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let controller = PiPController()
    private var statusItem: NSStatusItem!
    private let margins: [CGFloat] = [8, 12, 16, 20, 24, 32]

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        // Keeps the position the user Cmd-dragged it to, across launches and rebuilds.
        statusItem.autosaveName = "FFPiP"
        let icon = NSImage(systemSymbolName: "pip.fill", accessibilityDescription: "FFPiP")
        icon?.isTemplate = true
        statusItem.button?.image = icon
        statusItem.button?.toolTip = "FFPiP"
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        // Shows the system prompt the first time; the controller starts working as soon as access is granted.
        let prompt = "AXTrustedCheckOptionPrompt" as CFString
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        controller.start()

        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let item = self?.statusItem else { return }
            log("status item: visible=\(item.isVisible) image=\(item.button?.image != nil) "
                + "frame=\(item.button?.window?.frame ?? .zero) screen=\(item.button?.window?.screen?.frame ?? .zero) "
                + "occlusion.visible=\(item.button?.window?.occlusionState.contains(.visible) ?? false)")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.restoreAll()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !AXIsProcessTrusted() {
            menu.addItem(item(tr("menu.accessibility"), #selector(openAccessibility)))
            menu.addItem(.separator())
        }
        menu.addItem(item(tr("menu.enabled"), #selector(toggleEnabled), on: Settings.enabled))

        let marginItem = NSMenuItem(title: tr("menu.margin"), action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for m in margins {
            let i = item("\(Int(m)) pt", #selector(setMargin(_:)), on: Settings.margin == m)
            i.tag = Int(m)
            sub.addItem(i)
        }
        marginItem.submenu = sub
        menu.addItem(marginItem)

        menu.addItem(item(tr("menu.login"), #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled))
        menu.addItem(.separator())
        menu.addItem(item(tr("menu.about"), #selector(showAbout)))
        menu.addItem(item(tr("menu.quit"), #selector(quit)))
    }

    private func item(_ title: String, _ action: Selector, on: Bool = false) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        i.state = on ? .on : .off
        return i
    }

    @objc private func toggleEnabled() {
        if Settings.enabled { controller.restoreAll() }
        Settings.enabled.toggle()
        controller.invalidate()
    }

    @objc private func setMargin(_ sender: NSMenuItem) {
        Settings.margin = CGFloat(sender.tag)
        controller.invalidate()
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("FFPiP: login item: \(error.localizedDescription)")
        }
    }

    @objc private func openAccessibility() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc private func showAbout() {
        // The standard About panel: icon, name, version and copyright come from Info.plist.
        let credits = NSMutableAttributedString(
            string: tr("about.description") + "\n\n",
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor])
        let url = "https://github.com/EvilX/ffPinP"
        credits.append(NSAttributedString(
            string: "github.com/EvilX/ffPinP",
            attributes: [.font: NSFont.systemFont(ofSize: 11), .link: URL(string: url)!]))
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        credits.addAttribute(.paragraphStyle, value: centered, range: NSRange(location: 0, length: credits.length))

        // A menu bar app is never active on its own; without this the panel opens behind other windows.
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
