import Carbon.HIToolbox

/// Shortcuts that work from any app. Carbon hot keys need no Accessibility permission.
final class HotKeys {
    static let shared = HotKeys()

    /// A shortcut that can be given back, so its keys go to other apps again.
    final class Hold {
        fileprivate let number: UInt32
        private var reference: EventHotKeyRef?

        fileprivate init(number: UInt32, reference: EventHotKeyRef?) {
            self.number = number
            self.reference = reference
        }

        func drop() {
            guard let reference else { return }
            UnregisterEventHotKey(reference)
            self.reference = nil
            HotKeys.shared.forget(number)
        }
    }

    private var actions: [UInt32: () -> Void] = [:]
    private var releases: [UInt32: () -> Void] = [:]
    private var presses: [UInt32: (key: Int, modifiers: Int)] = [:]
    private var last: UInt32 = 0

    /// While set, a pressed shortcut is handed here and does nothing else: Settings is
    /// waiting for new keys and needs to know which of dotHear's own were pressed.
    var whilePaused: ((_ key: Int, _ modifiers: Int) -> Void)?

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
        hold(key: key, modifiers: modifiers, perform: action, released: released) != nil
    }

    /// - Returns: Nil when another app already holds the shortcut.
    func hold(
        key: Int, modifiers: Int, perform action: @escaping () -> Void,
        released: (() -> Void)? = nil
    ) -> Hold? {
        last += 1
        let number = last
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(key), UInt32(modifiers), EventHotKeyID(signature: 0x6474_4872, id: number),
            GetApplicationEventTarget(), 0, &reference)
        guard status == noErr else { return nil }
        actions[number] = action
        releases[number] = released
        presses[number] = (key, modifiers)
        return Hold(number: number, reference: reference)
    }

    private func forget(_ number: UInt32) {
        actions[number] = nil
        releases[number] = nil
        presses[number] = nil
    }

    fileprivate func run(_ number: UInt32, released: Bool) {
        if let whilePaused {
            if !released, let press = presses[number] { whilePaused(press.key, press.modifiers) }
            return
        }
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
