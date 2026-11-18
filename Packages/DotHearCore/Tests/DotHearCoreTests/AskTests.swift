import Foundation
import Testing

@testable import DotHearCore

private final class AskWriter: Writing, @unchecked Sendable {
    let roomForText: Int
    let sendsTo: String?
    let isSmall = true
    private var answers: [String]
    private(set) var asked: [(rules: String, text: String)] = []

    init(_ answers: [String], room: Int = 16_000, sendsTo: String? = nil) {
        self.answers = answers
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

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    calendar.firstWeekday = 2
    return calendar
}

/// Wednesday 18 November 2026, 15:00 UTC.
private let now = Date(timeIntervalSince1970: 1_795_014_000)

private func saved(
    _ title: String, daysAgo: Int, lines: [(Speaker, String)], summary: String? = nil,
    actions: [ActionItem] = []
) -> MeetingStore.Saved {
    let started = now.addingTimeInterval(-Double(daysAgo) * 86_400 - 3_600)
    var meeting = Meeting(
        title: title, started: started, duration: 1_800,
        lines: lines.enumerated().map { index, line in
            TranscriptLine(speaker: line.0, text: line.1, start: Double(index) * 30, isFinal: true)
        })
    if let summary {
        meeting.summary = MeetingSummary(text: summary, actions: actions, writer: "The local model")
    }
    return MeetingStore.Saved(url: URL(fileURLWithPath: "/meetings/\(title).md"), meeting: meeting)
}

private let supplier = saved(
    "Flour supplier call", daysAgo: 0,
    lines: [
        (.me, "Thanks for making time today."),
        (.them, "We can hold the price until March, then it goes up four percent."),
        (.me, "Then let's move deliveries to Monday mornings from December."),
        (.them, "I'll send the December dates this week."),
    ],
    summary: "The price holds until March, then goes up by four percent. Deliveries move to Monday mornings.",
    actions: [
        ActionItem(text: "Send the December delivery dates", owner: .them),
        ActionItem(text: "Tell the kitchen about the Monday change", owner: .me, isDone: true),
    ])

private let sync = saved(
    "Weekly sync", daysAgo: 1,
    lines: [
        (.them, "So the order form goes live Thursday."),
        (.me, "Only if the payment test passes on Wednesday."),
        (.them, "Priya owns the payment test."),
    ])

private let hiring = saved(
    "Hiring chat", daysAgo: 6,
    lines: [
        (.them, "We have two people for the counter job."),
        (.me, "I'd like to meet both next week."),
    ],
    summary: "Two people are in the running for the counter job.")

private let all = [supplier, sync, hiring]

struct AskPickerTests {
    private let picker = AskPicker(calendar: utc)

    @Test func theMeetingThatHoldsTheWordsComesFirst() {
        let picked = picker.pick("What did the supplier say about prices?", from: all, room: 12_000, now: now)
        #expect(picked.first?.saved.url == supplier.url)
        #expect(!picked.contains { $0.saved.url == hiring.url })
    }

    @Test func aWordFindsItsOtherEndings() {
        #expect(AskWords.stem("prices") == AskWords.stem("price"))
        #expect(AskWords.stem("pricing") == AskWords.stem("price"))
        #expect(AskWords.stem("moved") == AskWords.stem("moves"))
        #expect(AskWords.stem("passes") == "pass")
        #expect(AskWords.stems(in: "Deliveries and the payment tests") == ["delivery", "payment", "test"])
        #expect(AskWords.stems(in: "What did we say about it?").isEmpty)
    }

    @Test func aShortMeetingIsHandedOverWhole() {
        let picked = picker.pick("order form", from: all, room: 12_000, now: now)
        #expect(picked.first?.saved.url == sync.url)
        #expect(picked.first?.isWhole == true)
        #expect(picked.first?.lines.count == 3)
    }

