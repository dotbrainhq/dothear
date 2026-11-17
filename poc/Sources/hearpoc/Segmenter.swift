import Foundation

/// Cuts a 16 kHz mono stream into utterances by loudness.
/// Emits a growing partial while someone talks, then the final utterance after a pause.
/// Called from one queue only.
final class Segmenter {
    enum Event {
        case partial(samples: [Float], captured: Date)
        case final(samples: [Float], speechEnded: Date)
    }

    private let frame = 480  // 30 ms
    private let threshold: Float
    private let hangFrames = 17  // about 0.5 s of quiet ends an utterance
    private let prerollFrames = 10
    private let maxSamples = 14 * 16_000
    private let partialEvery = 24_000  // 1.5 s

    private var pending: [Float] = []
    private var preroll: [Float] = []
    private var utterance: [Float] = []
    private var speaking = false
    private var quietFrames = 0
    private var voicedFrames = 0
    private var sincePartial = 0
    private var lastSpeech = Date()
    private(set) var peak: Float = 0

    private let emit: (Event) -> Void

    init(threshold: Float, emit: @escaping (Event) -> Void) {
        self.threshold = threshold
        self.emit = emit
    }

    func push(_ samples: [Float]) {
        pending.append(contentsOf: samples)
        var offset = 0
        while pending.count - offset >= frame {
            process(Array(pending[offset..<offset + frame]))
            offset += frame
        }
        pending.removeFirst(offset)
    }

    private func process(_ chunk: [Float]) {
        var sum: Float = 0
        for sample in chunk { sum += sample * sample }
        let rms = (sum / Float(chunk.count)).squareRoot()
        peak = max(peak, rms)
        let loud = rms >= threshold

        guard speaking else {
            preroll.append(contentsOf: chunk)
            if preroll.count > prerollFrames * frame {
                preroll.removeFirst(preroll.count - prerollFrames * frame)
            }
            if loud {
                speaking = true
                utterance = preroll
                preroll = []
                quietFrames = 0
                voicedFrames = 1
                sincePartial = 0
                lastSpeech = Date()
            }
            return
        }

        utterance.append(contentsOf: chunk)
        sincePartial += chunk.count
        if loud {
            quietFrames = 0
            voicedFrames += 1
            lastSpeech = Date()
        } else {
            quietFrames += 1
        }

        if quietFrames >= hangFrames || utterance.count >= maxSamples {
            // Fewer than five loud frames is a click or a keystroke, not speech.
            if voicedFrames >= 5 { emit(.final(samples: utterance, speechEnded: lastSpeech)) }
            utterance = []
            speaking = false
        } else if sincePartial >= partialEvery {
            sincePartial = 0
            emit(.partial(samples: utterance, captured: Date()))
        }
    }
}
