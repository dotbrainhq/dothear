import SwiftUI

/// The menu bar panel. Only the frame for now: the sign on top, where the words go at the bottom.
struct PanelView: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Sign(state: .notListening)
                Spacer()
            }
            .padding(.horizontal, Tokens.pad)
            .padding(.top, 12)
            .padding(.bottom, 10)

            Divider().overlay(Tokens.line)

            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Tokens.ok)
                    Text("On this Mac only")
                        .font(Tokens.label)
                        .foregroundStyle(Tokens.ink)
                }
                .accessibilityElement(children: .combine)
                Spacer()
                #if DEBUG
                    Button("Listening check") {
                        openWindow(id: "listening-check")
                        NSApplication.shared.activate()
                    }
                    .buttonStyle(QuietButtonStyle())
                #endif
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .buttonStyle(QuietButtonStyle())
                    .keyboardShortcut("q")
            }
            .padding(.horizontal, Tokens.pad)
            .padding(.vertical, 9)
            .background(Tokens.shell)
        }
        .frame(width: Tokens.panelWidth)
        .background(Tokens.ground)
    }
}
