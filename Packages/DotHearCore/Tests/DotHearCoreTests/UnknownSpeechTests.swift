import Foundation
import Testing

@testable import DotHearCore

/// From a real call (2026-12-01): Bengali spoken near the microphone, which the speech model
/// does not know, came out as "připox", "Zniku" and "Je suis parti." among English lines.
@MainActor @Suite struct UnknownSpeechTests {
    private let english = [
        "So we started with how to open a space.", "Then we looked at how groups decide together.",
    ]
    private let german = [
        "Wir treffen uns morgen um zehn Uhr im Büro.", "Dann besprechen wir den Plan für die nächste Woche.",
    ]

    @Test(arguments: ["připox", "Zniku", "gatero ifny", "Je suis parti.", "Пошли.", "Što za klocku?", "Dorjata Bundhokoro", "Tři",
        "Ami ektupare ashti.", "Idaku tħaġ raqbu.", "Jag som har det.", "A to usa potom beza iła?",
    ])
    func wordsOfNoLanguageInTheMeetingAreUnknownSpeech(_ text: String) {
        #expect(UnknownSpeech.isAll(text, confidence: 0.6, after: english, own: ["en"]))
    }

    /// Measured on a quiet voice: "No" scored 0.60 and "Not yet" 0.61.
    @Test(arguments: ["No", "Not yet", "Yep.", "Okay.", "Mm-hmm.", "Oof", "GitHub.", "Jira ticket", "Rajesh."])
    func aQuietWordOfTheMeetingIsKept(_ text: String) {
        #expect(!UnknownSpeech.isAll(text, confidence: 0.6, after: english, own: ["en"]))
    }

    @Test func oneMisheardWordDoesNotLoseARealLine() {
        #expect(!UnknownSpeech.isAll("Sitten, how about you?", confidence: 0.6, after: english, own: ["en"]))
    }

    /// From the same call: these lines of spoken English read as Dutch.
    @Test func hesitantEnglishThatReadsAsAnotherLanguageStillCountsAsEnglish() {
        let hesitant = [
            "Um yes, I am I would say I'm", "a mixture of five and six maybe.",
            "I uh I think it's mainly because we have had such a", "bit of that uh", "slammed with some tickets, but uh",
        ]
        #expect(!UnknownSpeech.isAll("It's alright. I I've got this, basically.", confidence: 0.6, after: hesitant, own: ["en"]))
    }

    @Test func aSentenceInAnotherLanguageSaidClearlyIsKept() {
        #expect(!UnknownSpeech.isAll("Je suis parti.", confidence: 0.93, after: english, own: ["en"]))
    }

    /// The other speech models give no score, and some of them know the language.
    @Test func withoutAScoreNothingIsLeftOut() {
        #expect(!UnknownSpeech.isAll("Zniku", confidence: nil, after: english, own: ["en"]))
    }

    @Test func theMeetingsOwnLanguageDecidesNotEnglish() {
        #expect(!UnknownSpeech.isAll("Alles klar.", confidence: 0.6, after: german, own: ["en"]))
        #expect(!UnknownSpeech.isAll("Im Büro, natürlich.", confidence: 0.6, after: german, own: ["en"]))
        #expect(UnknownSpeech.isAll("Alles klar.", confidence: 0.6, after: english, own: ["en"]))
    }

    @Test func beforeAnythingWasSaidTheMacsLanguageDecides() {
        #expect(UnknownSpeech.isAll("Zniku", confidence: 0.6, after: [], own: ["en"]))
        #expect(!UnknownSpeech.isAll("Okay.", confidence: 0.6, after: [], own: ["en"]))
    }

    @Test func aLineOfUnknownSpeechIsNotKeptAndItsMarkMovesOn() {
        var meeting = Meeting(title: "Call", started: .now)
        meeting.hear(TranscriptLine(speaker: .them, text: "So that is part of it.", start: 66, isFinal: true))
        let odd = TranscriptLine(speaker: .me, text: "Zniku", start: 70, isFinal: true)
        meeting.hear(odd, isUnknownSpeech: true)
        #expect(meeting.lines.map(\.text) == ["So that is part of it."])
    }

    @Test func aPartialThatGrowsIntoWordsIsKept() {
        var meeting = Meeting(title: "Call", started: .now)
        let partial = TranscriptLine(speaker: .me, text: "Ja", start: 4, isFinal: false)
        meeting.hear(partial, isUnknownSpeech: true)
        #expect(meeting.lines.isEmpty)
        meeting.hear(TranscriptLine(id: partial.id, speaker: .me, text: "Yeah, okay.", start: 4, isFinal: true))
        #expect(meeting.lines.map(\.text) == ["Yeah, okay."])
    }
}

private struct ScoringTranscriber: Transcriber {
    func transcribe(_ samples: [Float]) async throws -> String { "Zniku" }
    func transcribeScored(_ samples: [Float]) async throws -> (text: String, confidence: Float?) {
        ("Zniku", 0.5)
    }
}

private struct ChunkVoiceDetector: VoiceDetector {
    mutating func speechProbability(of chunk: [Float]) async throws -> Float { chunk[0] }
}

struct LineConfidenceTests {
    @Test func aLineCarriesTheSpeechModelsScore() async {
        let listener = Listener(transcriber: ScoringTranscriber()) { ChunkVoiceDetector() }
        let me = AsyncStream<[Float]> { sink in
            for probability: Float in [0, 0.9, 0.9, 0, 0] {
                sink.yield([Float](repeating: probability, count: UtteranceCutter.chunkSize))
            }
            sink.finish()
        }
        var lines: [TranscriptLine] = []
        for await line in listener.lines(me: me, them: AsyncStream { $0.finish() }) { lines.append(line) }
        #expect(lines.last?.confidence == 0.5)
    }
}
