import Carbon

enum ShortcutChoice: Int, CaseIterable, Identifiable {
    case commandShiftV, controlOptionV, commandOptionV
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .commandShiftV: return "⇧⌘V"
        case .controlOptionV: return "⌃⌥V"
        case .commandOptionV: return "⌥⌘V"
        }
    }
    var modifiers: UInt32 {
        switch self {
        case .commandShiftV: return UInt32(cmdKey | shiftKey)
        case .controlOptionV: return UInt32(controlKey | optionKey)
        case .commandOptionV: return UInt32(cmdKey | optionKey)
        }
    }
}

final class GlobalShortcut {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    var onPress: (() -> Void)?

    init() {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            Unmanaged<GlobalShortcut>.fromOpaque(context).takeUnretainedValue().onPress?()
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    func register(_ choice: ShortcutChoice) -> Bool {
        // Reserve the new combination before releasing the old, so a conflict cannot disable it.
        var replacement: EventHotKeyRef?
        let id = EventHotKeyID(signature: 0x434C5256, id: 1)
        let result = RegisterEventHotKey(UInt32(kVK_ANSI_V), choice.modifiers, id,
                                         GetApplicationEventTarget(), 0, &replacement)
        guard result == noErr else { return false }
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = replacement
        return true
    }

    deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
    }
}
