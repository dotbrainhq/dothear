import FluidAudio
import Foundation

/// The speech models the person can choose between. All run on this Mac only. They differ
/// in size, speed and the languages they understand.
public enum SpeechModel: String, Sendable, CaseIterable, Identifiable {
    /// The best one, and the default. On a seven minute reading on 2026-11-17 it got
    /// PHP, REST API and WooCommerce right where `standard` did not, at the same speed.
    case ultra
    case standard
    /// A fifth of the parameters. On a 31 second reading on 2026-11-18 it took 0.14 s where
    /// `ultra` took 0.38 s, in 82 MB of memory against 137 MB, and got two phrases wrong.
    case small
    case japanese
    /// Measured 2026-11-18 on 25 read sentences per language: 6.9% of Chinese characters and
    /// 10% of Korean ones wrong, at 0.05 s a sentence. Hindi and Arabic come out as nonsense.
    case senseVoice
    /// Whisper large-v3 turbo. Same test: 2.5% of Arabic characters wrong, 13 to 20% of Hindi
    /// ones, at about a second a sentence, twenty times slower than the others.
    case whisper

    public static let key = "speechModel"

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .ultra: "Parakeet Ultra"
        case .standard: "Parakeet v3"
        case .small: "Parakeet Small"
        case .japanese: "Parakeet Japanese"
        case .senseVoice: "SenseVoice Small"
        case .whisper: "Whisper Turbo"
        }
    }

    public var about: String {
        switch self {
        case .ultra:
            "The most accurate. 25 European languages. Better with product names and technical words."
        case .standard:
            "A smaller download. 25 European languages. A little less accurate with unusual words."
        case .small: "English only. The lightest and fastest. Misses more unusual words."
        case .japanese: "Japanese only."
        case .senseVoice: "Chinese, Cantonese, Japanese, Korean and English. Fast and light."
        case .whisper:
            "Hindi, Arabic and about 100 other languages. Slower: words appear about a second after each sentence."
        }
    }

    /// Size on disk, measured 2026-11-17 and 2026-11-18.
    public var approximateBytes: Int {
        switch self {
        case .ultra: 632_000_000
        case .standard: 493_000_000
        case .small: 221_000_000
        case .japanese: 603_000_000
        case .senseVoice: 240_000_000
        case .whisper: 649_000_000
        }
    }

    enum Engine {
        case parakeet(AsrModelVersion)
        case senseVoice
        case whisper
    }

    var engine: Engine {
        switch self {
        case .ultra: .parakeet(.ultra)
        case .standard: .parakeet(.v3)
        case .small: .parakeet(.tdtCtc110m)
        case .japanese: .parakeet(.tdtJa)
        case .senseVoice: .senseVoice
        case .whisper: .whisper
        }
    }

    /// The word list is checked by a second model that knows English spelling only, and
    /// it reads Parakeet's word timings.
    public var checksWordList: Bool {
        switch self {
        case .ultra, .standard, .small: true
        case .japanese, .senseVoice, .whisper: false
        }
    }

    /// How the audio is cut for this model. Whisper takes about a second a pass, so it is
    /// asked once a sentence is over and not every 1.5 s while someone talks.
    public var cutterSettings: UtteranceCutter.Settings {
        var settings = UtteranceCutter.Settings()
        if self == .whisper { settings.chunksPerPartial = .max }
        return settings
    }

    /// The model the person chose. Until they choose, the best one, unless this Mac
    /// already holds only the other: an update must not start a download nobody asked for.
    public static func current(defaults: UserDefaults = .standard) -> SpeechModel {
        if let chosen = defaults.string(forKey: key).flatMap(SpeechModel.init) { return chosen }
        let hasBest = ModelStore(model: .ultra).isDownloaded
        return !hasBest && ModelStore(model: .standard).isDownloaded ? .standard : .ultra
    }
}
