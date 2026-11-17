import AppKit
import SwiftUI

/// The dictation pill's window. It floats over every app and never takes the keyboard,
/// so the caret stays where the words will be pasted.
final class DictationOverlay {
    private var panel: NSPanel?

    func show(_ session: DictationSession) {
        let panel = panel ?? make(session)
        self.panel = panel
        // On the screen being worked on, low and centered, clear of the Dock.
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
        if let area = (screen ?? NSScreen.main)?.visibleFrame {
            let size = panel.frame.size
            panel.setFrameOrigin(
                NSPoint(x: area.midX - size.width / 2, y: area.minY + 48))
        }
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func make(_ session: DictationSession) -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 96),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // The pill draws its own shadow, shaped to its corners.
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = NSHostingView(rootView: DictationPill(session: session))
        return panel
    }
}
