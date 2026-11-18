import SwiftUI

/// What the person sees while dictating: the sign, how loud they are, and what the
/// shortcut does next. From `mockups/dictation.html`.
struct DictationPill: View {
    let session: DictationSession

    var body: some View {
        HStack(spacing: 10) {
            Sign(state: sign)
            if case .listening = session.phase {
                LevelBars(levels: session.levels)
            }
            if showsSkill {
                Text(session.skill.name)
                    .font(Tokens.label)
                    .foregroundStyle(Tokens.ink)
            }
            hint
        }
        .padding(EdgeInsets(top: 7, leading: 7, bottom: 7, trailing: 12))
        .background(Tokens.ground, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Tokens.line, lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 10)
        .shadow(color: .black.opacity(0.1), radius: 3, y: 2)
        .fixedSize()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .onChange(of: session.phase) { _, phase in
            guard let spoken = Self.spoken(phase) else { return }
            AccessibilityNotification.Announcement(spoken).post()
        }
    }

    /// Named while it matters: the skill is about to rewrite, or is rewriting, the words.
    private var showsSkill: Bool {
        guard session.skill.rewrites else { return false }
        switch session.phase {
        case .listening, .writing: return true
        default: return false
        }
    }

    private var sign: Sign.State {
        switch session.phase {
        case .idle, .listening: .listening(elapsed: "")
        case .writing: .busy("Writing")
        case .pasted: .done("Pasted")
        case .copied: .done("Copied")
        case .nothingHeard: .quiet("Nothing heard")
        case .stopped: .quiet("Stopped")
        case .cannotListen: .blocked
        }
    }

    @ViewBuilder private var hint: some View {
        HStack(spacing: 5) {
            switch session.phase {
            case .idle, .listening(locked: false):
                Text("Release")
                Kbd(session.keys)
                Text(session.canPaste ? "to paste" : "to copy")
            case .listening(locked: true):
                Text("Press")
                Kbd(session.keys)
                Text(session.canPaste ? "to paste," : "to copy,")
                Kbd("Esc")
                Text("to stop")
            case .writing:
                Text(session.sentTo.map { "Sent to \($0)" } ?? "On this Mac")
            case .pasted:
                if let reason = session.plainBecause {
                    Text("Your exact words. \(reason).")
                } else {
                    Text("Undo with")
                    Kbd("⌘Z")
                }
            case .copied:
                Text("Paste with")
                Kbd("⌘V")
            case .stopped:
                Text("Nothing was pasted")
            case .nothingHeard:
                Text("Hold")
                Kbd(session.keys)
                Text("while you speak")
            case .cannotListen(let reason):
                Text(reason)
            }
        }
        .font(Tokens.small)
        .foregroundStyle(Tokens.ink2)
    }

    private static func spoken(_ phase: DictationSession.Phase) -> String? {
        switch phase {
        case .idle, .writing, .listening(locked: true): nil
        case .listening(locked: false): "Listening"
        case .pasted: "Pasted"
        case .copied: "Copied. Paste with Command V."
        case .nothingHeard: "Nothing heard"
        case .stopped: "Stopped. Nothing was pasted."
        case .cannotListen(let reason): reason
        }
    }
}

/// How loud the last few moments were. It moves with the voice, so it is clear the
/// microphone hears something before any words come back.
private struct LevelBars: View {
    let levels: [Float]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(levels.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(Tokens.ink2)
                    .frame(width: 3, height: 4 + 14 * CGFloat(levels[index]))
            }
        }
        .frame(height: 18)
        .accessibilityHidden(true)
    }
}
