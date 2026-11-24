import Foundation
import Testing

@testable import DotHearCore

@Suite struct LaughterTests {
    @Test(arguments: ["Hehehe", "Hehehe.", "Ha ha ha!", "haha", "Heh heh.", "Ahaha", "Haaa haaa", "Hahhah"])
    func aLineThatIsOnlyALaughIsOne(_ text: String) {
        #expect(Laughter.isAll(text))
    }

    @Test(arguments: ["Aha.", "He", "Ha!", "Ah.", "Haha, that is true.", "He has it.", "Okay.", "", "Hehe 5"])
    func wordsAreNotALaugh(_ text: String) {
        #expect(!Laughter.isAll(text))
    }

    /// From a real call (2026-11-23): a cough while someone else was talking came out of
    /// the speech model as "Hehehe" on its own line.
    @Test func aCoughHeardAsALaughIsNotKept() {
        var meeting = Meeting(title: "Call", started: .now)
        meeting.hear(TranscriptLine(speaker: .them, text: "So that is part of it.", start: 66, isFinal: true))
        meeting.hear(TranscriptLine(speaker: .me, text: "Hehehe", start: 76, isFinal: true))
        #expect(meeting.lines.map(\.text) == ["So that is part of it."])
    }

    @Test func aLaughThatGrowsIntoWordsIsKept() {
        var meeting = Meeting(title: "Call", started: .now)
        let partial = TranscriptLine(speaker: .me, text: "Haha", start: 4, isFinal: false)
        meeting.hear(partial)
        #expect(meeting.lines.isEmpty)
        meeting.hear(TranscriptLine(id: partial.id, speaker: .me, text: "Haha, that is true.", start: 4, isFinal: true))
        #expect(meeting.lines.map(\.text) == ["Haha, that is true."])
    }
}
