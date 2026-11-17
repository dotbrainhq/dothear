import Testing

@testable import DotHearCore

/// Reads the probability straight from the audio: every sample in a test chunk holds it.
private struct FakeVoiceDetector: VoiceDetector {
    mutating func speechProbability(of chunk: [Float]) async throws -> Float { chunk[0] }
}

/// Answers with the length of what it was given, in chunks.
private struct FakeTranscriber: Transcriber {
    func transcribe(_ samples: [Float]) async throws -> String {
        "\(samples.count / UtteranceCutter.chunkSize) chunks"
    }
}

private func audio(_ probabilities: [Float]) -> [Float] {
    probabilities.flatMap { [Float](repeating: $0, count: UtteranceCutter.chunkSize) }
}

struct DictationTests {
    private func text(from samples: [Float]) async -> String {
        await Dictation.text(
            from: samples, transcriber: FakeTranscriber(), detector: FakeVoiceDetector())
    }

    @Test func joinsEverySentenceIntoOneText() async {
        let said = await text(from: audio([0, 1, 1, 0, 0, 0, 1, 1, 1, 0, 0]))
        #expect(said == "5 chunks 6 chunks")
    }

    @Test func silenceGivesNothing() async {
        #expect(await text(from: audio([0, 0, 0, 0])) == "")
        #expect(await text(from: []) == "")
    }

    @Test func keepsWordsSaidRightUpToTheEnd() async {
        let cutShort = audio([0, 1, 1]) + [Float](repeating: 1, count: 1000)
        #expect(await text(from: cutShort) == "4 chunks")
    }

    @Test func sendsNoPartials() async {
        // Ten loud chunks in a row would give a partial in a meeting.
        let said = await text(from: audio([0] + [Float](repeating: 1, count: 10) + [0, 0]))
        #expect(said == "13 chunks")
    }

    @Test func levelRunsFromSilenceToFull() {
        #expect(Dictation.level(of: []) == 0)
        #expect(Dictation.level(of: [0, 0, 0]) == 0)
        #expect(Dictation.level(of: [0.1, -0.1, 0.1]) == 0.5)
        #expect(Dictation.level(of: [0.9, -0.9]) == 1)
    }
}
