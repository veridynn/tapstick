import Carbon.HIToolbox

/// System-wide shortcuts via Carbon, which needs no Accessibility permission.
final class HotKeys {
    static let shared = HotKeys()

    struct Shortcut {
        let keyCode: Int
        let modifiers: Int
        let label: String
    }

    static let togglePointer = Shortcut(keyCode: kVK_ANSI_T, modifiers: controlKey | optionKey | cmdKey, label: "⌃⌥⌘T")

    private var actions: [UInt32: () -> Void] = [:]
    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?

    @discardableResult
    func register(_ shortcut: Shortcut, action: @escaping () -> Void) -> Bool {
        installHandler()
        let id = UInt32(actions.count + 1)
        actions[id] = action
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(shortcut.keyCode), UInt32(shortcut.modifiers),
                                         EventHotKeyID(signature: 0x5450_5354, id: id), // 'TPST'
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else {
            NSLog("Tapstick: could not register \(shortcut.label) (status \(status))")
            return false
        }
        refs.append(ref)
        NSLog("Tapstick: registered \(shortcut.label)")
        return true
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            DispatchQueue.main.async { HotKeys.shared.actions[id.id]?() }
            return noErr
        }, 1, &spec, nil, &handler)
    }
}
