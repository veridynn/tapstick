import AppKit
import Carbon.HIToolbox

/// The system-wide show/hide shortcut, via Carbon, which needs no Accessibility permission.
final class HotKeys {
    static let shared = HotKeys()

    struct Shortcut: Equatable, Codable {
        var keyCode: Int
        /// Carbon modifier mask.
        var modifiers: Int
        /// What the key shows, e.g. "T" or "Space".
        var key: String

        static let standard = Shortcut(keyCode: kVK_ANSI_T, modifiers: controlKey | optionKey, key: "T")

        var label: String {
            [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
                .filter { modifiers & $0.0 != 0 }.map(\.1).joined() + key
        }

        /// Reads a pressed key. Needs ⌃, ⌥ or ⌘, so typing never triggers it.
        init?(event: NSEvent) {
            let flags = event.modifierFlags
            guard !flags.isDisjoint(with: [.control, .option, .command]), let key = Self.name(of: event) else { return nil }
            keyCode = Int(event.keyCode)
            modifiers = (flags.contains(.control) ? controlKey : 0) | (flags.contains(.option) ? optionKey : 0)
                | (flags.contains(.shift) ? shiftKey : 0) | (flags.contains(.command) ? cmdKey : 0)
            self.key = key
        }

        init(keyCode: Int, modifiers: Int, key: String) {
            self.keyCode = keyCode
            self.modifiers = modifiers
            self.key = key
        }

        /// For showing the shortcut in the menu; only single-character keys can be shown there.
        var menuKey: String { key.count == 1 ? key.lowercased() : key == "Space" ? " " : "" }
        var menuModifiers: NSEvent.ModifierFlags {
            var flags: NSEvent.ModifierFlags = []
            if modifiers & controlKey != 0 { flags.insert(.control) }
            if modifiers & optionKey != 0 { flags.insert(.option) }
            if modifiers & shiftKey != 0 { flags.insert(.shift) }
            if modifiers & cmdKey != 0 { flags.insert(.command) }
            return flags
        }

        private static let special: [Int: String] = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
            kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        ]

        private static func name(of event: NSEvent) -> String? {
            if let name = special[Int(event.keyCode)] { return name }
            guard let chars = event.charactersIgnoringModifiers?.uppercased(), !chars.isEmpty,
                  Int(event.keyCode) != kVK_Escape else { return nil }
            return chars
        }
    }

    /// Runs when the shortcut is pressed.
    var action: (() -> Void)?
    private(set) var current: Shortcut?
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?

    /// Uses `shortcut` instead of the current one. Returns false, keeping the current one,
    /// if another app already holds it.
    @discardableResult
    func register(_ shortcut: Shortcut) -> Bool {
        installHandler()
        let previous = current
        pause()
        if grab(shortcut) {
            current = shortcut
            return true
        }
        if let previous { _ = grab(previous) }
        return false
    }

    /// Lets the keys through, e.g. while a new shortcut is being recorded.
    func pause() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }

    func resume() {
        if let current, ref == nil { _ = grab(current) }
    }

    private func grab(_ shortcut: Shortcut) -> Bool {
        var newRef: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(shortcut.keyCode), UInt32(shortcut.modifiers),
                                         EventHotKeyID(signature: 0x5450_5354, id: 1), // 'TPST'
                                         GetApplicationEventTarget(), 0, &newRef)
        guard status == noErr, let newRef else { return false }
        ref = newRef
        return true
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { HotKeys.shared.action?() }
            return noErr
        }, 1, &spec, nil, &handler)
    }
}
