import FluidAudio
import Foundation

/// The speech models the person can choose between. All are Parakeet and run on this Mac
/// only. They differ in size, speed and the languages they understand.
public enum SpeechModel: String, Sendable, CaseIterable, Identifiable {
    /// The best one, and the default. On a seven minute reading on 2026-11-17 it got
    /// PHP, REST API and WooCommerce right where `standard` did not, at the same speed.
    case ultra
    case standard
    /// A fifth of the parameters. On a 31 second reading on 2026-11-18 it took 0.14 s where
    /// `ultra` took 0.38 s, in 82 MB of memory against 137 MB, and got two phrases wrong.
    case small
    case japanese

    public static let key = "speechModel"

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .ultra: "Parakeet Ultra"
        case .standard: "Parakeet v3"
        case .small: "Parakeet Small"
        case .japanese: "Parakeet Japanese"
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
        }
    }

    /// Size on disk, measured 2026-11-17 and 2026-11-18.
    public var approximateBytes: Int {
        switch self {
        case .ultra: 632_000_000
        case .standard: 493_000_000
        case .small: 221_000_000
        case .japanese: 603_000_000
        }
    }

    var version: AsrModelVersion {
        switch self {
        case .ultra: .ultra
        case .standard: .v3
        case .small: .tdtCtc110m
        case .japanese: .tdtJa
        }
    }

    /// The word list is checked by a second model that knows English spelling only.
    public var checksWordList: Bool { self != .japanese }

    /// The model the person chose. Until they choose, the best one, unless this Mac
    /// already holds only the other: an update must not start a download nobody asked for.
    public static func current(defaults: UserDefaults = .standard) -> SpeechModel {
        if let chosen = defaults.string(forKey: key).flatMap(SpeechModel.init) { return chosen }
        let hasBest = ModelStore(model: .ultra).isDownloaded
        return !hasBest && ModelStore(model: .standard).isDownloaded ? .standard : .ultra
    }
}
