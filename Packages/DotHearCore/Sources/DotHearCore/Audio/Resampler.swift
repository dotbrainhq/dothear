import AVFoundation

/// The one audio shape the speech side works in: 16 kHz, mono, Float32.
public enum SpeechAudio {
    public static let sampleRate = 16_000

    static func makeFormat() -> AVAudioFormat {
        AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: Double(sampleRate), channels: 1,
            interleaved: false)!
    }
}

public struct AudioError: Error, CustomStringConvertible, Sendable {
    public let description: String
    init(_ text: String) { description = text }
}

/// Converts buffers of one fixed input format to 16 kHz mono.
/// Each instance is used from one audio queue only, which is what makes it safe to hand to a tap.
final class Resampler: @unchecked Sendable {
    private let converter: AVAudioConverter
    private let output = SpeechAudio.makeFormat()
    private let ratio: Double

    init(from format: AVAudioFormat) throws {
        guard format.sampleRate > 0, let made = AVAudioConverter(from: format, to: output) else {
            throw AudioError("no converter from \(format)")
        }
        converter = made
        ratio = Double(SpeechAudio.sampleRate) / format.sampleRate
    }

    func convert(_ input: AVAudioPCMBuffer) -> [Float] {
        let capacity = AVAudioFrameCount(Double(input.frameLength) * ratio) + 32
        guard input.frameLength > 0,
            let buffer = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: capacity)
        else { return [] }
        var fed = false
        var failure: NSError?
        converter.convert(to: buffer, error: &failure) { _, status in
            if fed {
                status.pointee = .noDataNow
                return nil
            }
            fed = true
            status.pointee = .haveData
            return input
        }
        guard failure == nil, let channel = buffer.floatChannelData else { return [] }
        return Array(UnsafeBufferPointer(start: channel[0], count: Int(buffer.frameLength)))
    }
}

extension SpeechAudio {
    /// Reads a whole audio file as 16 kHz mono samples.
    public static func samples(fromFile url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let resampler = try Resampler(from: file.processingFormat)
        var samples: [Float] = []
        while let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 8192),
            (try? file.read(into: buffer)) != nil, buffer.frameLength > 0
        {
            samples.append(contentsOf: resampler.convert(buffer))
        }
        return samples
    }
}
