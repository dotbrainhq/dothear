import AppKit
import SwiftUI

/// Puts the window's close, minimise and zoom buttons on the centre line of dotHear's own
/// bar. macOS draws them for a 28 point title bar, which leaves them above the switch
/// and the search in a 52 point bar.
struct WindowButtons: NSViewRepresentable {
    static let barHeight: CGFloat = 52

    func makeNSView(context: Context) -> NSView { Placer() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Placer: NSView {
        private var watching: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            watching.forEach(NotificationCenter.default.removeObserver)
            watching = []
            guard let window else { return }
            // macOS puts the buttons back where it wants them after these.
            let names: [Notification.Name] = [
                NSWindow.didResizeNotification, NSWindow.didEndLiveResizeNotification,
                NSWindow.didExitFullScreenNotification, NSWindow.didBecomeKeyNotification,
                NSWindow.didChangeScreenNotification,
            ]
            watching = names.map { name in
                NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) {
                    [weak self] _ in
                    MainActor.assumeIsolated { self?.place() }
                }
            }
            place()
        }

        private func place() {
            guard let window, !window.styleMask.contains(.fullScreen),
                let close = window.standardWindowButton(.closeButton),
                let bar = close.superview, let holder = bar.superview
            else { return }
            let height = WindowButtons.barHeight
            holder.frame = NSRect(
                x: 0, y: window.frame.height - height, width: window.frame.width, height: height)
            bar.frame = holder.bounds
            let kinds: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
            for (index, kind) in kinds.enumerated() {
                guard let button = window.standardWindowButton(kind) else { continue }
                button.setFrameOrigin(
                    NSPoint(x: 19 + CGFloat(index) * 20, y: (height - button.frame.height) / 2))
            }
        }
    }
}
