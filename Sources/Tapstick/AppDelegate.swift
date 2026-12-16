import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let cursor = CursorController.shared
    private var statusItem: NSStatusItem!
    private var settingsOpener: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        cursor.onChange = { [weak self] in self?.updateIcon() }
        HotKeys.shared.action = { [weak self] in self?.togglePointer() }
        HotKeys.shared.register(Prefs.shared.shortcut)

        if Prefs.shared.lastEnabled { cursor.enable() }
        updateIcon()
        if CommandLine.arguments.contains("--demo") { runDemo() }
    }

    /// Opens Settings and taps, calm then fast, for checking the app without clicking.
    private func runDemo() {
        openSettings()
        cursor.enable()
        // Four calm taps, then a fast burst that drives the effects to full size.
        let calm: [Double] = (0..<4).map { 1 + Double($0) * 0.6 }
        let fast: [Double] = (0..<14).map { 3.6 + Double($0) * 0.15 }
        let times = calm + fast
        for time in times {
            DispatchQueue.main.asyncAfter(deadline: .now() + time) { [weak self] in self?.cursor.poke() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        cursor.shutdown()
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let pointer = item("Show Hand Pointer", #selector(togglePointer))
        if let shortcut = HotKeys.shared.current {
            pointer.keyEquivalent = shortcut.menuKey
            pointer.keyEquivalentModifierMask = shortcut.menuModifiers
        }
        pointer.state = cursor.isEnabled ? .on : .off
        menu.addItem(pointer)

        menu.addItem(.separator())
        let pointers = NSMenu()
        for pointer in PointerKind.allCases {
            let entry = item(pointer.title, #selector(pickPointer(_:)))
            entry.representedObject = pointer.rawValue
            entry.state = Prefs.shared.pointer == pointer ? .on : .off
            pointers.addItem(entry)
        }
        let styles = Prefs.shared.pointer.styles
        if !styles.isEmpty {
            pointers.addItem(.separator())
            pointers.addItem(.sectionHeader(title: "Tap Style"))
            for style in styles {
                let entry = item(style.title, #selector(pickStyle(_:)))
                entry.representedObject = style.rawValue
                entry.state = Prefs.shared.gloveStyle == style ? .on : .off
                pointers.addItem(entry)
            }
        }
        let styleItem = NSMenuItem(title: "Pointer", action: nil, keyEquivalent: "")
        styleItem.submenu = pointers
        menu.addItem(styleItem)
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Tapstick", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func updateIcon() {
        let name = cursor.isEnabled ? "hand.point.up.left.fill" : "hand.point.up.left"
        statusItem.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: "Tapstick")
    }

    // MARK: - Actions

    @objc private func togglePointer() {
        if cursor.isEnabled {
            cursor.disable()
        } else {
            cursor.enable()
        }
        updateIcon()
    }

    @objc private func pickPointer(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let pointer = PointerKind(rawValue: raw) else { return }
        Prefs.shared.pointer = pointer
    }

    @objc private func pickStyle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let style = TapStyle(rawValue: raw) else { return }
        Prefs.shared.gloveStyle = style
    }

    @objc private func openSettings() {
        if settingsOpener == nil {
            // Never shown; it only keeps a SwiftUI view alive that can reach the Settings scene.
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsOpener()))
            window.isReleasedWhenClosed = false
            settingsOpener = window
        }
        NSApp.activate(ignoringOtherApps: true)
        NotificationCenter.default.post(name: SettingsOpener.request, object: nil)
    }
}
