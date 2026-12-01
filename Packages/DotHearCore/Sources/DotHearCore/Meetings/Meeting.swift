import Foundation

/// One meeting: what was said, by whom, when, and which moments the person marked.
public struct Meeting: Sendable, Equatable {
    public var title: String
    public var started: Date
    /// Seconds from start to stop.
    public var duration: TimeInterval
    /// The call app that held the microphone when the meeting started, when dotHear knows it.
    public var source: String?
    /// The other people invited to the calendar event the meeting started in, by name.
    /// Empty when there was no event or the calendar is not shown.
    public var attendees: [String] = []
    public private(set) var lines: [TranscriptLine]
    public private(set) var marked: Set<TranscriptLine.ID>
    /// Lines the person named themselves. What they typed outlasts anything heard later.
    private var namedByHand: Set<TranscriptLine.ID> = []
    /// True when uh, um and the like are left out as lines are heard. Not saved.
    public var leavesOutFillers = false
    /// A mark on a line that was left out, waiting for the next line.
    private var markWaits = false
    /// Nil until a writer has been asked for one.
    public var summary: MeetingSummary?
    /// What the meeting was about in a few words, for a list of meetings: "Holiday
    /// order form". Nil until a writer has given one.
    public var topic: String?
    /// True when the person gave this call its name and wants calls with the same people
    /// to have it too.
    public var carries = false
    /// The name carried over from such a call, while this one has no title of its own.
    /// Worked out from the other meetings when the list is read. Not saved.
    public var carried: String?

    public init(
        title: String, started: Date, duration: TimeInterval = 0, source: String? = nil,
        lines: [TranscriptLine] = [], marked: Set<TranscriptLine.ID> = []
    ) {
        self.title = title
        self.started = started
        self.duration = duration
        self.source = source
        self.lines = lines
        self.marked = marked.intersection(lines.map(\.id))
    }

    /// The name a meeting gets until the person gives it one.
    public static func defaultTitle(source: String?) -> String {
        source.map { "\($0) call" } ?? "Meeting"
    }

    // MARK: While listening

    /// Takes a line from the listener. A line that was heard before is replaced, so a
    /// partial grows in place and then settles. A new line goes where its start time puts
    /// it: the two speakers are transcribed side by side, so they can arrive out of order.
    ///
    /// On speakers the microphone hears the call too, so what Them said comes back as a Me
    /// line. That line is left out, whichever of the two arrives first.
    ///
    /// A line that is only a laugh is left out: it is as often a cough the speech model
    /// took for one, and no words were said either way. So is a line the model made up from
    /// a language it does not know, which the caller tells with `UnknownSpeech`.
    public mutating func hear(_ line: TranscriptLine, isUnknownSpeech: Bool = false) {
        var line = line
        if isUnknownSpeech || Laughter.isAll(line.text) { return leaveOut(line.id) }
        if leavesOutFillers {
            let earlier = lines.last { $0.id != line.id && $0.start <= line.start }
            let sample = (lines.suffix(6).filter { $0.id != line.id }.map(\.text) + [line.text])
                .joined(separator: " ")
            if Fillers.isEnglish(sample) {
                let asked = earlier?.text.hasSuffix("?") ?? false
                guard let kept = Fillers.clean(line.text, afterQuestion: asked) else {
                    return leaveOut(line.id)
                }
                line.text = kept
            }
        }
        if line.speaker == .me, let source = Echo.source(of: line, in: lines) {
            drop(line.id, markInstead: source)
            return
        }
        place(line)
        guard line.speaker == .them else { return }
        for mine in lines where mine.speaker == .me {
            if let source = Echo.source(of: mine, in: lines) { drop(mine.id, markInstead: source) }
        }
    }

    /// A mark on an echo moves to the line it repeated, so a marked moment is never lost.
    private mutating func drop(_ id: TranscriptLine.ID, markInstead source: TranscriptLine.ID) {
        lines.removeAll { $0.id == id }
        if marked.remove(id) != nil { marked.insert(source) }
    }

    /// A line that held only sounds is not kept. A mark on it moves to the next line.
    private mutating func leaveOut(_ id: TranscriptLine.ID) {
        lines.removeAll { $0.id == id }
        if marked.remove(id) != nil { markWaits = true }
    }

