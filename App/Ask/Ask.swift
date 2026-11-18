import DotHearCore
import SwiftUI

/// The chat on the Ask page. It lives in memory only: a new chat or quitting ends it.
@Observable
final class Ask {
    /// Why a question got no answer, and what can be done about it.
    struct Trouble: Equatable {
        enum Way: Equatable { case settings, again, local }

        let icon: String
        let title: String
        let text: String
        let ways: [Way]
    }

    struct Turn: Identifiable {
        enum State {
            /// The writer is reading this many meetings. Nil until they are picked.
            case reading(Int?)
            case answered(Asker.Answer)
            case failed(Trouble)
        }

        let id = UUID()
        let question: String
        var state: State
    }

    /// True while the main window shows this page, and while a meeting opened from an
    /// answer is being read: its way back says Ask.
    var isShown = false
    /// The one meeting being asked about. Nil for all of them.
    var scope: URL?
    var draft = ""
    private(set) var turns: [Turn] = []
    /// Goes up whenever a turn changes, so the page can keep the newest one in view.
    private(set) var changes = 0
    private var work: Task<Void, Never>?

    var isWorking: Bool {
        if case .reading = turns.last?.state { true } else { false }
    }

    /// Where a question looks: the one meeting, or all of them.
    func meetings(in library: Library) -> [MeetingStore.Saved] {
        guard let scope else { return library.meetings }
        let one = library.meetings.filter { $0.url == scope }
        return one.isEmpty ? library.meetings : one
    }

    func ask(_ words: String? = nil, in library: Library, with skills: Skills, byLocalModel: Bool = false) {
        let question = (words ?? draft).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !isWorking else { return }
        // A question that failed is asked again in its place, not a second time under it.
        if case .failed = turns.last?.state { turns.removeLast() }
        let writer: (any Writing)? =
            byLocalModel ? (skills.localModel == .ready ? LocalWriter() : nil) : skills.rewriter
        guard let writer else {
            draft = question
            add(Turn(question: question, state: .failed(Self.trouble(for: skills))))
            return
        }
        let earlier = turns.compactMap { turn -> Asker.Turn? in
            guard case .answered(let answer) = turn.state else { return nil }
            return Asker.Turn(
                question: turn.question, answer: answer.text, meetings: answer.sources.map(\.url))
        }
        let meetings = meetings(in: library)
        let turn = Turn(question: question, state: .reading(nil))
        draft = ""
        add(turn)
        let id = turn.id
        work = Task {
            do {
                let answer = try await Asker(writer: writer).answer(question, after: earlier, in: meetings) {
                    count in await self.set(.reading(count), for: id)
                }
                set(.answered(answer), for: id)
            } catch {
                // Stopped by the person: the turn is already gone.
                guard turns.contains(where: { $0.id == id }) else { return }
                if draft.isEmpty { draft = question }
                set(
                    .failed(
                        Self.trouble(
                            with: writer.name, byAgent: writer.sendsTo != nil,
                            reason: (error as? Rewriter.Failed)?.reason ?? .noAnswer,
                            localIsReady: skills.localModel == .ready)),
                    for: id)
            }
        }
    }

    /// Ends the answer being written and puts the question back in the box.
    func stop() {
        guard isWorking, let turn = turns.last else { return }
        work?.cancel()
        turns.removeLast()
        if draft.isEmpty { draft = turn.question }
        changes += 1
    }

    func newChat() {
        work?.cancel()
        turns = []
        draft = ""
        changes += 1
    }

    private func add(_ turn: Turn) {
        turns.append(turn)
        changes += 1
    }

    private func set(_ state: Turn.State, for id: Turn.ID) {
        guard let index = turns.firstIndex(where: { $0.id == id }) else { return }
        turns[index].state = state
        changes += 1
    }

    // MARK: When there is no answer

    private static let whoAnswers =
        "Ask uses the same writer as your summaries: the model on this Mac, or your own Claude Code or Codex."

    /// Nobody can be asked right now.
    static func trouble(for skills: Skills) -> Trouble {
        guard let reason = skills.writerTrouble else {
            return Trouble(
                icon: "bubble.left", title: "Choose who answers first", text: whoAnswers, ways: [.settings])
        }
        if case .agent = skills.writer, skills.keepsOnThisMac, skills.localModel == .ready {
            return Trouble(
                icon: "lock", title: reason,
                text: "The local model can answer instead. Nothing leaves this Mac.", ways: [.local])
        }
        return Trouble(icon: "bubble.left", title: reason, text: whoAnswers, ways: [.settings])
    }

    /// The writer was asked and gave nothing back.
    static func trouble(
        with name: String, byAgent: Bool, reason: Rewriter.Failed.Reason, localIsReady: Bool
    ) -> Trouble {
        let kept = " Your question is still in the box."
        guard byAgent else {
            return Trouble(
                icon: "bubble.left", title: "The local model could not answer",
                text: "Try again." + kept, ways: [.again])
        }
        let (title, advice) =
            switch reason {
            case .notSignedIn:
                ("\(name) is not signed in", "Sign in to \(name) in Terminal, then try again.")
            case .limitReached: ("\(name) has reached its usage limit", "Try again later.")
            case .tookTooLong:
                ("\(name) took too long", "Check that this Mac is online, then try again.")
            case .tooLong, .noAnswer:
                ("\(name) did not answer", "Check that \(name) is signed in and online.")
            }
        return Trouble(
            icon: "bubble.left", title: title, text: advice + kept,
            ways: localIsReady ? [.again, .local] : [.again])
    }

    #if DEBUG
        /// `-askTrouble agent|notSignedIn|limit|slow|local` draws the block without asking
        /// any writer.
        func rehearse(_ question: String, trouble kind: String) {
            let reasons: [String: Rewriter.Failed.Reason] = [
                "notSignedIn": .notSignedIn, "limit": .limitReached, "slow": .tookTooLong,
            ]
            draft = question
            add(
                Turn(
                    question: question,
                    state: .failed(
                        Self.trouble(
                            with: "Claude Code", byAgent: kind != "local",
                            reason: reasons[kind] ?? .noAnswer, localIsReady: true))))
        }
    #endif
}
