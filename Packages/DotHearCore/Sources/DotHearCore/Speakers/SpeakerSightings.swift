import Foundation

/// Answers who the meeting app showed as speaking during a stretch of time.
public protocol SpeakerNames: Sendable {
    /// The name to put on a line heard between the two moments, or nil when it is not clear.
    func name(from start: Date, to end: Date) -> String?
}

/// What the meeting app showed, looked at a few times a second: who it marked as speaking.
///
/// The app keeps its mark on the last person who spoke, through silence too. So a sighting alone
/// names nobody. The audio decides when someone spoke, and the sightings say who it was then.
public final class SpeakerSightings: SpeakerNames, @unchecked Sendable {
    public struct Settings: Sendable {
        /// The share of a line's sightings one name needs before the line gets that name.
        public var share = 0.6
        /// A line with fewer looks than this stays unnamed.
        public var fewest = 2
        /// How long sightings are kept.
        public var keep: TimeInterval = 120
        public init() {}
    }

    private struct Sighting {
        let at: Date
        /// Nil when the app marked nobody, or more than one person.
        let name: String?
    }

    private let settings: Settings
    private let lock = NSLock()
    private var sightings: [Sighting] = []

    public init(settings: Settings = .init()) {
        self.settings = settings
    }

    /// Records one look at the meeting app.
    public func saw(_ name: String?, at moment: Date = Date()) {
        lock.withLock {
            sightings.append(Sighting(at: moment, name: name))
            let oldest = moment.addingTimeInterval(-settings.keep)
            if let first = sightings.first, first.at < oldest {
                sightings.removeAll { $0.at < oldest }
            }
        }
    }

    /// Whether the meeting app showed a call at any look since `moment`.
    public func sawCall(since moment: Date) -> Bool {
        lock.withLock { sightings.last.map { $0.at >= moment } ?? false }
    }

    public func name(from start: Date, to end: Date) -> String? {
        let during = lock.withLock { sightings.filter { $0.at >= start && $0.at <= end } }
        guard during.count >= settings.fewest else { return nil }
        var counts: [String: Int] = [:]
        for sighting in during { if let name = sighting.name { counts[name, default: 0] += 1 } }
        guard let (name, count) = counts.max(by: { $0.value < $1.value }),
            Double(count) / Double(during.count) >= settings.share
        else { return nil }
        return name
    }
}
