import AppKit
import Carbon.HIToolbox
import DotHearCore

/// The shortcut that starts a dictation: which keys, whether they work right now, and
/// the wait for new ones in Settings.
@Observable
final class DictationShortcut {
    static let shared = DictationShortcut()
    static let key = "dictationShortcut"

    /// What the person chose.
    private(set) var current: Shortcut
    /// True while Settings waits for new keys. No shortcut starts anything meanwhile.
    private(set) var isAsking = false
    /// Why the last keys pressed in Settings were turned down.
    private(set) var refusal: Shortcut.Refusal?
    /// A single key is chosen and macOS does not let dotHear see it yet.
    private(set) var needsAccess = false

    var pressed: () -> Void = {}
    var released: () -> Void = {}
    /// A single key turned out to be the start of typing.
    var abandoned: () -> Void = {}

    private var hold: HotKeys.Hold?
    private var watch: LoneKeyWatch?
    private var monitors: [Any] = []
    private var asking: Any?
    private var candidate: Shortcut.LoneKey?

    /// dotHear's other shortcuts, which dictation cannot take.
    private static let own: [(shortcut: Shortcut, does: String)] = [
        (
            .keys(.init(code: kVK_ANSI_M, modifiers: [.control, .option], name: "M")),
            "starts a meeting"
        ),
        (
            .keys(.init(code: kVK_ANSI_K, modifiers: [.control, .option], name: "K")),
            "marks a moment"
        ),
    ]

    private init() {
        let saved = UserDefaults.standard.string(forKey: Self.key)
        current = saved.flatMap(Shortcut.init(saved:)) ?? .dictation
    }

    /// The keys that start a dictation right now.
    var label: String { (needsAccess ? Shortcut.dictation : current).label }

    var isChanged: Bool { current != .dictation }

    // MARK: Listening for the keys

