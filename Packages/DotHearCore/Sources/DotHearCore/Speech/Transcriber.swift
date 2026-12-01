import FluidAudio

/// Turns one utterance of 16 kHz mono audio into text.
public protocol Transcriber: Sendable {
    func transcribe(_ samples: [Float]) async throws -> String
    /// The text with how sure the model is of it, 0 to 1. Nil when the model gives no score.
    func transcribeScored(_ samples: [Float]) async throws -> (text: String, confidence: Float?)
}

extension Transcriber {
    public func transcribeScored(_ samples: [Float]) async throws -> (text: String, confidence: Float?) {
        (try await transcribe(samples), nil)
    }
}

/// Parakeet through FluidAudio. Runs on this Mac only.
public struct ParakeetTranscriber: Transcriber {
    private let manager: AsrManager
    /// Set when the person keeps a word list and the word model is on this Mac.
    private let words: VocabularyBoostingSession?
    private let decoderLayers: Int
    private let minimumSamples = ASRConstants.minimumRequiredSamples(
        forSampleRate: SpeechAudio.sampleRate)

    init(manager: AsrManager, words: VocabularyBoostingSession? = nil) async {
        self.manager = manager
        self.words = words
        decoderLayers = await manager.decoderLayerCount
    }

    public func transcribe(_ samples: [Float]) async throws -> String {
        try await transcribeScored(samples).text
    }

    public func transcribeScored(_ samples: [Float]) async throws -> (text: String, confidence: Float?) {
        var audio = samples
        // The model refuses less than a second of audio, so short utterances get quiet added.
        if audio.count < minimumSamples {
            audio.append(contentsOf: [Float](repeating: 0, count: minimumSamples - audio.count))
        }
        // Every utterance starts clean; carrying state over would join unrelated sentences.
        var state = TdtDecoderState.make(decoderLayers: decoderLayers)
        let result = try await manager.transcribe(audio, decoderState: &state)
        var text = result.text
        if let words, let timings = result.tokenTimings, !timings.isEmpty {
            // The second model hears the same audio and only speaks up for a listed word.
            let checked = await words.rescore(text: text, tokenTimings: timings, audioSamples: audio)
            text = checked?.text ?? text
        }
        return (text.trimmingCharacters(in: .whitespacesAndNewlines), result.confidence)
    }
}
