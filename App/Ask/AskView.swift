import DotHearCore
import SwiftUI

/// The Ask page: the questions and their answers, and the box to ask in, which stays at
/// the bottom. From `mockups/ask.html`.
struct AskView: View {
    @Environment(Ask.self) private var ask
    @Environment(Library.self) private var library
    @Environment(Skills.self) private var skills
    @Environment(\.openWindow) private var openWindow
    @AppStorage(SettingsPane.key) private var settingsPane = SettingsPane.general.rawValue
    @FocusState private var isAsking: Bool

    private static let textWidth: CGFloat = 600
    private static let boxWidth: CGFloat = 760

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                PageHead(
                    title: "Ask",
                    about: "Ask about anything said in your meetings. Every answer names the meeting it came from."
                ) {
                    Button("New chat") {
                        ask.newChat()
                        isAsking = true
                    }
                    .buttonStyle(LineButtonStyle())
                    .disabled(ask.turns.isEmpty)
                }
                PageRule()
            }
            .padding(.horizontal, Tokens.pageSide)
            talk
            PageRule()
            compose
        }
        .onAppear { isAsking = true }
        .background {
            // Esc stops the answer wherever the keyboard is.
            if ask.isWorking {
                Button("Stop answering") { ask.stop() }
                    .keyboardShortcut(.cancelAction)
                    .opacity(0)
                    .accessibilityHidden(true)
            }
        }
    }

    private var scoped: MeetingStore.Saved? {
        ask.scope.flatMap { url in library.meetings.first { $0.url == url } }
    }

    private func send(_ words: String? = nil, byLocalModel: Bool = false) {
        ask.ask(words, in: library, with: skills, byLocalModel: byLocalModel)
    }

    // MARK: The questions and answers

    private var talk: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    if ask.turns.isEmpty {
                        start
                    }
                    ForEach(ask.turns) { turn in
                        AskTurn(
                            turn: turn, open: { library.open($0) }, again: { send(turn.question) },
                            byLocalModel: { send(turn.question, byLocalModel: true) },
                            settings: {
                                settingsPane = SettingsPane.summaries.rawValue
                                openWindow(id: SettingsPane.window)
                            }
                        )
                        .id(turn.id)
                    }
                }
                .frame(maxWidth: Self.textWidth, alignment: .leading)
                .padding(EdgeInsets(top: 22, leading: Tokens.pageSide, bottom: 28, trailing: Tokens.pageSide))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: ask.changes) {
                guard let last = ask.turns.last else { return }
                // A new question sits at the bottom; its answer is read from its top.
                reader.scrollTo(last.id, anchor: ask.isWorking ? .bottom : .top)
            }
        }
    }

    private var start: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(scoped.map { "What do you want to know about \($0.meeting.title)?" } ?? "What do you want to know?")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Tokens.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(
                    (scoped == nil
                        ? "dotHear reads your transcripts and summaries to answer."
                        : "dotHear reads this meeting's transcript and summary to answer.")
                        + " A chat is not saved: it is gone when you start a new one or quit dotHear."
                )
                .font(.system(size: 13))
                .lineSpacing(3)
                .foregroundStyle(Tokens.ink2)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 520, alignment: .leading)
            if !library.meetings.isEmpty {
                VStack(spacing: 1) {
                    ForEach(starters, id: \.self) { question in
                        Button {
                            send(question)
                        } label: {
                            Text(question).font(.system(size: 14)).foregroundStyle(Tokens.ink)
                        }
                        .buttonStyle(RowButtonStyle(roomy: true))
                    }
                }
                .padding(.horizontal, -8)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Questions to start from")
            }
        }
    }

    private var starters: [String] {
        if scoped != nil {
            return ["What was decided?", "What did I say I would do?", "What is still open?"]
        }
        let newest = library.meetings.max { $0.meeting.started < $1.meeting.started }
        return [
            "What did I say I would do this week?",
            newest.map { "What was decided in \($0.meeting.title)?" },
            "What is still open from my last three meetings?",
        ]
        .compactMap { $0 }
    }

    // MARK: The box to ask in

    private var compose: some View {
        @Bindable var ask = ask
        let prompt =
            scoped != nil
            ? "Ask about this meeting" : ask.turns.isEmpty ? "Ask about your meetings" : "Ask a follow-up"
        let canSend = !ask.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !ask.isWorking
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom, spacing: 8) {
                TextField(prompt, text: $ask.draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...6)
                    .font(.system(size: 14))
                    .foregroundStyle(Tokens.ink)
                    .focused($isAsking)
                    .onSubmit { send() }
                    .padding(.vertical, 6)
                    .accessibilityLabel(prompt)
                Button {
                    send()
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(canSend ? Tokens.ground : Tokens.ink3)
                        .frame(width: 30, height: 30)
                        .background(canSend ? Tokens.ink : Tokens.line, in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .modifier(KeyboardRing(radius: 8))
                .disabled(!canSend)
                .help("Ask (Return)")
                .accessibilityLabel("Ask")
            }
            .padding(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 6))
            .frame(minHeight: 44)
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(isAsking ? Tokens.ink : Tokens.line, lineWidth: isAsking ? 1.5 : 1)
            )
            // A click anywhere in the box puts the caret in it.
            .onTapGesture { isAsking = true }
            foot
        }
        .frame(maxWidth: Self.boxWidth, alignment: .leading)
        .padding(EdgeInsets(top: 12, leading: Tokens.pageSide, bottom: 14, trailing: Tokens.pageSide))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var foot: some View {
        HStack(spacing: 14) {
            if let scoped {
                HStack(spacing: 4) {
                    Text("Only \(scoped.meeting.title)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Tokens.ink)
                        .lineLimit(1)
                    Button {
                        ask.scope = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(Tokens.ink2)
                            .frame(width: 18, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .modifier(KeyboardRing(radius: 4))
                    .help("Look in all meetings")
                    .accessibilityLabel("Look in all meetings")
                }
                .padding(.leading, 9)
                .padding(.trailing, 3)
                .frame(height: 24)
                .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Tokens.line, lineWidth: 1))
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let writer = skills.rewriter, writer.sendsTo == nil {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Tokens.ok)
                        .accessibilityHidden(true)
                }
                Text(whereItLooks)
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                Kbd(ask.isWorking ? "Esc" : "Return")
                Text(ask.isWorking ? "to stop" : "to ask")
            }
            .font(Tokens.small)
            .foregroundStyle(Tokens.ink2)
            .fixedSize()
            .accessibilityElement(children: .combine)
        }
    }

    /// Said before anything is asked: where a question looks, and where it goes.
    private var whereItLooks: String {
        let count = library.meetings.count
        var parts: [String] = []
        if scoped == nil {
            parts.append(
                count == 0
                    ? "No meetings to look in yet."
                    : count == 1 ? "Looks in your one meeting." : "Looks in all \(count) meetings.")
        }
        if let writer = skills.rewriter {
            parts.append(
                writer.sendsTo.map { "Your question and the parts that fit it go to \($0) through \(writer.name)." }
                    ?? "Nothing leaves this Mac.")
        }
        return parts.joined(separator: " ")
    }
}

// MARK: One question and its answer

private struct AskTurn: View {
    let turn: Ask.Turn
    let open: (URL) -> Void
    let again: () -> Void
    let byLocalModel: () -> Void
    let settings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(turn.question)
                .font(.system(size: 15, weight: .semibold))
                .lineSpacing(3)
                .foregroundStyle(Tokens.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            switch turn.state {
            case .reading(let count):
                Sign(state: .busy(count.map { "Reading \($0) \($0 == 1 ? "meeting" : "meetings")" } ?? "Reading"))
            case .answered(let answer):
                AskAnswer(answer: answer, open: open)
            case .failed(let trouble):
                AlertBlock(icon: trouble.icon, title: trouble.title, text: trouble.text, roomy: true) {
                    ForEach(trouble.ways, id: \.self) { way in
                        switch way {
                        case .settings: Button("Open Settings", action: settings).buttonStyle(LineButtonStyle())
                        case .again: Button("Try again", action: again).buttonStyle(LineButtonStyle())
                        case .local:
                            Button("Answer with the local model", action: byLocalModel)
                                .buttonStyle(LineButtonStyle())
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
