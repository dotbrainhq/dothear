import AppKit
import SwiftUI

/// The keyboard focus ring for dotHear's own buttons: ink, so macOS never draws
/// its accent-colored ring around them. It shows only while the person is moving
/// with the keyboard, so a button never carries a ring just because a window opened.
struct KeyboardRing: ViewModifier {
    let radius: CGFloat
    @FocusState private var isFocused: Bool
    private let keyboard = KeyboardUse.shared

    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            .focusEffectDisabled()
            .overlay(
                RoundedRectangle(cornerRadius: radius + 3)
                    .strokeBorder(Tokens.ink, lineWidth: 1.5)
                    .padding(-3)
                    .opacity(isFocused && keyboard.isMoving ? 1 : 0)
                    .allowsHitTesting(false)
            )
    }
}

/// Whether the last thing the person did was move focus with the keyboard.
@Observable final class KeyboardUse {
    static let shared = KeyboardUse()

    private(set) var isMoving = false

    private init() {
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { [weak self] event in
            if event.type == .leftMouseDown {
                self?.isMoving = false
            } else if event.keyCode == 48 {  // Tab
                self?.isMoving = true
            }
            return event
        }
    }
}
