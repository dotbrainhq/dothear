import DotHearCore
import SwiftUI

/// The dictation shortcut in Settings: the keys, Change, and Reset once it was changed.
/// Change turns the keys into a field that waits for the next press.
struct DictateLine: View {
    @Environment(DictationSession.self) private var dictation
    @Environment(\.controlActiveState) private var window
    private var shortcut: DictationShortcut { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Dictate").font(Tokens.body).foregroundStyle(Tokens.ink)
                    Text("Hold to talk, or tap to keep listening.")
                        .font(Tokens.small)
                        .foregroundStyle(Tokens.ink2)
                }
                Spacer(minLength: 8)
                if shortcut.isAsking {
                    Text("Press the new keys")
                        .font(Tokens.small)
                        .foregroundStyle(Tokens.ink2)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 7))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7).strokeBorder(Tokens.ink, lineWidth: 1.5))
                    Button("Cancel") { shortcut.cancel() }
                        .buttonStyle(LineButtonStyle())
                } else {
                    Kbd(shortcut.current.label)
                    Button("Change") { shortcut.ask() }
                        .buttonStyle(LineButtonStyle())
                        .accessibilityLabel("Change the dictation shortcut")
                    if shortcut.isChanged {
                        Button("Reset") { shortcut.reset() }
                            .buttonStyle(LineButtonStyle())
                            .accessibilityLabel(
                                "Reset the dictation shortcut to \(Shortcut.dictation.spoken)")
                    }
                }
            }
            under
        }
        .padding(.vertical, 9)
        .overlay(alignment: .bottom) { Rectangle().fill(Tokens.lineSoft).frame(height: 1) }
        .task {
            // macOS does not say when the permission changes, so look while this is on screen.
            while !Task.isCancelled {
                shortcut.lookAgain()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onChange(of: window) { _, state in
            if state != .key { shortcut.cancel() }
        }
        .onDisappear { shortcut.cancel() }
    }

    /// The one line under the row: why keys were refused, what to press, or what a single
    /// key does to its usual job.
    @ViewBuilder private var under: some View {
        if let refusal = shortcut.refusal {
            said(refusal.reason, then: refusal.advice)
        } else if shortcut.isAsking {
            said(nil, then: "Press keys together, like ⌃⌥D, or one key by itself: right ⌥ or right ⌘.")
        } else if shortcut.needsAccess {
            HStack(alignment: .center, spacing: 12) {
                said(
                    "One key by itself needs Accessibility.",
                    then:
                        "It is the permission dotHear already uses to paste. Until then, \(Shortcut.dictation.label) still works."
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("Open System Settings") { dictation.askToPaste() }
                    .buttonStyle(LineButtonStyle())
            }
        } else if let note = shortcut.current.note {
            said(nil, then: note)
        }
    }

    private func said(_ strong: String?, then rest: String) -> some View {
        (Text(strong.map { $0 + " " } ?? "").fontWeight(.semibold).foregroundStyle(Tokens.ink)
            + Text(rest).foregroundStyle(Tokens.ink2))
            .font(Tokens.small)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(strong == nil ? [] : .updatesFrequently)
    }
}

/// A plain text box under the shortcuts, for trying dictation without leaving Settings.
struct ShortcutTrial: View {
    @State private var words = ""

    var body: some View {
        TextEditor(text: $words)
            .font(.system(size: 13))
            .foregroundStyle(Tokens.ink)
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 6)
            .padding(.vertical, 8)
            .frame(height: 62)
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Tokens.line, lineWidth: 1))
            .overlay(alignment: .topLeading) {
                if words.isEmpty {
                    Text("Click here, hold \(DictationShortcut.shared.label) and say something.")
                        .font(.system(size: 13))
                        .foregroundStyle(Tokens.ink3)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                }
            }
            .accessibilityLabel("Try the shortcut")
            .padding(.top, 2)
    }
}
