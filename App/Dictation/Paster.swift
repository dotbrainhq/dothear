import AppKit
import ApplicationServices

/// Puts dictated words where the person is typing.
enum Paster {
    /// macOS lets dotHear press keys in other apps only with the Accessibility permission.
    static var canPaste: Bool { AXIsProcessTrusted() }

    /// Pastes into the app in front and puts the clipboard back the way it was.
    /// - Returns: False when dotHear may not paste; the words are left on the clipboard.
    @discardableResult
    static func deliver(_ text: String) -> Bool {
        let board = NSPasteboard.general
        guard canPaste else {
            board.clearContents()
            board.setString(text, forType: .string)
            return false
        }
        let kept = contents(of: board)
        board.clearContents()
        board.setString(text, forType: .string)
        let ours = board.changeCount
        press(key: 9, with: .maskCommand)  // V
        Task {
            // The app in front reads the clipboard a moment after the key press.
            try? await Task.sleep(for: .milliseconds(600))
            // Something copied in the meantime is newer than what was kept.
            guard board.changeCount == ours else { return }
            board.clearContents()
            board.writeObjects(kept)
        }
        return true
    }

    /// Shows macOS's own request and opens the list where dotHear is switched on.
    static func askToPaste() {
        // The string is the value of `kAXTrustedCheckOptionPrompt`, which is not safe to
        // read under Swift 6 concurrency checking.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        let address = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }

    private static func contents(of board: NSPasteboard) -> [NSPasteboardItem] {
        (board.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }

    private static func press(key: CGKeyCode, with flags: CGEventFlags) {
        let source = CGEventSource(stateID: .combinedSessionState)
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: isDown)
            // Set outright, so the shortcut's own keys still being down do not leak in.
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }
}
