import Foundation
import Testing

@testable import DotHearCore

@Suite struct LastDictationTests {
    private let said = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func caption(after seconds: TimeInterval, skill: String? = nil) -> String {
        LastDictation(text: "Sounds good.", skill: skill, at: said)
            .caption(now: said.addingTimeInterval(seconds))
    }

    @Test func theCaptionSaysHowLongAgo() {
        #expect(caption(after: 0) == "Last dictation, just now")
        #expect(caption(after: 59) == "Last dictation, just now")
        #expect(caption(after: 60) == "Last dictation, 1 min ago")
        #expect(caption(after: 125) == "Last dictation, 2 min ago")
        #expect(caption(after: 3_599) == "Last dictation, 59 min ago")
        #expect(caption(after: 3_600) == "Last dictation, 1 hr ago")
        #expect(caption(after: 3 * 3_600 + 40 * 60) == "Last dictation, 3 hr ago")
    }

    @Test func aClockSetBackStillReadsJustNow() {
        #expect(caption(after: -300) == "Last dictation, just now")
    }

    @Test func theSkillIsNamedAfterTheTime() {
        #expect(caption(after: 125, skill: "Email") == "Last dictation, 2 min ago, with Email")
        #expect(caption(after: 0, skill: "Email") == "Last dictation, just now, with Email")
    }
}
