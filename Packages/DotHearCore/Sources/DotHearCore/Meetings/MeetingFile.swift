import Foundation

/// A meeting as the plain Markdown file it is saved in.
///
/// ```
/// ---
/// title: "Weekly sync"
/// started: 2026-11-17T10:02:14+06:00
/// duration: 31:04
/// source: "Zoom"
/// ---
///
/// # Weekly sync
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
        text += "---\n\n# \(oneLine(meeting.title))\n"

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
        for row in rows[(close + 1)...] {
            if row.hasPrefix("## ") {
                section = String(row.dropFirst(3))
            } else if section == "Marked moments", row.hasPrefix("- ") {
                moments.insert(String(row.dropFirst(2)))
            } else if section == "Transcript", let line = line(from: row) {
                lines.append(line)
            }
        }
        let marked = lines.filter { moments.contains(self.row($0)) }.map(\.id)
        return Meeting(
            title: title, started: started, duration: duration,
            source: fields["source"].map(unquoted), lines: lines, marked: Set(marked))
    }

    // MARK: Rows

    private static func row(_ line: TranscriptLine) -> String {
        "[\(line.timestamp)] **\(line.speaker.rawValue):** \(oneLine(line.text))"
    }

    private static func line(from row: String) -> TranscriptLine? {
        guard let match = row.wholeMatch(of: /\[([0-9:]+)\] \*\*(Me|Them):\*\* (.*)/),
            let start = seconds(String(match.1)),
            let speaker = Speaker(rawValue: String(match.2))
        else { return nil }
        return TranscriptLine(speaker: speaker, text: String(match.3), start: start, isFinal: true)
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
