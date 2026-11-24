import Foundation

/// A meeting as the plain Markdown file it is saved in.
///
/// ```
/// ---
/// title: "Weekly sync"
/// started: 2026-11-17T10:02:14+06:00
/// duration: 31:04
/// source: "Zoom"
/// attendees: "Dana Okafor, Priya Raman"
/// topic: "Flour supplier pricing"
/// summary_by: "The local model"
/// summary_template: "Supplier call"
/// ---
///
/// # Weekly sync
///
/// ## Summary
///
/// The order form goes live on Thursday.
///
/// ## Action items
///
/// - [ ] **Me:** Finish the pickup slots by Wednesday noon
///
/// ## Marked moments
///
/// - [24:21] **Me:** After the cutoff we offer store credit.
///
/// ## Transcript
///
/// [24:02] **Them:** So the order form goes live Thursday.
/// ```
///
/// One line of the file per line said, so it reads well in any editor and an agent
/// can search it with plain text tools.
public enum MeetingFile {
    public static func markdown(for meeting: Meeting) -> String {
        var meeting = meeting
        meeting.settle()

        var text = "---\n"
        text += "title: \(quoted(meeting.title))\n"
        text += "started: \(stamp(meeting.started))\n"
        text += "duration: \(clock(meeting.duration))\n"
        if let source = meeting.source { text += "source: \(quoted(source))\n" }
        let attendees = Guests.row(meeting.attendees)
        if !attendees.isEmpty { text += "attendees: \(quoted(attendees))\n" }
        if let topic = meeting.topic { text += "topic: \(quoted(topic))\n" }
        if meeting.carries { text += "carries: true\n" }
        if let summary = meeting.summary {
            text += "summary_by: \(quoted(summary.writer))\n"
            // Only there when the transcript left this Mac to be summarized.
            if let company = summary.sentTo { text += "summary_sent_to: \(quoted(company))\n" }
            if let template = summary.template { text += "summary_template: \(quoted(template))\n" }
        }
        text += "---\n\n# \(oneLine(meeting.title))\n"

        if let summary = meeting.summary {
            // A summary written from a template has parts; they go in as smaller headings,
            // so this file's own sections stay the only `## ` rows.
            text += "\n## Summary\n\n\(SummaryText.normalized(summary.text))\n"
            if !summary.actions.isEmpty {
                text += "\n## Action items\n\n"
                text += summary.actions.map(row).joined(separator: "\n") + "\n"
            }
        }

        let moments = meeting.markedLines
        if !moments.isEmpty {
            text += "\n## Marked moments\n\n"
            text += moments.map { "- \(row($0))" }.joined(separator: "\n") + "\n"
        }
        text += "\n## Transcript\n"
        for line in meeting.lines { text += "\n\(row(line))\n" }
        return text
    }

    /// Reads a file dotHear wrote. Nil for any other Markdown file.
    public static func meeting(from text: String) -> Meeting? {
        let rows = text.components(separatedBy: .newlines)
        guard rows.first == "---", let close = rows.dropFirst().firstIndex(of: "---") else {
            return nil
        }
        var fields: [String: String] = [:]
        for row in rows[1..<close] {
            guard let colon = row.firstIndex(of: ":") else { continue }
            fields[String(row[..<colon])] = String(row[row.index(after: colon)...])
                .trimmingCharacters(in: .whitespaces)
        }
        guard let title = fields["title"].map(unquoted),
            let started = fields["started"].flatMap(date),
            let duration = fields["duration"].flatMap(seconds)
        else { return nil }

        var lines: [TranscriptLine] = []
        var moments: Set<String> = []
        var section = ""
        var summary: [String] = []
        var actions: [ActionItem] = []
        for row in rows[(close + 1)...] {
            if row.hasPrefix("## ") {
                section = String(row.dropFirst(3))
            } else if section == "Summary" {
                summary.append(row)
            } else if section == "Action items", let action = action(from: row) {
                actions.append(action)
            } else if section == "Marked moments", row.hasPrefix("- ") {
                moments.insert(String(row.dropFirst(2)))
            } else if section == "Transcript", let line = line(from: row) {
                lines.append(line)
            }
        }
        let marked = lines.filter { moments.contains(self.row($0)) }.map(\.id)
        var meeting = Meeting(
            title: title, started: started, duration: duration,
            source: fields["source"].map(unquoted), lines: lines, marked: Set(marked))
        meeting.attendees = fields["attendees"].map { Guests.names(inRow: unquoted($0)) } ?? []
        meeting.topic = fields["topic"].map(unquoted)
        meeting.carries = fields["carries"]?.trimmingCharacters(in: .whitespaces) == "true"
        let summaryText = SummaryText.normalized(summary.joined(separator: "\n"))
        if let writer = fields["summary_by"].map(unquoted), !summaryText.isEmpty {
            meeting.summary = MeetingSummary(
                text: summaryText, actions: actions, writer: writer,
                sentTo: fields["summary_sent_to"].map(unquoted),
                template: fields["summary_template"].map(unquoted))
        }
        return meeting
    }

