import DotHearCore
import SwiftUI

/// The green lock and "On this Mac only": where the words go, said on every surface.
struct Stay: View {
    var more: String?

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock.fill")
                .font(.system(size: 11))
                .foregroundStyle(Tokens.ok)
            Text(more == nil ? "On this Mac only" : "On this Mac only.")
                .font(Tokens.label)
                .foregroundStyle(Tokens.ink)
            if let more {
                Text(more).font(Tokens.small).foregroundStyle(Tokens.ink2)
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

/// A shortcut, drawn as a key.
struct Kbd: View {
    let keys: String

    init(_ keys: String) { self.keys = keys }

    var body: some View {
        Text(keys)
            .font(.system(size: 11))
            .foregroundStyle(Tokens.ink2)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Tokens.line, lineWidth: 1))
            .accessibilityLabel(
                keys.replacing("⌃", with: "Control ").replacing("⌥", with: "Option ")
                    .replacing("⇧", with: "Shift ").replacing("⌘", with: "Command "))
    }
}

/// "Me" or "Them", the way every transcript names the speaker, or the person's name when
/// the meeting app showed who was speaking.
struct Who: View {
    let speaker: Speaker
    var name: String?

    init(speaker: Speaker, name: String? = nil) {
        self.speaker = speaker
        self.name = name
    }

    init(_ line: TranscriptLine) {
        speaker = line.speaker
        name = line.name
    }

    var body: some View {
        Text(name ?? speaker.rawValue)
            .font(Tokens.label)
            .foregroundStyle(speaker == .me ? Tokens.me : Tokens.ink)
            .lineLimit(1)
            .truncationMode(.tail)
            .help(name ?? "")
    }
}

/// A problem, said plainly: what happened, what is still safe, and the one thing to do.
/// A gray block with ink words. Problems never get a warning color.
struct AlertBlock<Actions: View>: View {
    let icon: String
    let title: String
    let text: String
    var roomy = false
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Tokens.ink)
                .frame(width: 16)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold).foregroundStyle(Tokens.ink)
                Text(text).foregroundStyle(Tokens.ink2).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) { actions }.padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: roomy ? 13.5 : 12.5))
        .padding(10)
        .background(Tokens.shell, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Tokens.line, lineWidth: 1))
    }
}

/// Shown after dictated words had to be copied because macOS does not let dotHear paste.
struct PasteAccessBlock: View {
    var roomy = false
    @Environment(DictationSession.self) private var dictation

    var body: some View {
        AlertBlock(
            icon: "keyboard", title: "dotHear cannot paste for you yet",
            text:
                "Your words were copied instead. Turn dotHear on under Privacy and Security, Accessibility, and dictation pastes them where you are typing.",
            roomy: roomy
        ) {
            Button("Open System Settings") { dictation.askToPaste() }
                .buttonStyle(LineButtonStyle())
        }
    }
}

/// The search box from the mockups, with room for a count on the right.
struct SearchField: View {
    let prompt: String
    @Binding var text: String
    var count: String?
    /// Return in the field: go to the next match.
    var submit: () -> Void = {}
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Tokens.ink3)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(Tokens.ink)
                .focused($isFocused)
                .onSubmit(submit)
                .onExitCommand { text = "" }
                .accessibilityLabel(prompt)
            if let count {
                Text(count)
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(Tokens.ink2)
                    .fixedSize()
            }
        }
        .padding(.horizontal, 9)
        .frame(height: Tokens.controlHeight)
        // A window should not open with the caret already in its search box.
        .onAppear { Task { isFocused = false } }
        .background(Tokens.raised, in: RoundedRectangle(cornerRadius: Tokens.controlRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.controlRadius)
                .strokeBorder(isFocused ? Tokens.ink : Tokens.line, lineWidth: isFocused ? 1.5 : 1)
        )
    }
}

/// A button's words with a small picture in front, as the mockups draw them.
struct Labeled: View {
    let words: String
    let icon: String

    init(_ words: String, icon: String) {
        self.words = words
        self.icon = icon
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold))
            Text(words)
        }
    }
}

enum Clipboard {
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// A copy button that says "Copied" for a moment, so the person knows it worked.
struct CopyButton: View {
    let words: String
    var icon: String? = "doc.on.doc"
    let text: () -> String
    @State private var copied = false

    var body: some View {
        Button {
            Clipboard.copy(text())
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.6))
                copied = false
            }
        } label: {
            if let icon {
                Labeled(copied ? "Copied" : words, icon: copied ? "checkmark" : icon)
            } else {
                Text(copied ? "Copied" : words)
            }
        }
        .buttonStyle(LineButtonStyle())
    }
}
