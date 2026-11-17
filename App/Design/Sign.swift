import SwiftUI

/// The sign that says whether dotHear is listening. The words change with the state,
/// so the state never rests on color alone.
struct Sign: View {
    enum State: Equatable {
        case notListening
        case listening(elapsed: String)
        /// Working on something that is not listening yet, or no longer: "Getting ready", "Saving".
        case busy(String)
        /// macOS is blocking the microphone.
        case blocked
        /// Dictation ended well: "Pasted", "Copied".
        case done(String)
        /// Dictation ended with nothing to show for it: "Nothing heard".
        case quiet(String)
    }

    let state: State
    /// Fills its row, with the clock at the far end: the sidebar's sign.
    var wide = false

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(isOn ? Tokens.lamp : .clear)
                .overlay(
                    Circle().strokeBorder(
                        isOn ? Tokens.lamp : isDone ? Tokens.ok : isBusy ? Tokens.ink : Tokens.ink2,
                        style: StrokeStyle(lineWidth: 1.5, dash: isBusy ? [1.5, 1.5] : []))
                )
                .frame(width: 8, height: 8)
            Text(words)
            if wide { Spacer(minLength: 4) }
            if case .listening(let elapsed) = state, !elapsed.isEmpty {
                Text(elapsed).fontWeight(.medium).monospacedDigit()
            }
        }
        .font(Tokens.label)
        .lineLimit(1)
        .fixedSize(horizontal: !wide, vertical: true)
        .foregroundStyle(
            isOn ? Tokens.lampText : isDone ? Tokens.ok : isBusy ? Tokens.ink : Tokens.ink2)
        .padding(.horizontal, 10)
        .frame(height: wide ? 30 : 26)
        .background(
            isOn ? Tokens.lampSoft : isDone ? Tokens.okSoft : isBusy ? Tokens.accentSoft : wide ? Tokens.ground : .clear,
            in: RoundedRectangle(cornerRadius: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(isOn || isBusy || isDone ? .clear : Tokens.line, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    private var isOn: Bool {
        if case .listening = state { true } else { false }
    }

    private var isBusy: Bool {
        if case .busy = state { true } else { false }
    }

    private var isDone: Bool {
        if case .done = state { true } else { false }
    }

    private var words: String {
        switch state {
        case .notListening: "Not listening"
        case .listening: "Listening"
        case .busy(let words), .done(let words), .quiet(let words): words
        case .blocked: "Can't listen"
        }
    }
}
