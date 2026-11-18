import os

/// The loudest moment since the last look, for the three level frames in the menu bar.
public final class LevelMeter: Sendable {
    private let peak = OSAllocatedUnfairLock(initialState: Float(0))

    public init() {}

    public func heard(_ samples: [Float]) {
        let level = Dictation.level(of: samples)
        peak.withLock { $0 = max($0, level) }
    }

    /// The peak since the last call. The next stretch starts from silence.
    public func take() -> Float {
        peak.withLock { peak in
            defer { peak = 0 }
            return peak
        }
    }

    /// Which frame shows a level: 1 when nobody speaks, 2 for a voice, 3 for a loud one.
    public static func frame(for level: Float) -> Int {
        level < 0.08 ? 1 : level < 0.35 ? 2 : 3
    }
}
