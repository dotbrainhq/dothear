import Testing

@testable import DotHearCore

@Test(arguments: [(0.0, "0:00"), (7.9, "0:07"), (247.0, "4:07"), (3729.0, "1:02:09"), (-3.0, "0:00")])
func timestampReadsLikeAClock(start: Double, expected: String) {
    let line = TranscriptLine(speaker: .them, text: "Thirty is fine.", start: start, isFinal: true)
    #expect(line.timestamp == expected)
}

@Test func speakersAreOnlyMeAndThem() {
    #expect(Speaker.allCases.map(\.rawValue) == ["Me", "Them"])
}