    // MARK: Rows

    private static func row(_ line: TranscriptLine) -> String {
        "[\(line.timestamp)] **\(label(line)):** \(oneLine(line.text))"
    }

    /// A name goes into the file between `**` and `:**`, so it cannot hold either.
    private static func label(_ line: TranscriptLine) -> String {
        line.name.flatMap(TranscriptLine.name(from:)) ?? line.speaker.rawValue
    }

    /// Any label that is not Me or Them is the name of someone on the other side.
    private static func line(from row: String) -> TranscriptLine? {
        guard let match = row.wholeMatch(of: /\[([0-9:]+)\] \*\*([^*:]+):\*\* (.*)/),
            let start = seconds(String(match.1))
        else { return nil }
        let label = String(match.2)
        let speaker = Speaker(rawValue: label)
        return TranscriptLine(
            speaker: speaker ?? .them, name: speaker == nil ? label : nil, text: String(match.3),
            start: start, isFinal: true)
    }

    /// `- [ ] **Me:** Finish the pickup slots`, a task list any Markdown editor can tick.
    private static func row(_ action: ActionItem) -> String {
        let owner = action.who.map { "**\($0):** " } ?? ""
        return "- [\(action.isDone ? "x" : " ")] \(owner)\(oneLine(action.text))"
    }

    private static func action(from row: String) -> ActionItem? {
        guard let match = row.wholeMatch(of: /- \[( |x|X)\] (?:\*\*([^*:]+):\*\* )?(.+)/) else {
            return nil
        }
        let label = match.2.map(String.init)
        let speaker = label.flatMap(Speaker.init(rawValue:))
        return ActionItem(
            text: String(match.3), owner: speaker ?? (label == nil ? nil : .them),
            name: speaker == nil ? label : nil, isDone: match.1 != " ")
    }

    private static func oneLine(_ text: String) -> String {
        text.components(separatedBy: .newlines).joined(separator: " ")
    }

    // MARK: Values

    private static func quoted(_ value: String) -> String {
        let escaped = oneLine(value)
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    private static func unquoted(_ value: String) -> String {
        guard value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") else { return value }
        return value.dropFirst().dropLast()
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }

    /// Local time with its offset, so the file says when the meeting was where it happened.
    private static func stamp(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: .current).timeZoneSeparator(.colon))
    }

    private static func date(_ value: String) -> Date? {
        try? Date(value, strategy: Date.ISO8601FormatStyle().timeZoneSeparator(.colon))
    }

    /// 4:07, or 1:02:09 past the hour.
    static func clock(_ duration: TimeInterval) -> String {
        TranscriptLine(speaker: .me, text: "", start: duration, isFinal: true).timestamp
    }

    static func seconds(_ clock: String) -> TimeInterval? {
        let parts = clock.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
        guard (2...3).contains(parts.count), !parts.contains(nil) else { return nil }
        return TimeInterval(parts.compactMap { $0 }.reduce(0) { $0 * 60 + $1 })
    }
}
