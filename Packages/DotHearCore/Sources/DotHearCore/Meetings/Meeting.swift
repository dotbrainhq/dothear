import Foundation

/// One meeting: what was said, by whom, when, and which moments the person marked.
public struct Meeting: Sendable, Equatable {
    public var title: String
    public var started: Date
    /// Seconds from start to stop.
    public var duration: TimeInterval
    /// The call app that held the microphone when the meeting started, when dotHear knows it.
    public var source: String?
    public private(set) var lines: [TranscriptLine]
    public private(set) var marked: Set<TranscriptLine.ID>
    /// Nil until a writer has been asked for one.
    public var summary: MeetingSummary?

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
    public mutating func hear(_ line: TranscriptLine) {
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

    private mutating func place(_ line: TranscriptLine) {
        if let index = lines.lastIndex(where: { $0.id == line.id }) {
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

    /// Puts the lines in the order they were said. The two speakers arrive on their own
    /// clocks, so a long line can land after a short one that started later.
    public mutating func settle() {
        lines.sort { $0.start < $1.start }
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
    public var plainText: String { "[\(timestamp)] \(label): \(text)" }
}
