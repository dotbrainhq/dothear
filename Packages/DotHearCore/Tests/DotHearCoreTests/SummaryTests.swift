import Foundation
import Testing

@testable import DotHearCore

/// Answers each request from a list, and remembers what it was asked.
private final class FakeWriter: Writing, @unchecked Sendable {
    let isSmall: Bool
    let roomForText: Int
    let sendsTo: String?
    private var answers: [String]
    private(set) var asked: [(rules: String, text: String)] = []

    init(_ answers: [String], isSmall: Bool = false, room: Int = 10_000, sendsTo: String? = nil) {
        self.answers = answers
        self.isSmall = isSmall
        roomForText = room
        self.sendsTo = sendsTo
    }

    var name: String { "Test writer" }

    func write(rules: String, text: String) async throws -> String {
        asked.append((rules, text))
        guard !answers.isEmpty else { throw Rewriter.Failed() }
        return answers.removeFirst()
    }
}

struct SummaryTests {
    private let lines = [
        TranscriptLine(speaker: .them, text: "The form goes live Thursday.", start: 2, isFinal: true),
        TranscriptLine(
            speaker: .me, text: "I can finish the pickup slots by Wednesday noon.", start: 9, isFinal: true),
        TranscriptLine(
            speaker: .them, text: "I'll get those hours from Dana today and send them over.", start: 15,
            isFinal: true),
        TranscriptLine(
            speaker: .them, text: "Then do the import after the order form ships.", start: 21, isFinal: true),
    ]

    private var meeting: Meeting {
        Meeting(title: "Sync", started: .now, duration: 30, lines: lines, marked: [lines[1].id])
    }

    @Test func oneRequestGivesSummaryAndActions() async throws {
        let writer = FakeWriter(
            ["## Summary\nThe form goes live Thursday.\nSlots are next.\n\n**ACTIONS**\n- Me: finish the pickup slots by Wednesday noon\n- none"],
            sendsTo: "Anthropic")
        let summary = try await Summarizer(writer: writer).summarize(meeting)
        #expect(summary.text == "The form goes live Thursday. Slots are next.")
        #expect(summary.actions == [ActionItem(text: "Finish the pickup slots by Wednesday noon", owner: .me)])
        #expect(summary.writer == "Test writer")
        #expect(summary.sentTo == "Anthropic")
        #expect(writer.asked.count == 1)
        #expect(writer.asked[0].text.hasPrefix("Marked as important:\n[0:09] Me: I can finish"))
        #expect(writer.asked[0].text.contains("Transcript:\n[0:02] Them: The form goes live Thursday."))
    }

    @Test func aSmallModelIsAskedForOneThingAtATime() async throws {
        let writer = FakeWriter(["The form goes live Thursday.", "- Me: finish the pickup slots"], isSmall: true)
        let summary = try await Summarizer(writer: writer).summarize(meeting)
        #expect(writer.asked.count == 2)
        #expect(summary.text == "The form goes live Thursday.")
        #expect(summary.actions.map(\.text) == ["Finish the pickup slots"])
        #expect(summary.sentTo == nil)
    }

    @Test func aLongMeetingIsReadInPartsThenJoined() async throws {
        let writer = FakeWriter(
            ["SUMMARY\nPart one.\nACTIONS\n- none", "SUMMARY\nPart two.\nACTIONS\n- none", "Whole meeting."],
            room: 140)
        let summary = try await Summarizer(writer: writer).summarize(meeting)
        #expect(writer.asked.count == 3)
        #expect(writer.asked[2].text == "Part one.\n\nPart two.")
        #expect(summary.text == "Whole meeting.")
    }

    @Test func anAnswerWithoutTheFormIsKeptAsTheSummary() {
        let notes = Summarizer.notes(in: "They agreed on Thursday.\n\nNothing else.")
        #expect(notes.text == "They agreed on Thursday. Nothing else.")
        #expect(notes.actions.isEmpty)
    }

    @Test func theOwnerComesFromTheLineThatMadeThePromise() {
        let items = [
            ActionItem(text: "Get the hours from Dana and send them over", owner: .me),
            ActionItem(text: "Get those from Dana today and send them over", owner: .them),
            ActionItem(text: "Do the import after the order form ships", owner: .me),
            ActionItem(text: "Do the import after the order form ships", owner: .me),
        ]
        let kept = Summarizer.grounded(items, in: lines)
        // The first two came from one promise by Them; the third matched a line that
        // promised nothing, so the writer's owner stands; the fourth was a repeat.
        #expect(kept.map(\.owner) == [.them, .me])
        #expect(kept[0].text == "Get the hours from Dana and send them over")
    }

    @Test func aFailedWriterThrows() async {
        await #expect(throws: Rewriter.Failed.self) {
            try await Summarizer(writer: FakeWriter([])).summarize(meeting)
        }
    }

    @Test func theSummaryIsSavedInTheFileAndReadBack() throws {
        var meeting = meeting
        meeting.summary = MeetingSummary(
            text: "The form goes live Thursday.",
            actions: [
                ActionItem(text: "Finish the pickup slots", owner: .me, isDone: true),
                ActionItem(text: "Check the footer"),
            ], writer: "Claude Code", sentTo: "Anthropic")
        let text = MeetingFile.markdown(for: meeting)
        #expect(text.contains("summary_by: \"Claude Code\"\nsummary_sent_to: \"Anthropic\"\n"))
        #expect(text.contains("## Summary\n\nThe form goes live Thursday.\n"))
        #expect(text.contains("- [x] **Me:** Finish the pickup slots\n- [ ] Check the footer\n"))
        let back = try #require(MeetingFile.meeting(from: text))
        #expect(back.summary == meeting.summary)
        #expect(back.lines.count == 4)
        #expect(back.markedLines.count == 1)
    }

    @Test func connectionsAreCountedPerAgent() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let log = ConnectionLog(file: file)
        #expect(log.entries().isEmpty)
        log.note(through: "Claude Code", to: "Anthropic", at: Date(timeIntervalSince1970: 10))
        log.note(through: "Claude Code", to: "Anthropic", at: Date(timeIntervalSince1970: 20))
        log.note(through: "Codex", to: "OpenAI", at: Date(timeIntervalSince1970: 15))
        let entries = log.entries()
        #expect(entries.map(\.through) == ["Claude Code", "Codex"])
        #expect(entries[0].times == 2)
    }

    @Test func anActionItemLosesTheWordsASmallModelAdds() {
        #expect(
            Summarizer.tidied("I will send the hours, with the deadline being Friday.")
                == "send the hours by Friday")
        #expect(
            Summarizer.tidied("I will fix the footer, with the deadline being now.")
                == "fix the footer")
        #expect(
            Summarizer.tidied("I'll finish the slots by Wednesday noon, with the deadline being Wednesday noon")
                == "finish the slots by Wednesday noon")
        #expect(Summarizer.tidied("Send the contract.") == "Send the contract")
    }

    @Test func aPromiseToldTwiceIsKeptOnceWithItsRealSpeaker() {
        let lines = [
            TranscriptLine(speaker: .me, text: "The holiday opening hours are still open.", start: 1, isFinal: true),
            TranscriptLine(
                speaker: .them, text: "I'll get those from Dana today and send them over.", start: 9, isFinal: true),
        ]
        let items = [
            ActionItem(text: "Get the holiday opening hours from Dana and send them over", owner: .me),
            ActionItem(text: "Get those from Dana today and send them over", owner: .me),
        ]
        let kept = Summarizer.grounded(items, in: lines)
        #expect(kept.map(\.text) == ["Get those from Dana today and send them over"])
        #expect(kept.first?.owner == .them)
    }
}