    @Test func aLongMeetingGivesTheLinesThatFitAndTheirNeighbours() {
        var lines: [(Speaker, String)] = (0..<400).map { (.them, "We went over the rota for week \($0), nothing changed.") }
        lines[200] = (.them, "The oven repair is booked for the ninth.")
        let long = saved("Operations review", daysAgo: 2, lines: lines, summary: "Rota and repairs.")
        let picked = picker.pick("When is the oven repair?", from: [long], room: 3_000, now: now)
        let texts = picked[0].lines.map(\.text)
        #expect(picked[0].isWhole == false)
        #expect(texts.contains("The oven repair is booked for the ninth."))
        #expect(texts.contains("We went over the rota for week 199, nothing changed."))
        #expect(texts.contains("We went over the rota for week 201, nothing changed."))
        #expect(picked[0].notes(numbered: 1, calendar: utc).count <= 3_000)
    }

    @Test func yesterdayPicksYesterdaysMeeting() {
        let picked = picker.pick("What did we decide yesterday?", from: all, room: 12_000, now: now)
        #expect(picked.map(\.saved.url) == [sync.url])
    }

    @Test func aWeekdayPicksTheNewestSuchDay() {
        // Today is a Wednesday, so Tuesday is yesterday.
        let picked = picker.pick("What happened on Tuesday?", from: all, room: 12_000, now: now)
        #expect(picked.map(\.saved.url) == [sync.url])
    }

    @Test func theLastMeetingsAreCounted() {
        #expect(AskDates.lastCount(in: ["my", "last", "meeting"]) == 1)
        #expect(AskDates.lastCount(in: ["the", "last", "three", "meetings"]) == 3)
        #expect(AskDates.lastCount(in: ["what", "lasted"]) == nil)
        let picked = picker.pick("What is open from my last two meetings?", from: all, room: 12_000, now: now)
        #expect(Set(picked.map(\.saved.url)) == [supplier.url, sync.url])
    }

    @Test func withNothingToGoByTheNewestMeetingsAreRead() {
        let picked = picker.pick("What is still open?", from: all, room: 12_000, now: now)
        #expect(picked.map(\.saved.url) == [supplier.url, sync.url, hiring.url])
    }

    @Test func aFollowUpStaysWithTheMeetingBefore() {
        let earlier = [
            Asker.Turn(
                question: "What did the supplier say about prices?", answer: "It holds until March.",
                meetings: [supplier.url])
        ]
        let picked = picker.pick("And who owns that?", after: earlier, from: all, room: 12_000, now: now)
        #expect(picked.first?.saved.url == supplier.url)
    }

