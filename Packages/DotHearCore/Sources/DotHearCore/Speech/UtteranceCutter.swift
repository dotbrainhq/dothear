/// Cuts a stream of audio chunks into utterances, given how likely each chunk is to be speech.
/// Sends a growing partial while someone talks, then the final after a pause.
/// Holds no model, so the same numbers in always give the same cuts out.
public struct UtteranceCutter: Sendable {
    /// Samples per chunk: 256 ms at 16 kHz, the size the voice detector works in.
    public static let chunkSize = 4096

    public struct Settings: Sendable {
        /// A chunk at or above this starts an utterance.
        public var startProbability: Float = 0.85
        /// A chunk below this counts as quiet once an utterance has started.
        public var endProbability: Float = 0.70
        /// Quiet chunks in a row that end an utterance. Two is about half a second.
        public var quietChunksToEnd = 2
        /// Chunks between partials. Six is about 1.5 s.
        public var chunksPerPartial = 6
        /// Longest utterance, in chunks. The speech model takes 15 s at most; 54 is about 13.8 s.
        public var maxChunks = 54

        public init() {}
    }

    public struct Utterance: Sendable, Equatable {
        public var samples: [Float]
        /// Where the utterance starts, in samples from the start of the stream.
        public var startSample: Int
        public var isFinal: Bool
    }

    private let settings: Settings
    private var previous: [Float] = []
    private var samples: [Float] = []
    private var startSample = 0
    private var processed = 0
    private var speaking = false
    private var chunks = 0
    private var quietChunks = 0
    private var sincePartial = 0

    public init(settings: Settings = Settings()) {
        self.settings = settings
    }

    /// Feeds one chunk. Returns a partial or a final utterance when there is one to transcribe.
    public mutating func push(_ chunk: [Float], probability: Float) -> Utterance? {
        defer { processed += chunk.count }

        guard speaking else {
            if probability >= settings.startProbability {
                // The chunk before the first loud one often holds the first consonant.
                speaking = true
                samples = previous + chunk
                startSample = processed - previous.count
                chunks = 1
                quietChunks = 0
                sincePartial = 1
            }
            previous = chunk
            return nil
        }

        samples.append(contentsOf: chunk)
        chunks += 1
        sincePartial += 1
        quietChunks = probability < settings.endProbability ? quietChunks + 1 : 0

        if quietChunks >= settings.quietChunksToEnd {
            previous = chunk
            return finish()
        }
        if chunks >= settings.maxChunks {
            // Cut mid-speech: the next utterance must not repeat this chunk.
            previous = []
            return finish()
        }
        if sincePartial >= settings.chunksPerPartial {
            sincePartial = 0
            return Utterance(samples: samples, startSample: startSample, isFinal: false)
        }
        return nil
    }

    /// Ends the utterance in progress, if any. Call when the stream stops.
    public mutating func finish() -> Utterance? {
        guard speaking else { return nil }
        speaking = false
        defer { samples = [] }
        return Utterance(samples: samples, startSample: startSample, isFinal: true)
    }
}
