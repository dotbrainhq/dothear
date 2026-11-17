import AVFoundation

/// "Me": the default input device, as a stream of 16 kHz mono samples.
/// Keeps going when the input device changes (headphones plugged in, AirPods connected).
public final class MicCapture: @unchecked Sendable {
    // All state below is touched on `queue` only.
    private let queue = DispatchQueue(label: "com.dothear.mic")
    private let engine = AVAudioEngine()
    private var continuation: AsyncStream<[Float]>.Continuation?
    private var observer: NSObjectProtocol?
    private var voiceProcessing = false

    public init() {}

    /// Starts the microphone. The stream ends when `stop()` is called.
    /// - Parameter voiceProcessing: Apple's echo removal, so the mic does not hear the speakers.
    public func start(voiceProcessing: Bool = false) throws -> AsyncStream<[Float]> {
        try queue.sync {
            guard continuation == nil else { throw AudioError("microphone already started") }
            self.voiceProcessing = voiceProcessing
            let (stream, sink) = AsyncStream<[Float]>.makeStream()
            continuation = sink
            do {
                try run()
            } catch {
                continuation = nil
                throw error
            }
            observer = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
            ) { [weak self] _ in
                guard let self else { return }
                queue.async { self.restart() }
            }
            return stream
        }
    }

    public func stop() {
        queue.sync {
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            halt()
            continuation?.finish()
            continuation = nil
        }
    }

    private func run() throws {
        let input = engine.inputNode
        if input.isVoiceProcessingEnabled != voiceProcessing {
            try input.setVoiceProcessingEnabled(voiceProcessing)
        }
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw AudioError("no microphone input")
        }
        let resampler = try Resampler(from: format)
        let sink = continuation
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in
            sink?.yield(resampler.convert(buffer))
        }
        engine.prepare()
        try engine.start()
    }

    private func halt() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    private func restart() {
        guard continuation != nil else { return }
        halt()
        // A device that is mid-switch can refuse once; the next change notification tries again.
        try? run()
    }
}
