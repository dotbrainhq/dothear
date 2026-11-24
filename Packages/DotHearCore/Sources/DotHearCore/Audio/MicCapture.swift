import AVFoundation

/// "Me": the default input device, as a stream of 16 kHz mono samples.
/// Keeps going when the input device changes (headphones plugged in, AirPods connected).
public final class MicCapture: @unchecked Sendable {
    // All state below is touched on `queue` only.
    private let queue = DispatchQueue(label: "com.dothear.mic")
    private var engine = AVAudioEngine()
    private var continuation: AsyncStream<[Float]>.Continuation?
    private var observer: NSObjectProtocol?
    private var voiceProcessing = false
    private var retries = 0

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
            return stream
        }
    }

    public func stop() {
        queue.sync {
            halt()
            continuation?.finish()
            continuation = nil
        }
    }

    private func run() throws {
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            queue.async { self.restart() }
        }
        let input = engine.inputNode
        if input.isVoiceProcessingEnabled != voiceProcessing {
            try input.setVoiceProcessingEnabled(voiceProcessing)
        }
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw AudioError("no microphone input")
        }
        let sink = continuation
        let resampler = Fitted()
        // No format is asked for: the tap takes the one the device has. Asking for the format
        // of a device that was just left raises an exception Swift cannot catch.
        input.installTap(onBus: 0, bufferSize: 2048, format: nil) { buffer, _ in
            sink?.yield(resampler.convert(buffer))
        }
        engine.prepare()
        try engine.start()
    }

    private func halt() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    private func restart() {
        guard continuation != nil else { return }
        halt()
        // An engine keeps the formats of the device it started on, so the new device gets a
        // new engine.
        engine = AVAudioEngine()
        do {
            try run()
            retries = 0
        } catch {
            // A device that is mid-switch can refuse. A stopped engine sends no more change
            // notifications, so try again shortly, a few times.
            halt()
            guard retries < 5 else { return }
            retries += 1
            queue.asyncAfter(deadline: .now() + 1) { [weak self] in self?.restart() }
        }
    }

    /// A resampler made for the format the buffers really arrive in, and made again when
    /// that changes. Used from the tap's queue only.
    private final class Fitted: @unchecked Sendable {
        private var resampler: Resampler?
        private var format: AVAudioFormat?

        func convert(_ buffer: AVAudioPCMBuffer) -> [Float] {
            if resampler == nil || format != buffer.format {
                format = buffer.format
                resampler = try? Resampler(from: buffer.format)
            }
            return resampler?.convert(buffer) ?? []
        }
    }
}