    /// - Returns: False when the keys could not be claimed.
    @discardableResult
    func install() -> Bool {
        uninstall()
        switch current {
        case .keys(let keys):
            return claim(keys)
        case .alone(let key):
            // Other apps' key presses are only shown to an app with Accessibility.
            guard Paster.canPaste else {
                needsAccess = true
                if case .keys(let keys) = Shortcut.dictation { claim(keys) }
                return true
            }
            watch = LoneKeyWatch(key)
            let kinds: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]
            let elsewhere = NSEvent.addGlobalMonitorForEvents(matching: kinds) { [weak self] in
                self?.follow($0)
            }
            let here = NSEvent.addLocalMonitorForEvents(matching: kinds) { [weak self] in
                self?.follow($0)
                return $0
            }
            monitors = [elsewhere, here].compactMap { $0 }
            return true
        }
    }

    @discardableResult
    private func claim(_ keys: Shortcut.Keys) -> Bool {
        hold = HotKeys.shared.hold(
            key: keys.code, modifiers: Self.carbon(keys.modifiers),
            perform: { [weak self] in self?.pressed() },
            released: { [weak self] in self?.released() })
        return hold != nil
    }

    private func uninstall() {
        hold?.drop()
        hold = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        watch = nil
        needsAccess = false
    }

    private func follow(_ event: NSEvent) {
        let change =
            event.type == .flagsChanged
            ? watch?.modifiersChanged(to: event.modifierFlags.rawValue) : watch?.keyPressed()
        switch change {
        case .pressed: pressed()
        case .released: released()
        case .abandoned: abandoned()
        case nil: break
        }
    }

    /// Called when the person comes back to dotHear, in case they allowed Accessibility.
    func lookAgain() {
        if needsAccess, Paster.canPaste { install() }
    }

    // MARK: Changing it

    func ask() {
        guard !isAsking else { return }
        uninstall()
        isAsking = true
        refusal = nil
        candidate = nil
        HotKeys.shared.whilePaused = { [weak self] key, modifiers in
            guard
                let mine = Self.own.first(where: {
                    guard case .keys(let keys) = $0.shortcut else { return false }
                    return keys.code == key && Self.carbon(keys.modifiers) == modifiers
                })
            else { return }
            self?.offer(mine.shortcut)
        }
        asking = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) {
            [weak self] event in
            self?.hear(event)
            return nil
        }
    }

    /// Stops waiting and keeps the shortcut as it was.
    func cancel() {
        guard isAsking else { return }
        endAsking()
        install()
    }

    func reset() {
        endAsking()
        current = .dictation
        UserDefaults.standard.removeObject(forKey: Self.key)
        if !install() { refusal = current.taken }
    }

    private func endAsking() {
        isAsking = false
        refusal = nil
        candidate = nil
        HotKeys.shared.whilePaused = nil
        if let asking { NSEvent.removeMonitor(asking) }
        asking = nil
    }

    private func hear(_ event: NSEvent) {
        if event.type == .keyDown {
            candidate = nil
            guard !event.isARepeat else { return }
            if event.keyCode == kVK_Escape { return cancel() }
            let keys = Shortcut.Keys(
                code: Int(event.keyCode), modifiers: Self.modifiers(event.modifierFlags),
                name: Self.name(of: event))
            return offer(.keys(keys))
        }
        // A modifier pressed and let go with nothing in between is a key by itself.
        let held = event.modifierFlags.intersection([.control, .option, .shift, .command])
        if let key = Shortcut.LoneKey(code: Int(event.keyCode)), !held.isEmpty {
            candidate = held == Self.flag(of: key) ? key : nil
        } else if held.isEmpty, let key = candidate, key.code == Int(event.keyCode) {
            candidate = nil
            offer(.alone(key))
        } else {
            candidate = nil
        }
    }

    private func offer(_ shortcut: Shortcut) {
        if let refusal = shortcut.refusal(own: Self.own) {
            self.refusal = refusal
            return
        }
        if case .keys(let keys) = shortcut, Self.macOSUses(keys) {
            refusal = shortcut.taken
            return
        }
        let before = current
        current = shortcut
        guard install() else {
            current = before
            uninstall()
            refusal = shortcut.taken
            return
        }
        UserDefaults.standard.set(shortcut.saved, forKey: Self.key)
        endAsking()
    }

    // MARK: Keys and their names

    private static func carbon(_ modifiers: Shortcut.Modifiers) -> Int {
        (modifiers.contains(.control) ? controlKey : 0)
            | (modifiers.contains(.option) ? optionKey : 0)
            | (modifiers.contains(.shift) ? shiftKey : 0)
            | (modifiers.contains(.command) ? cmdKey : 0)
    }

    private static func modifiers(_ flags: NSEvent.ModifierFlags) -> Shortcut.Modifiers {
        var modifiers: Shortcut.Modifiers = []
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        return modifiers
    }

    private static func flag(of key: Shortcut.LoneKey) -> NSEvent.ModifierFlags {
        key == .rightOption ? .option : .command
    }

    private static let named: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "Return", kVK_Tab: "Tab", kVK_Delete: "Delete",
        kVK_ForwardDelete: "Forward Delete", kVK_LeftArrow: "←", kVK_RightArrow: "→",
        kVK_DownArrow: "↓", kVK_UpArrow: "↑", kVK_Home: "Home", kVK_End: "End",
        kVK_PageUp: "Page Up", kVK_PageDown: "Page Down",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
    ]

    /// What is printed on the key, on this Mac's keyboard layout.
    private static func name(of event: NSEvent) -> String {
        if let name = named[Int(event.keyCode)] { return name }
        let typed = event.characters(byApplyingModifiers: [])?.uppercased() ?? ""
        let isPrintable = typed.unicodeScalars.allSatisfy {
            !CharacterSet.controlCharacters.contains($0) && !CharacterSet.whitespaces.contains($0)
        }
        return typed.isEmpty || !isPrintable ? "Key \(event.keyCode)" : typed
    }

    /// True when the keys are one of macOS's own shortcuts that is switched on.
    private static func macOSUses(_ keys: Shortcut.Keys) -> Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr,
            let entries = list?.takeRetainedValue() as? [[String: Any]]
        else { return false }
        return entries.contains { entry in
            entry[kHISymbolicHotKeyEnabled as String] as? Bool == true
                && entry[kHISymbolicHotKeyCode as String] as? Int == keys.code
                && entry[kHISymbolicHotKeyModifiers as String] as? Int == carbon(keys.modifiers)
        }
    }
}
