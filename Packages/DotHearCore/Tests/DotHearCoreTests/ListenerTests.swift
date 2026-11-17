import Foundation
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

private func stream(_ probabilities: [Float]) -> AsyncStream<[Float]> {
    AsyncStream { sink in
        // Odd-sized pieces, so the listener has to rebuild the chunks itself.
        let samples = probabilities.flatMap {
            [Float](repeating: $0, count: UtteranceCutter.chunkSize)
        }
        for start in stride(from: 0, to: samples.count, by: 1000) {
            sink.yield(Array(samples[start..<min(start + 1000, samples.count)]))
        }
        sink.finish()
    }
}

struct ListenerTests {
    private let listener = Listener(transcriber: FakeTranscriber()) { FakeVoiceDetector() }

    @Test func eachSideGetsItsOwnSpeaker() async {
        var lines: [TranscriptLine] = []
        for await line in listener.lines(
            me: stream([0, 0.9, 0.9, 0, 0]), them: stream([0, 0, 0, 0.9, 0, 0]))
        {
            lines.append(line)
        }
        let me = lines.filter { $0.speaker == .me }
        let them = lines.filter { $0.speaker == .them }
        #expect(me.map(\.text) == ["5 chunks"])
        #expect(them.map(\.text) == ["4 chunks"])
        #expect(me.first?.start == 0)
        #expect(them.first?.start == 2 * 4096.0 / 16_000)
        #expect(lines.map(\.isFinal) == [true, true])
    }

    @Test func aPartialAndItsFinalShareOneLine() async {
        var lines: [TranscriptLine] = []
        let talk = [Float](repeating: 0.9, count: 7) + [0, 0, 0, 0.9, 0, 0]
        for await line in listener.lines(me: stream(talk), them: stream([])) {
            lines.append(line)
        }
        #expect(lines.map(\.isFinal) == [false, true, true])
        #expect(lines[0].id == lines[1].id)
        #expect(lines[1].id != lines[2].id)
    }

    @Test func speechStillGoingWhenTheStreamEndsIsKept() async {
        var lines: [TranscriptLine] = []
        for await line in listener.lines(me: stream([0.9, 0.9]), them: stream([])) {
            lines.append(line)
        }
        #expect(lines.map(\.isFinal) == [true])
    }
}
