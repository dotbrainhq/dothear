import Testing

@testable import DotHearCore

struct UtteranceCutterTests {
    private let size = UtteranceCutter.chunkSize

    /// Feeds one chunk per probability and collects what comes out.
    private func run(
        _ probabilities: [Float], settings: UtteranceCutter.Settings = .init()
    ) -> [UtteranceCutter.Utterance] {
        var cutter = UtteranceCutter(settings: settings)
        return probabilities.compactMap { probability in
            cutter.push([Float](repeating: probability, count: size), probability: probability)
        }
    }

    @Test func quietGivesNothing() {
        #expect(run([0, 0.1, 0.3, 0.6, 0]).isEmpty)
    }

    @Test func speechThenPauseGivesOneFinal() throws {
        let out = run([0, 0.9, 0.9, 0.9, 0.1, 0.1, 0])
        let utterance = try #require(out.first)
        #expect(out.count == 1)
        #expect(utterance.isFinal)
        // One chunk before the first loud one, three loud, two quiet.
        #expect(utterance.samples.count == 6 * size)
        #expect(utterance.startSample == 0)
    }

    @Test func startCountsFromTheChunkBeforeSpeech() throws {
        let out = run([0, 0, 0, 0.9, 0.1, 0.1])
        #expect(try #require(out.first).startSample == 2 * size)
    }

    @Test func oneQuietChunkDoesNotEndTheUtterance() {
        let out = run([0.9, 0.1, 0.9, 0.1, 0.1])
        #expect(out.count == 1)
        #expect(out.first?.samples.count == 5 * size)
    }

    @Test func midRangeKeepsAnUtteranceGoingButDoesNotStartOne() {
        // 0.75 is between the end and start levels.
        #expect(run([0.75, 0.75, 0.75]).isEmpty)
        #expect(run([0.9, 0.75, 0.75, 0.75]).isEmpty)
    }

    @Test func longSpeechSendsGrowingPartialsThenTheFinal() {
        let out = run([Float](repeating: 0.9, count: 13) + [0, 0])
        #expect(out.map(\.isFinal) == [false, false, true])
        #expect(out.map { $0.samples.count / size } == [6, 12, 15])
        #expect(Set(out.map(\.startSample)) == [0])
    }

    @Test func speechPastTheLimitIsCutAndCarriesOnWithoutRepeating() {
        var settings = UtteranceCutter.Settings()
        settings.maxChunks = 4
        settings.chunksPerPartial = 100
        let out = run([Float](repeating: 0.9, count: 8) + [0, 0], settings: settings)
        #expect(out.map(\.isFinal) == [true, true])
        #expect(out.map(\.startSample) == [0, 4 * size])
    }

    @Test func finishEndsSpeechInProgress() {
        var cutter = UtteranceCutter()
        _ = cutter.push([Float](repeating: 0, count: size), probability: 0.9)
        let utterance = cutter.finish()
        #expect(utterance?.isFinal == true)
        #expect(cutter.finish() == nil)
    }
}
