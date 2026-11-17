import FluidAudio

/// Says how likely a chunk of audio is to be speech, from 0 to 1.
/// One detector follows one stream, because it remembers what came before.
public protocol VoiceDetector: Sendable {
    /// - Parameter chunk: `UtteranceCutter.chunkSize` samples at 16 kHz.
    mutating func speechProbability(of chunk: [Float]) async throws -> Float
}

/// The Silero voice detector that ships with FluidAudio.
public struct SileroVoiceDetector: VoiceDetector {
    private let manager: VadManager
    private var state = VadStreamState.initial()

    public init(manager: VadManager) {
        self.manager = manager
    }

    public mutating func speechProbability(of chunk: [Float]) async throws -> Float {
        let result = try await manager.processStreamingChunk(chunk, state: state)
        state = result.state
        return result.probability
    }
}
