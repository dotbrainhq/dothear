import Foundation
import Testing

@testable import DotHearCore

@Suite struct CallEndTests {
    private struct Check {
        var at: TimeInterval
        var micHeld: Bool
        var callShows = false
    }

    /// What the rule answers to each check, asked in order of one meeting.
    private func answers(_ checks: [Check]) -> [Bool] {
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        var end = CallEnd()
        return checks.map {
            end.isOver(micHeld: $0.micHeld, callShows: $0.callShows, now: start.addingTimeInterval($0.at))
        }
    }

    @Test func theMeetingEndsWhenTheCallAppStaysOffTheMicrophone() {
        let said = answers([
            Check(at: 0, micHeld: true), Check(at: 2, micHeld: false), Check(at: 16, micHeld: false),
            Check(at: 18, micHeld: false),
        ])
        #expect(said == [false, false, false, true])
    }

    @Test func aMomentOffTheMicrophoneEndsNothing() {
        let said = answers([
            Check(at: 0, micHeld: true), Check(at: 2, micHeld: false), Check(at: 8, micHeld: true),
            Check(at: 20, micHeld: false), Check(at: 30, micHeld: false), Check(at: 36, micHeld: false),
        ])
        #expect(said == [false, false, false, false, false, true])
    }

    @Test func aMeetingWithNoCallNeverEndsByItself() {
        #expect(answers([Check(at: 0, micHeld: false), Check(at: 600, micHeld: false)]) == [false, false])
    }

    @Test func aCallThatStartsLaterStillEndsTheMeeting() {
        let said = answers([
            Check(at: 0, micHeld: false), Check(at: 60, micHeld: true), Check(at: 62, micHeld: false),
            Check(at: 80, micHeld: false),
        ])
        #expect(said == [false, false, false, true])
    }

    @Test func aCallStillOnScreenKeepsTheMeetingGoing() {
        let said = answers([
            Check(at: 0, micHeld: true), Check(at: 2, micHeld: false, callShows: true),
            Check(at: 300, micHeld: false, callShows: true), Check(at: 302, micHeld: false),
            Check(at: 318, micHeld: false),
        ])
        #expect(said == [false, false, false, false, true])
    }

    @Test func itSaysSoOnlyOnce() {
        let said = answers([
            Check(at: 0, micHeld: true), Check(at: 1, micHeld: false), Check(at: 17, micHeld: false),
            Check(at: 40, micHeld: false),
        ])
        #expect(said == [false, false, true, false])
    }
}
