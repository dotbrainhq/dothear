import Foundation
import Testing

@testable import DotHearCore

private func line(_ speaker: Speaker, _ text: String, at start: TimeInterval, final: Bool = true)
    -> TranscriptLine
{
    TranscriptLine(speaker: speaker, text: text, start: start, isFinal: final)
}

private let tenOClock = Date(timeIntervalSince1970: 1_794_889_334)

private func sample() -> Meeting {
    var meeting = Meeting(title: "Weekly sync", started: tenOClock, duration: 1864, source: "Zoom")
    meeting.hear(line(.them, "So the order form goes live Thursday.", at: 1442))
    meeting.hear(line(.me, "After the cutoff we offer store credit, not a refund.", at: 1461))
    meeting.hear(line(.them, "Good. Can you send me the draft?", at: 3725))
    return meeting
}

struct MeetingTests {
    @Test func aPartialGrowsInPlaceThenSettles() {
        var meeting = Meeting(title: "Meeting", started: tenOClock)
        var heard = line(.me, "Yes, I'll send", at: 4, final: false)
        meeting.hear(heard)
        heard.text = "Yes, I'll send it tomorrow."
        heard.isFinal = true
        meeting.hear(heard)
        #expect(meeting.lines.map(\.text) == ["Yes, I'll send it tomorrow."])
        #expect(meeting.lines[0].isFinal)
    }

    @Test func markingTakesTheLineSaidLast() {
        var meeting = Meeting(title: "Meeting", started: tenOClock)
        #expect(meeting.markLatest() == nil)
        meeting.hear(line(.them, "Later line", at: 20))
        meeting.hear(line(.me, "Earlier line that arrived late", at: 12))
        #expect(meeting.markLatest()?.text == "Later line")
        #expect(meeting.markedLines.map(\.text) == ["Later line"])
    }

    @Test func aMarkCanBeTakenBack() {
        var meeting = sample()
        let id = meeting.lines[1].id
        meeting.setMarked(true, line: id)
        #expect(meeting.marked == [id])
        meeting.setMarked(false, line: id)
        #expect(meeting.marked.isEmpty)
    }

    @Test func settlingPutsLinesInTheOrderTheyWereSaid() {
        var meeting = Meeting(title: "Meeting", started: tenOClock)
        meeting.hear(line(.them, "second", at: 9))
        meeting.hear(line(.me, "first", at: 3))
        meeting.settle()
        #expect(meeting.lines.map(\.text) == ["first", "second"])
    }

    @Test func searchIgnoresCaseAndAccents() {
        let meeting = sample()
        #expect(meeting.lines(matching: "REFUND").count == 1)
        #expect(meeting.lines(matching: "  ").count == 3)
        var cafe = Meeting(title: "Meeting", started: tenOClock)
        cafe.hear(line(.me, "Meet at the café", at: 1))
        #expect(cafe.lines(matching: "cafe").count == 1)
    }

    @Test func theLastTwoMinutesAreCountedFromNow() {
        let meeting = sample()
        #expect(meeting.lines(inLast: 120, before: 1500).map(\.start) == [1442, 1461])
        #expect(meeting.lines(inLast: 120, before: 3800).map(\.start) == [3725])
    }

    @Test func plainTextCarriesTimeAndSpeaker() {
        let text = Meeting.plainText(sample().lines)
        #expect(text.hasPrefix("[24:02] Them: So the order form goes live Thursday.\n[24:21] Me: "))
        #expect(text.hasSuffix("[1:02:05] Them: Good. Can you send me the draft?"))
    }

    @Test(arguments: [("Zoom", "Zoom call"), (nil, "Meeting")])
    func defaultTitleNamesTheCallApp(source: String?, title: String) {
        #expect(Meeting.defaultTitle(source: source) == title)
    }
}

struct MeetingFileTests {
    @Test func aMeetingComesBackFromItsFile() throws {
        var meeting = sample()
        meeting.setMarked(true, line: meeting.lines[1].id)
        let text = MeetingFile.markdown(for: meeting)
        let read = try #require(MeetingFile.meeting(from: text))

        #expect(read.title == "Weekly sync")
        #expect(read.started == tenOClock)
        #expect(read.duration == 1864)
        #expect(read.source == "Zoom")
        #expect(read.lines.map(\.speaker) == [.them, .me, .them])
        #expect(read.lines.map(\.text) == meeting.lines.map(\.text))
        #expect(read.lines.map(\.start) == [1442, 1461, 3725])
        #expect(read.markedLines.map(\.text) == [meeting.lines[1].text])
    }

