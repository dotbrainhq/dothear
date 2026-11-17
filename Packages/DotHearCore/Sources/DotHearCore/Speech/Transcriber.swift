import FluidAudio

/// Turns one utterance of 16 kHz mono audio into text.
public protocol Transcriber: Sendable {
    func transcribe(_ samples: [Float]) async throws -> String
}

/// Parakeet through FluidAudio. Runs on this Mac only.
public struct ParakeetTranscriber: Transcriber {
    private let manager: AsrManager
    private let decoderLayers: Int
    private let minimumSamples = ASRConstants.minimumRequiredSamples(
        forSampleRate: SpeechAudio.sampleRate)

    init(manager: AsrManager) async {
        self.manager = manager
        decoderLayers = await manager.decoderLayerCount
    }

    public func transcribe(_ samples: [Float]) async throws -> String {
        var audio = samples
        // The model refuses less than a second of audio, so short utterances get quiet added.
        if audio.count < minimumSamples {
            audio.append(contentsOf: [Float](repeating: 0, count: minimumSamples - audio.count))
        }
        // Every utterance starts clean; carrying state over would join unrelated sentences.
        var state = TdtDecoderState.make(decoderLayers: decoderLayers)
        let result = try await manager.transcribe(audio, decoderState: &state)
        return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
