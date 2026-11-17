import Carbon.HIToolbox

/// Shortcuts that work from any app. Carbon hot keys need no Accessibility permission.
final class HotKeys {
    static let shared = HotKeys()

    private var actions: [UInt32: () -> Void] = [:]
    private var releases: [UInt32: () -> Void] = [:]

    private init() {
        var kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        InstallEventHandler(GetApplicationEventTarget(), hotKeyChanged, 2, &kinds, nil, nil)
    }

    /// - Returns: False when another app already holds the shortcut.
    @discardableResult
    func on(
        key: Int, modifiers: Int, perform action: @escaping () -> Void,
        released: (() -> Void)? = nil
    ) -> Bool {
        let number = UInt32(actions.count + 1)
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(key), UInt32(modifiers), EventHotKeyID(signature: 0x6474_4872, id: number),
            GetApplicationEventTarget(), 0, &reference)
        guard status == noErr else { return false }
        actions[number] = action
        releases[number] = released
        return true
    }

    fileprivate func run(_ number: UInt32, released: Bool) {
        (released ? releases : actions)[number]?()
    }
}

private nonisolated func hotKeyChanged(
    _: EventHandlerCallRef?, event: EventRef?, _: UnsafeMutableRawPointer?
) -> OSStatus {
    var id = EventHotKeyID()
    GetEventParameter(
        event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
        MemoryLayout<EventHotKeyID>.size, nil, &id)
    let number = id.id
    let released = GetEventKind(event) == UInt32(kEventHotKeyReleased)
    // Carbon delivers hot keys on the main thread.
    MainActor.assumeIsolated { HotKeys.shared.run(number, released: released) }
    return noErr
}