    private mutating func place(_ line: TranscriptLine) {
        if markWaits, !lines.contains(where: { $0.id == line.id }) {
            marked.insert(line.id)
            markWaits = false
        }
        if let index = lines.lastIndex(where: { $0.id == line.id }) {
            var line = line
            if namedByHand.contains(line.id) { line.name = lines[index].name }
            lines[index] = line
        } else {
            let after = lines.lastIndex { $0.start <= line.start }
            lines.insert(line, at: after.map { $0 + 1 } ?? 0)
        }
    }

    /// Marks the line being said right now, or the last one said.
    /// - Returns: The marked line, or nil when nothing has been said yet.
    @discardableResult
    public mutating func markLatest() -> TranscriptLine? {
        guard let latest = lines.max(by: { $0.start < $1.start }) else { return nil }
        marked.insert(latest.id)
        return latest
    }

    public mutating func setMarked(_ isMarked: Bool, line id: TranscriptLine.ID) {
        guard lines.contains(where: { $0.id == id }) else { return }
        if isMarked { marked.insert(id) } else { marked.remove(id) }
    }

    // MARK: Naming by hand

    /// The names on the other side's lines, in the order they were first heard.
    public var names: [String] {
        var seen: Set<String> = []
        return lines.compactMap(\.name).filter { seen.insert($0).inserted }
    }

    /// The people invited whose name is on no line yet: more names to offer for a line.
    public var invitedUnheard: [String] {
        let heard = Set(names)
        return attendees.filter { !heard.contains($0) }
    }

    /// How many of the other side's lines have no name, leaving out `id`.
    public func unnamedLines(besides id: TranscriptLine.ID) -> Int {
        lines.count { $0.speaker == .them && $0.name == nil && $0.id != id }
    }

    /// Puts a name on one of the other side's lines, or takes it off with nil. A name that
    /// is empty, or is Me or Them, takes it off too.
    /// - Parameter andUnnamed: Also names every line of theirs that has no name yet.
    public mutating func setName(
        _ name: String?, line id: TranscriptLine.ID, andUnnamed: Bool = false
    ) {
        let name = name.flatMap(TranscriptLine.name(from:))
        for index in lines.indices where lines[index].speaker == .them {
            let line = lines[index]
            guard line.id == id || (andUnnamed && name != nil && line.name == nil) else { continue }
            lines[index].name = name
            namedByHand.insert(line.id)
        }
    }

    /// Puts the lines in the order they were said. The two speakers arrive on their own
    /// clocks, so a long line can land after a short one that started later.
    public mutating func settle() {
        lines.sort { $0.start < $1.start }
        if markWaits, let last = lines.last { marked.insert(last.id) }
        markWaits = false
    }

    // MARK: Reading

    public var markedLines: [TranscriptLine] {
        lines.filter { marked.contains($0.id) }
    }

    /// The lines whose text holds `query`, ignoring case and accents. All lines when it is empty.
    public func lines(matching query: String) -> [TranscriptLine] {
        let wanted = query.trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return lines }
        return lines.filter { $0.text.range(of: wanted, options: Self.searchOptions) != nil }
    }

    /// The lines that started in the last `seconds` before `now` (seconds into the meeting).
    public func lines(inLast seconds: TimeInterval, before now: TimeInterval) -> [TranscriptLine] {
        lines.filter { $0.start >= now - seconds && $0.start <= now }
    }

    /// Lines as plain text for the clipboard: `[24:02] Them: So the order form goes live.`
    public static func plainText(_ lines: [TranscriptLine]) -> String {
        lines.map(\.plainText).joined(separator: "\n")
    }

    public static let searchOptions: String.CompareOptions = [
        .caseInsensitive, .diacriticInsensitive,
    ]
}

extension TranscriptLine {
    /// A name as it can be kept: on one line, without the `*` and `:` the saved file puts
    /// around it. Nil when nothing is left, or when it is Me or Them.
    public static func name(from typed: String) -> String? {
        let clean = typed.split(whereSeparator: \.isNewline).joined(separator: " ")
            .replacing("*", with: "").replacing(":", with: "")
            .trimmingCharacters(in: .whitespaces)
        return clean.isEmpty || Speaker(rawValue: clean) != nil ? nil : clean
    }

    public var plainText: String { "[\(timestamp)] \(label): \(text)" }
}
