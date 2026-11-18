import Foundation
import Testing

@testable import DotHearCore

/// SenseVoice and Whisper on the recorded sentence. Each runs only when its model is on disk.
struct OtherEngineTests {
    static let onDisk = [SpeechModel.senseVoice, .whisper].filter {
        ModelStore(model: $0).isDownloaded
    }

    private func play(_ samples: [Float]) -> AsyncStream<[Float]> {
        AsyncStream { sink in
            for start in stride(from: 0, to: samples.count, by: 1600) {
                sink.yield(Array(samples[start..<min(start + 1600, samples.count)]))
            }
            sink.finish()
        }
    }

    @Test(arguments: onDisk)
    func aRecordedSentenceComesOut(model: SpeechModel) async throws {
        let url = try #require(
            Bundle.module.url(
                forResource: "quarterly-report", withExtension: "wav", subdirectory: "Fixtures"))
        let second = [Float](repeating: 0, count: SpeechAudio.sampleRate)
        let sentence = second + (try SpeechAudio.samples(fromFile: url)) + second + second

        let loaded = try await ModelStore(model: model).load()
        let listener = Listener(
            transcriber: loaded.transcriber, cutterSettings: loaded.cutterSettings
        ) { loaded.makeVoiceDetector() }

        var lines: [TranscriptLine] = []
        for await line in listener.lines(me: play(second + second), them: play(sentence)) {
            lines.append(line)
        }

        let text = lines.filter(\.isFinal).map(\.text).joined(separator: " ").lowercased()
        #expect(text.contains("quarterly report"))
        // Whisper is too slow to keep up with someone still talking.
        if model == .whisper { #expect(lines.allSatisfy { $0.isFinal }) }
    }

    @Test func aTwentiethOfASecondIsNotTooShortForSenseVoice() async throws {
        guard ModelStore(model: .senseVoice).isDownloaded else { return }
        let loaded = try await ModelStore(model: .senseVoice).load()
        _ = try await loaded.transcriber.transcribe([Float](repeating: 0, count: 800))
    }

    @Test func onlyParakeetChecksTheWordList() {
        #expect(SpeechModel.ultra.checksWordList)
        #expect(!SpeechModel.senseVoice.checksWordList)
        #expect(!SpeechModel.whisper.checksWordList)
    }
}

struct WhisperLanguageTests {
    @Test func everyLanguageIsListedOnceByName() {
        let all = WhisperLanguage.all
        #expect(Set(all.map(\.code)).count == all.count)
        #expect(Set(all.map(\.name)).count == all.count)
        #expect(all.map(\.name) == all.map(\.name).sorted())
        #expect(all.first { $0.code == "hi" }?.name == "Hindi")
        #expect(all.first { $0.code == "ar" }?.name == "Arabic")
        #expect(all.allSatisfy { $0.name.first?.isUppercase == true && $0.name != $0.code })
    }

    @Test func onlyAKnownCodeCounts() throws {
        let defaults = try #require(UserDefaults(suiteName: "WhisperLanguageTests"))
        defer { defaults.removePersistentDomain(forName: "WhisperLanguageTests") }
        #expect(WhisperLanguage.current(defaults: defaults) == nil)
        defaults.set("hi", forKey: WhisperLanguage.key)
        #expect(WhisperLanguage.current(defaults: defaults) == "hi")
        defaults.set("", forKey: WhisperLanguage.key)
        #expect(WhisperLanguage.current(defaults: defaults) == nil)
        defaults.set("xx", forKey: WhisperLanguage.key)
        #expect(WhisperLanguage.current(defaults: defaults) == nil)
    }
}