    @Test func theFileReadsAsPlainMarkdown() {
        var meeting = sample()
        meeting.setMarked(true, line: meeting.lines[1].id)
        let text = MeetingFile.markdown(for: meeting)
        #expect(text.contains("title: \"Weekly sync\"\n"))
        #expect(text.contains("duration: 31:04\n"))
        #expect(text.contains("\n# Weekly sync\n"))
        #expect(
            text.contains(
                "## Marked moments\n\n- [24:21] **Me:** After the cutoff we offer store credit, not a refund.\n"
            ))
        #expect(text.contains("\n[24:02] **Them:** So the order form goes live Thursday.\n"))
    }

    @Test func aMeetingWithNoMarksHasNoMarkedSection() {
        #expect(!MeetingFile.markdown(for: sample()).contains("Marked moments"))
    }

    @Test func linesAreWrittenInTheOrderTheyWereSaid() throws {
        var meeting = Meeting(title: "Meeting", started: tenOClock)
        meeting.hear(line(.them, "second", at: 9))
        meeting.hear(line(.me, "first", at: 3))
        let read = try #require(MeetingFile.meeting(from: MeetingFile.markdown(for: meeting)))
        #expect(read.lines.map(\.text) == ["first", "second"])
    }

    @Test(arguments: ["Budget: Q4 \"final\"", "Back\\slash", "Plain"])
    func anyTitleSurvives(title: String) throws {
        let meeting = Meeting(title: title, started: tenOClock)
        let read = try #require(MeetingFile.meeting(from: MeetingFile.markdown(for: meeting)))
        #expect(read.title == title)
        #expect(read.source == nil)
    }

    @Test func textThatLooksLikeMarkdownStaysOneLine() throws {
        var meeting = Meeting(title: "Meeting", started: tenOClock)
        meeting.hear(line(.me, "## Not a heading\nstill the same line", at: 2))
        let read = try #require(MeetingFile.meeting(from: MeetingFile.markdown(for: meeting)))
        #expect(read.lines.map(\.text) == ["## Not a heading still the same line"])
    }

    @Test(arguments: ["# Shopping list\n\n- eggs\n", "", "---\ntitle: \"Notes\"\n---\n"])
    func otherMarkdownFilesAreNotMeetings(text: String) {
        #expect(MeetingFile.meeting(from: text) == nil)
    }

    @Test(arguments: [("4:07", 247.0), ("1:02:09", 3729.0), ("0:00", 0.0)])
    func clocksReadBothWays(clock: String, seconds: TimeInterval) {
        #expect(MeetingFile.seconds(clock) == seconds)
        #expect(MeetingFile.clock(seconds) == clock)
    }

    @Test(arguments: ["407", "4:x", "1:2:3:4", ""])
    func aBrokenClockIsRefused(clock: String) {
        #expect(MeetingFile.seconds(clock) == nil)
    }
}

struct MeetingStoreTests {
    private let store = MeetingStore(
        folder: FileManager.default.temporaryDirectory
            .appending(path: "dothear-tests-\(UUID().uuidString)", directoryHint: .isDirectory))

    @Test func aSavedMeetingIsListed() throws {
        let url = try store.save(sample())
        #expect(url.lastPathComponent.hasSuffix(" Weekly sync.md"))
        let all = store.all()
        #expect(all.map(\.url.lastPathComponent) == [url.lastPathComponent])
        #expect(all.first?.meeting.lines.count == 3)
    }

    @Test func twoMeetingsWithOneNameGetTwoFiles() throws {
        let first = try store.save(sample())
        let second = try store.save(sample())
        #expect(first != second)
        #expect(second.lastPathComponent.hasSuffix(" Weekly sync 2.md"))
        #expect(store.all().count == 2)
    }

    @Test func savingAgainUpdatesTheSameFile() throws {
        var meeting = sample()
        let url = try store.save(meeting)
        meeting.hear(line(.me, "One more thing.", at: 3800))
        #expect(try store.save(meeting, replacing: url) == url)
        #expect(store.all().first?.meeting.lines.count == 4)
        #expect(store.all().count == 1)
    }

    @Test func aNewTitleMovesTheFile() throws {
        var meeting = sample()
        let old = try store.save(meeting)
        meeting.title = "Pickup times"
        let new = try store.save(meeting, replacing: old)
        #expect(new.lastPathComponent.hasSuffix(" Pickup times.md"))
        #expect(!FileManager.default.fileExists(atPath: old.path))
        #expect(store.all().map(\.meeting.title) == ["Pickup times"])
    }

    @Test func newestMeetingComesFirstAndOtherFilesAreLeftOut() throws {
        var older = sample()
        older.title = "Older"
        older.started = tenOClock.addingTimeInterval(-86_400)
        try store.save(older)
        try store.save(sample())
        try "# Shopping list".write(
            to: store.folder.appending(path: "list.md"), atomically: true, encoding: .utf8)
        #expect(store.all().map(\.meeting.title) == ["Weekly sync", "Older"])
    }

    @Test func anEmptyFolderHasNoMeetings() {
        #expect(store.all().isEmpty)
    }

    @Test(arguments: [
        ("Budget: Q4/Q5", "Budget- Q4-Q5"), ("  ", "Meeting"), ("...", "Meeting"), ("Sync", "Sync"),
    ])
    func titlesBecomeSafeFileNames(title: String, name: String) {
        #expect(MeetingStore.fileSafe(title) == name)
    }
}

struct MicUsersTests {
    @Test(arguments: [
        (["us.zoom.xos"], "Zoom"),
        (["com.apple.Music", "com.google.Chrome.helper"], "Google Chrome"),
        (["com.tinyspeck.slackmacgap.helper"], "Slack"),
    ])
    func callAppsAreNamed(ids: [String], name: String) {
        #expect(MicUsers.callApp(among: ids) == name)
    }

    @Test(arguments: [["com.apple.Music"], ["us.zoom.xosfake"], []])
    func otherAppsAreNotCallApps(ids: [String]) {
        #expect(MicUsers.callApp(among: ids) == nil)
    }
}
