import Foundation

/// Turns the two audio streams into one stream of transcript lines.
///
/// A line arrives first as a partial (`isFinal` false) and is sent again with the same `id`
/// each time its text grows, then once more as final. Replace by `id` to show it live.
public struct Listener: Sendable {
    private let transcriber: any Transcriber
    private let makeVoiceDetector: @Sendable () -> any VoiceDetector
    private let cutterSettings: UtteranceCutter.Settings
    private let names: (any SpeakerNames)?

    /// - Parameter names: Who the meeting app showed as speaking, to name the "Them" lines.
    public init(
        transcriber: any Transcriber,
        cutterSettings: UtteranceCutter.Settings = .init(),
        names: (any SpeakerNames)? = nil,
        makeVoiceDetector: @escaping @Sendable () -> any VoiceDetector
    ) {
        self.transcriber = transcriber
        self.cutterSettings = cutterSettings
        self.names = names
        self.makeVoiceDetector = makeVoiceDetector
    }

    /// - Parameters:
    ///   - me: 16 kHz mono samples from the microphone.
    ///   - them: 16 kHz mono samples from the Mac's sound output.
    /// - Returns: Lines as they are heard. Ends when both inputs end.
    public func lines(
        me: AsyncStream<[Float]>, them: AsyncStream<[Float]>
    ) -> AsyncStream<TranscriptLine> {
        let (stream, sink) = AsyncStream<TranscriptLine>.makeStream()
        let task = Task {
            await withTaskGroup(of: Void.self) { group in
                group.addTask { await follow(.me, me, into: sink) }
                group.addTask { await follow(.them, them, into: sink) }
            }
            sink.finish()
        }
        sink.onTermination = { _ in task.cancel() }
        return stream
    }

    private func follow(
        _ speaker: Speaker, _ source: AsyncStream<[Float]>,
        into sink: AsyncStream<TranscriptLine>.Continuation
    ) async {
        let size = UtteranceCutter.chunkSize
        var detector = makeVoiceDetector()
        var cutter = UtteranceCutter(settings: cutterSettings)
        var pending: [Float] = []
        var lineID = UUID()

        func send(_ utterance: UtteranceCutter.Utterance) async {
            defer { if utterance.isFinal { lineID = UUID() } }
            // The utterance was cut just now, so its sound ran from this long ago until now.
            let heard = Date()
            let length = Double(utterance.samples.count) / Double(SpeechAudio.sampleRate)
            let name = speaker == .them ? names?.name(from: heard.addingTimeInterval(-length), to: heard) : nil
            guard let (text, confidence) = try? await transcriber.transcribeScored(utterance.samples),
                !text.isEmpty
            else { return }
            sink.yield(
                TranscriptLine(
                    id: lineID, speaker: speaker, name: name, text: text,
                    start: Double(utterance.startSample) / Double(SpeechAudio.sampleRate),
                    isFinal: utterance.isFinal, length: length, confidence: confidence))
        }

        for await samples in source {
            pending.append(contentsOf: samples)
            var offset = 0
            while pending.count - offset >= size {
                let chunk = Array(pending[offset..<offset + size])
                offset += size
                // A chunk the detector cannot score counts as quiet.
                let probability = (try? await detector.speechProbability(of: chunk)) ?? 0
                if let utterance = cutter.push(chunk, probability: probability) {
                    await send(utterance)
                }
            }
            pending.removeFirst(offset)
            if Task.isCancelled { return }
        }
        if let utterance = cutter.finish() { await send(utterance) }
    }
}
