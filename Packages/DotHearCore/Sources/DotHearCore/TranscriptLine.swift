import Foundation

/// Who said a line. The mic is always "Me"; the Mac's sound output is always "Them".
public enum Speaker: String, Sendable, Codable, CaseIterable {
    case me = "Me"
    case them = "Them"
}

/// One line of a transcript.
public struct TranscriptLine: Sendable, Codable, Equatable, Identifiable {
    public let id: UUID
    public var speaker: Speaker
    public var text: String
    /// Seconds from the start of the meeting to the first word of the line.
    public var start: TimeInterval
    /// False while the speaker is still talking and the text may change.
    public var isFinal: Bool

    public init(
        id: UUID = UUID(), speaker: Speaker, text: String, start: TimeInterval, isFinal: Bool
    ) {
        self.id = id
        self.speaker = speaker
        self.text = text
        self.start = start
        self.isFinal = isFinal
    }

    /// The start time as shown in a transcript: 4:07, or 1:02:09 past the hour.
    public var timestamp: String {
        let total = max(0, Int(start))
        let (hours, minutes, seconds) = (total / 3600, total % 3600 / 60, total % 60)
        let tail = String(format: "%02d", seconds)
        guard hours > 0 else { return "\(minutes):\(tail)" }
        return "\(hours):\(String(format: "%02d", minutes)):\(tail)"
    }
}
