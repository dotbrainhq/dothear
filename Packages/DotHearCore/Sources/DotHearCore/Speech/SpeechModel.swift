import FluidAudio
import Foundation

/// The speech models the person can choose between. Both are Parakeet, run on this Mac
/// only, and understand the same 25 European languages.
public enum SpeechModel: String, Sendable, CaseIterable, Identifiable {
    /// The best one, and the default. On a seven minute reading on 2026-11-17 it got
    /// PHP, REST API and WooCommerce right where `standard` did not, at the same speed.
    case ultra
    case standard

    public static let key = "speechModel"

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .ultra: "Parakeet Ultra"
        case .standard: "Parakeet v3"
        }
    }

    public var about: String {
        switch self {
        case .ultra: "The most accurate. Better with product names and technical words."
        case .standard: "A smaller download. A little less accurate with unusual words."
        }
    }

    /// Size on disk, measured 2026-11-17.
    public var approximateBytes: Int {
        switch self {
        case .ultra: 632_000_000
        case .standard: 493_000_000
        }
    }

    var version: AsrModelVersion {
        switch self {
        case .ultra: .ultra
        case .standard: .v3
        }
    }

    /// The model the person chose. Until they choose, the best one, unless this Mac
    /// already holds only the other: an update must not start a download nobody asked for.
    public static func current(defaults: UserDefaults = .standard) -> SpeechModel {
        if let chosen = defaults.string(forKey: key).flatMap(SpeechModel.init) { return chosen }
        let hasBest = ModelStore(model: .ultra).isDownloaded
        return !hasBest && ModelStore(model: .standard).isDownloaded ? .standard : .ultra
    }
}