    @Test func noMeetingsMeansNothingToRead() {
        #expect(picker.pick("Anything?", from: [], room: 12_000, now: now).isEmpty)
    }
}

struct AskerTests {
    @Test func theAnswerNamesItsMeetings() async throws {
        let writer = AskWriter(["The price holds until March, then goes up four percent [1]."])
        let answer = try await Asker(writer: writer).answer(
            "What did the supplier say about prices?", in: all, now: now, calendar: utc)
        #expect(answer.found)
        #expect(answer.pieces == [
            .words("The price holds until March, then goes up four percent."), .number(1),
        ])
        #expect(answer.sources.map(\.title) == ["Flour supplier call"])
        #expect(answer.sources[0].number == 1)
        guard case .line(let line) = answer.sources[0].basis else {
            Issue.record("The answer should rest on a line")
            return
        }
        #expect(line.text == "We can hold the price until March, then it goes up four percent.")
        #expect(answer.searched == 3)
        #expect(answer.sentTo == nil)
    }

    @Test func theRequestHoldsTheDayTheNotesAndTheQuestion() async throws {
        let writer = AskWriter(["Thursday [1]."])
        _ = try await Asker(writer: writer).answer(
            "When does the order form go live?", in: all, now: now, calendar: utc)
        let text = writer.asked[0].text
        #expect(text.hasPrefix("Today is Wednesday 18 November 2026."))
        #expect(text.contains("[1] Weekly sync, Tuesday 17 November 2026, 14:00"))
        #expect(text.contains("[0:00] Them: So the order form goes live Thursday."))
        #expect(text.hasSuffix("Question: When does the order form go live?"))
        #expect(writer.asked[0].rules.contains(Asker.notFound))
    }

    @Test func numbersAreCountedAgainInTheOrderUsed() {
        let picked = AskPicker(calendar: utc).pick("price order form counter", from: all, room: 12_000, now: now)
        let third = picked.count
        let answer = Asker.read(
            "The last one first [\(third)]. Then the first [1], and both [1, \(third)].", about: picked,
            writer: "Test writer", sentTo: "Anthropic", searched: 3)
        #expect(answer.sources.map(\.number) == [1, 2])
        #expect(answer.sources.first?.url == picked[third - 1].saved.url)
        #expect(answer.text == "The last one first. [1] Then the first, [2] and both. [2] [1]")
        #expect(answer.sentTo == "Anthropic")
    }

    @Test func aNumberForNoMeetingIsDropped() {
        let picked = AskPicker(calendar: utc).pick("order form", from: [sync], room: 12_000, now: now)
        let answer = Asker.read(
            "Thursday [7]. See [the form].", about: picked, writer: "Test writer", sentTo: nil, searched: 1)
        #expect(answer.text == "Thursday. See [the form].")
        // No number was usable, so the one meeting read is named without one.
        #expect(answer.sources.map(\.number) == [nil])
    }

    @Test func notFoundHasNoMeetings() async throws {
        let writer = AskWriter(["I could not find that in your meetings."])
        let answer = try await Asker(writer: writer).answer(
            "What did we decide about the office lease?", in: all, now: now, calendar: utc)
        #expect(!answer.found)
        #expect(answer.sources.isEmpty)
        #expect(answer.text == Asker.notFound)
        #expect(answer.read == 3)
    }

    @Test func anActionItemCanBeWhatTheAnswerRestsOn() async throws {
        let writer = AskWriter(["You still have to tell the kitchen about the Monday change [1]."])
        let answer = try await Asker(writer: writer).answer(
            "What do I owe the flour supplier?", in: [supplier], now: now, calendar: utc)
        #expect(answer.sources[0].basis == .action(supplier.meeting.summary!.actions[1]))
    }

    @Test func earlierTurnsGoWithAFollowUp() async throws {
        let writer = AskWriter(["Priya [1]."])
        let earlier = [Asker.Turn(question: "When does the order form go live?", answer: "Thursday [1].", meetings: [sync.url])]
        _ = try await Asker(writer: writer).answer(
            "And who owns the test?", after: earlier, in: all, now: now, calendar: utc)
        #expect(writer.asked[0].text.contains("Earlier in this chat:\nQuestion: When does the order form go live?\nAnswer: Thursday [1]."))
    }

    @Test func withNoMeetingsTheWriterIsNotAsked() async throws {
        let writer = AskWriter([])
        let answer = try await Asker(writer: writer).answer("Anything?", in: [], now: now, calendar: utc)
        #expect(!answer.found)
        #expect(writer.asked.isEmpty)
    }

    @Test func theRequestStaysInsideASmallWritersRoom() async throws {
        let lines: [(Speaker, String)] = (0..<900).map { (.them, "We talked about the price of flour in week \($0).") }
        let long = saved("Long call", daysAgo: 3, lines: lines)
        let writer = AskWriter(["It changed weekly [1]."], room: 16_000)
        _ = try await Asker(writer: writer).answer("What about the flour price?", in: [long, supplier], now: now, calendar: utc)
        #expect(writer.asked[0].text.count + writer.asked[0].rules.count < 16_000)
    }

    @Test func aWriterThatFailsThrows() async {
        await #expect(throws: Rewriter.Failed.self) {
            _ = try await Asker(writer: AskWriter([])).answer("order form", in: all, now: now, calendar: utc)
        }
    }
}
