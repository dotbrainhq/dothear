import Foundation
import Testing

@testable import DotHearCore

@Suite struct SpeakerNamesTests {
    private let zero = Date(timeIntervalSinceReferenceDate: 1000)
    private func at(_ seconds: Double) -> Date { zero.addingTimeInterval(seconds) }

    @Test func namesALineByWhoWasMarkedThroughIt() {
        let sightings = SpeakerSightings()
        for step in 0..<10 { sightings.saw("Priya Nair", at: at(Double(step) * 0.4)) }
        #expect(sightings.name(from: at(0), to: at(4)) == "Priya Nair")
    }

    @Test func aMarkLeftFromBeforeTheLineDoesNotNameIt() {
        let sightings = SpeakerSightings()
        for step in 0..<10 { sightings.saw("Priya Nair", at: at(Double(step) * 0.4)) }
        for step in 10..<20 { sightings.saw("Tom Becker", at: at(Double(step) * 0.4)) }
        #expect(sightings.name(from: at(4), to: at(7.6)) == "Tom Becker")
    }

    @Test func twoPeopleSharingALineLeaveItUnnamed() {
        let sightings = SpeakerSightings()
        for step in 0..<10 { sightings.saw(step % 2 == 0 ? "Priya Nair" : "Tom Becker", at: at(Double(step) * 0.4)) }
        #expect(sightings.name(from: at(0), to: at(4)) == nil)
    }

    @Test func aLineNobodyLookedAtStaysUnnamed() {
        let sightings = SpeakerSightings()
        sightings.saw("Priya Nair", at: at(1))
        #expect(sightings.name(from: at(0), to: at(4)) == nil)
        #expect(sightings.name(from: at(10), to: at(14)) == nil)
    }

    @Test func looksWithNobodyMarkedCountAgainstAName() {
        let sightings = SpeakerSightings()
        for step in 0..<10 { sightings.saw(step < 4 ? "Priya Nair" : nil, at: at(Double(step) * 0.4)) }
        #expect(sightings.name(from: at(0), to: at(4)) == nil)
    }

    @Test func aNameIsSavedAndReadBack() throws {
        let meeting = Meeting(title: "Weekly sync", started: zero, duration: 60, lines: [
            TranscriptLine(speaker: .them, name: "Priya Nair", text: "The form goes live Thursday.", start: 2, isFinal: true),
            TranscriptLine(speaker: .me, text: "Right.", start: 9, isFinal: true),
            TranscriptLine(speaker: .them, name: "A: *B*", text: "Fine.", start: 12, isFinal: true),
            TranscriptLine(speaker: .them, text: "And wholesale?", start: 15, isFinal: true),
        ])
        let text = MeetingFile.markdown(for: meeting)
        #expect(text.contains("[0:02] **Priya Nair:** The form goes live Thursday."))
        let back = try #require(MeetingFile.meeting(from: text))
        #expect(back.lines.map(\.label) == ["Priya Nair", "Me", "A B", "Them"])
        #expect(back.lines.map(\.speaker) == [.them, .me, .them, .them])
    }
}
