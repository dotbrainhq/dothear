import Foundation

/// The last dictation, kept so it can be copied again when the paste went to the wrong
/// place. It lives in memory only: never in a file, and gone when dotHear quits.
public struct LastDictation: Equatable, Sendable {
    /// What was pasted: the skill's version when a skill wrote it.
    public let text: String
    /// The skill that wrote it, or nil when the exact words were pasted.
    public let skill: String?
    public let at: Date

    public init(text: String, skill: String? = nil, at: Date = .now) {
        self.text = text
        self.skill = skill
        self.at = at
    }

    /// The line under the words: "Last dictation, 2 min ago, with Email".
    public func caption(now: Date = .now) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(at) / 60))
        let when =
            switch minutes {
            case 0: "just now"
            case 1..<60: "\(minutes) min ago"
            default: "\(minutes / 60) hr ago"
            }
        return "Last dictation, \(when)" + (skill.map { ", with \($0)" } ?? "")
    }
}
