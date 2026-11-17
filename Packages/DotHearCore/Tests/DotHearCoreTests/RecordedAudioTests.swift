import Foundation
import Testing

@testable import DotHearCore

/// The real voice detector and the real speech model on a recorded sentence.
/// Needs the model on disk (493 MB), so it is skipped on a Mac that has not downloaded it.
@Suite(.enabled(if: ModelStore(model: .standard).isDownloaded))
struct RecordedAudioTests {
    private func play(_ samples: [Float]) -> AsyncStream<[Float]> {
        AsyncStream { sink in
            for start in stride(from: 0, to: samples.count, by: 1600) {
                sink.yield(Array(samples[start..<min(start + 1600, samples.count)]))
            }
            sink.finish()
        }
    }

    @Test func aRecordedSentenceComesOutAsOneLineFromThem() async throws {
        let url = try #require(
            Bundle.module.url(
                forResource: "quarterly-report", withExtension: "wav", subdirectory: "Fixtures"))
        let second = [Float](repeating: 0, count: SpeechAudio.sampleRate)
        let sentence = second + (try SpeechAudio.samples(fromFile: url)) + second + second

        let loaded = try await ModelStore(model: .standard).load()
        let listener = Listener(transcriber: loaded.transcriber) { loaded.makeVoiceDetector() }

        var finals: [TranscriptLine] = []
        for await line in listener.lines(me: play(second + second), them: play(sentence))
        where line.isFinal {
            finals.append(line)
        }

        #expect(finals.allSatisfy { $0.speaker == .them })
        let text = finals.map(\.text).joined(separator: " ").lowercased()
        #expect(text.contains("quarterly report"))
        #expect(text.contains("friday"))
        // The sentence starts after one second of quiet.
        let start = try #require(finals.first?.start)
        #expect(start > 0.5 && start < 1.5)
    }
}
