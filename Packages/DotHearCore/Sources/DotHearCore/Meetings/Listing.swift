import Foundation

/// What a row in a list of meetings says about one of them.
extension Meeting {
    /// True while the meeting still has the name it was given when it started.
    public var isUntitled: Bool { title == Self.defaultTitle(source: source) }

    /// The others on the call who were heard, whoever said most first.
    public var people: [String] {
        var said: [String: Int] = [:]
        for name in lines.compactMap(\.name) { said[name, default: 0] += 1 }
        let heard = names
        return heard.enumerated()
            .sorted { (said[$0.element] ?? 0, -$0.offset) > (said[$1.element] ?? 0, -$1.offset) }
            .map(\.element)
    }

    /// Who was on the call in a few words: "Priya, Tom and 3 more". Nil when no name
    /// was heard.
    public var who: String? {
        let people = people
        guard let first = people.first else { return nil }
        guard people.count > 1 else { return first }
        let short = Self.shortNames(people)
        guard short.count > 3 else { return Guests.all(short) }
        return "\(short[0]), \(short[1]) and \(short.count - 2) more"
    }

    /// The meeting's title. While it has none of its own, that is the name carried from
    /// a call with the same people, then what the summary says it was about, and before
    /// there is a summary, who was on it: five rows that all say "Slack call" tell nobody
    /// which call was which.
    public var listedTitle: String {
        isUntitled ? carried ?? topic ?? who ?? title : title
    }

    /// True when enough others were heard for this to be a call that comes back. A call
    /// with one other person is about something different each time, so its name stays
    /// its own.
    public var canCarry: Bool { people.count >= 2 }

    /// True when mostly the same people were on both calls. One person missing from a
    /// weekly call is still that call.
    public func isSameCall(as other: Meeting) -> Bool {
        let mine = Set(people)
        let theirs = Set(other.people)
        guard mine.count >= 2, theirs.count >= 2 else { return false }
        return Double(mine.intersection(theirs).count) / Double(mine.union(theirs).count) >= 0.6
    }

    /// The name this meeting takes from the others: the newest one named before it, or
    /// when none was, the first one named after it. Nil when it has a title of its own
    /// or no call with the same people carries a name.
    public func carriedName(from meetings: [Meeting]) -> String? {
        guard isUntitled else { return nil }
        let named = meetings.filter { $0.carries && !$0.isUntitled && $0.isSameCall(as: self) }
            .sorted { $0.started < $1.started }
        return (named.last { $0.started <= started } ?? named.first)?.title
    }

    /// Which of `count` colors the meeting's row takes. The same people always get the
    /// same one, so a call that comes back every week is found by its color. Nil when
    /// no name was heard.
    public func tint(of count: Int) -> Int? {
        let people = people
        guard count > 0, !people.isEmpty else { return nil }
        // Not `Hasher`: that one changes on every launch, and the color must not.
        var hash: UInt64 = 5381
        for byte in people.sorted().joined(separator: "\n").utf8 { hash = hash &* 33 &+ UInt64(byte) }
        return Int(hash % UInt64(count))
    }

    /// True while a row would be clearer with a topic and a writer could give one: no
    /// title of its own, no topic yet, and long enough to be about something.
    public var wantsTopic: Bool {
        isUntitled && topic == nil && duration >= 60 && opening != nil
    }

    public func with(topic: String) -> Meeting {
        var meeting = self
        meeting.topic = topic
        return meeting
    }

    /// How the meeting starts: its first line with a few words in it. Nil when nothing
    /// that long was said.
    public var opening: String? {
        lines.first { $0.isFinal && $0.text.split(separator: " ").count >= 4 }?.text
    }

    /// First names, or whole names when two people share a first name.
    private static func shortNames(_ names: [String]) -> [String] {
        let first = names.map { String($0.split(separator: " ").first ?? Substring($0)) }
        return Set(first).count == names.count ? first : names
    }
}
