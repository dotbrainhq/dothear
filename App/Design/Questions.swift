import SwiftUI

/// The question a window is asking before dotHear acts: "Remove Parakeet v3?". One at a
/// time, drawn by dotHear in the middle of the window it belongs to.
@Observable
final class Questions {
    struct Question: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        /// The button that does it, named by its verb.
        let action: String
        let cancel: String
        let run: () -> Void
    }

    private(set) var current: Question?

    func ask(
        _ title: String, message: String, action: String, cancel: String = "Cancel",
        run: @escaping () -> Void
    ) {
        current = Question(title: title, message: message, action: action, cancel: cancel, run: run)
    }

    func answer(_ yes: Bool) {
        let asked = current
        current = nil
        if yes { asked?.run() }
    }
}

/// Lets everything inside ask a question, and draws it over the whole window.
struct AsksQuestions: ViewModifier {
    let questions: Questions

    func body(content: Content) -> some View {
        let asked = questions.current
        content
            // What is behind the question cannot be pressed, or reached with Tab.
            .disabled(asked != nil)
            .allowsHitTesting(asked == nil)
            .accessibilityHidden(asked != nil)
            .environment(questions)
            .overlay {
                if let asked {
                    ZStack {
                        Color.black.opacity(0.28).ignoresSafeArea()
                        QuestionSheet(question: asked) { questions.answer($0) }
                            .padding(16)
                    }
                    .id(asked.id)
                }
            }
    }
}

private struct QuestionSheet: View {
    let question: Questions.Question
    let answer: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(question.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Tokens.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(question.message)
                .font(.system(size: 13))
                .foregroundStyle(Tokens.ink2)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button {
                    answer(false)
                } label: {
                    Text(question.cancel).frame(minWidth: 52)
                }
                .buttonStyle(LineButtonStyle())
                .keyboardShortcut(.cancelAction)
                Button {
                    answer(true)
                } label: {
                    Text(question.action).frame(minWidth: 52)
                }
                .buttonStyle(InkButtonStyle(big: false))
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 18)
        }
        .padding(20)
        .frame(width: 380, alignment: .leading)
        .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Tokens.line, lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 16, y: 12)
        .shadow(color: .black.opacity(0.1), radius: 3, y: 2)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}
