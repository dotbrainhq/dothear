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
    /// The person's name when the meeting app showed who was speaking. Nil means not known.
    public var name: String?
    public var text: String
    /// Seconds from the start of the meeting to the first word of the line.
    public var start: TimeInterval
    /// False while the speaker is still talking and the text may change.
    public var isFinal: Bool
    /// Seconds of sound behind the line while it is being heard. Not saved with the meeting.
    public var length: TimeInterval = 0
    /// How sure the speech model was of the text, 0 to 1. Nil when it gave no score. Not
    /// saved with the meeting.
    public var confidence: Float?

    private enum CodingKeys: String, CodingKey {
        case id, speaker, name, text, start, isFinal
    }

    public init(
        id: UUID = UUID(), speaker: Speaker, name: String? = nil, text: String,
        start: TimeInterval, isFinal: Bool, length: TimeInterval = 0, confidence: Float? = nil
    ) {
        self.id = id
        self.speaker = speaker
        self.name = name
        self.text = text
        self.start = start
        self.isFinal = isFinal
        self.length = length
        self.confidence = confidence
    }

    /// Who to show for this line: the person's name when known, else Me or Them.
    public var label: String { name ?? speaker.rawValue }

    /// The start time as shown in a transcript: 4:07, or 1:02:09 past the hour.
    public var timestamp: String {
        let total = max(0, Int(start))
        let (hours, minutes, seconds) = (total / 3600, total % 3600 / 60, total % 60)
        let tail = String(format: "%02d", seconds)
        guard hours > 0 else { return "\(minutes):\(tail)" }
        return "\(hours):\(String(format: "%02d", minutes)):\(tail)"
    }
}
