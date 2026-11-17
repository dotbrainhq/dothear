import SwiftUI

/// The sign that says whether dotHear is listening. The words change with the state,
/// so the state never rests on color alone.
struct Sign: View {
    enum State: Equatable {
        case notListening
        case listening(elapsed: String)
    }

    let state: State

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(isOn ? Tokens.lamp : .clear)
                .overlay(Circle().strokeBorder(isOn ? Tokens.lamp : Tokens.ink2, lineWidth: 1.5))
                .frame(width: 8, height: 8)
            Text(words)
            if case .listening(let elapsed) = state {
                Text(elapsed).fontWeight(.medium).monospacedDigit()
            }
        }
        .font(Tokens.label)
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(isOn ? Tokens.lampText : Tokens.ink2)
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(isOn ? Tokens.lampSoft : .clear, in: RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(isOn ? .clear : Tokens.line, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    private var isOn: Bool { state != .notListening }
    private var words: String { isOn ? "Listening" : "Not listening" }
}
