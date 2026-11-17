/// Dictation: everything said while the shortcut was down becomes one piece of text.
public enum Dictation {
    /// - Parameter samples: 16 kHz mono, the whole time the shortcut was down.
    /// - Returns: What was said, or an empty string when nobody spoke.
    public static func text(
        from samples: [Float], transcriber: any Transcriber, detector: any VoiceDetector
    ) async -> String {
        var detector = detector
        var settings = UtteranceCutter.Settings()
        // Nobody reads along while the words are worked out, so there are no partials.
        settings.chunksPerPartial = .max
        var cutter = UtteranceCutter(settings: settings)
        var parts: [String] = []

        func keep(_ utterance: UtteranceCutter.Utterance?) async {
            guard let utterance,
                let text = try? await transcriber.transcribe(utterance.samples), !text.isEmpty
            else { return }
            parts.append(text)
        }

        let size = UtteranceCutter.chunkSize
        for start in stride(from: 0, to: samples.count, by: size) {
            var chunk = Array(samples[start..<min(start + size, samples.count)])
            // The shortcut is often let go mid-chunk; the last word still counts.
            chunk.append(contentsOf: [Float](repeating: 0, count: size - chunk.count))
            let probability = (try? await detector.speechProbability(of: chunk)) ?? 0
            await keep(cutter.push(chunk, probability: probability))
        }
        await keep(cutter.finish())
        return parts.joined(separator: " ")
    }

    /// How loud a piece of audio is, from 0 (silence) to 1 (a raised voice), for the level bars.
    public static func level(of samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }
        let power = samples.reduce(Float(0)) { $0 + $1 * $1 } / Float(samples.count)
        // Speech at arm's length sits near 0.05 RMS; 0.2 fills the bar.
        return min(1, power.squareRoot() / 0.2)
    }
}
