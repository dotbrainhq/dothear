import Foundation

/// The meetings folder as the `dothear` command and an agent see it: a list, one meeting,
/// and a search. It only reads. Nothing here writes to a meeting or opens a connection.
public struct MeetingReader: Sendable {
    /// One row of the list.
    public struct Listed: Sendable, Encodable, Equatable {
        /// The file name without `.md`. This is what `meeting(named:)` takes.
        public var id: String
        public var title: String
        /// Local time with its offset: `2026-11-16T10:02:14+06:00`.
        public var started: String
        public var duration: String
        public var source: String?
        /// The other people invited to the meeting's calendar event. Left out when none.
        public var attendees: [String]?
        public var hasSummary: Bool
        public var lines: Int
    }

    public struct Listing: Sendable, Encodable, Equatable {
        /// So "yesterday" can be worked out without guessing the Mac's time zone.
        public var today: String
        public var meetings: [Listed]
    }

    /// One meeting in full.
    public struct Page: Sendable, Encodable, Equatable {
        public struct Action: Sendable, Encodable, Equatable {
            public var text: String
            public var owner: String?
            public var done: Bool
        }

        public var id: String
        public var title: String
        public var started: String
        public var duration: String
        public var source: String?
        public var attendees: [String]?
        public var summary: String?
        public var summaryBy: String?
        public var actionItems: [Action]
        public var markedMoments: [String]
        /// One line per line said: `[24:02] Them: So the order form goes live Thursday.`
        public var transcript: String
    }

    /// What a search found in one meeting.
    public struct Found: Sendable, Encodable, Equatable {
        public var id: String
        public var title: String
        public var started: String
        public var inTitle: Bool
        /// The summary, when the words are in it.
        public var summary: String?
        public var actionItems: [String]
        public var lines: [String]
        /// Matching lines left out because the meeting had more than `lineLimit`.
        public var moreLines: Int
    }

    public struct Problem: Error, Equatable, CustomStringConvertible {
        public let description: String
        init(_ description: String) { self.description = description }
    }

    /// Lines shown per meeting in a search, so one long meeting cannot crowd out the rest.
    public static let lineLimit = 12

    let store: MeetingStore
    let timeZone: TimeZone

    public init(folder: URL, timeZone: TimeZone = .current) {
        store = MeetingStore(folder: folder)
        self.timeZone = timeZone
    }

    // MARK: The three jobs

    /// Every meeting, newest first.
    public func list(now: Date = .now) -> Listing {
        Listing(today: day(now), meetings: store.all().map(listed))
    }

    /// `name` is an id from the list, part of a title, or `latest`.
    public func meeting(named name: String) throws -> Page {
        let all = store.all()
        guard !all.isEmpty else { throw Problem("There are no meetings in \(store.folder.path).") }
        let wanted = name.trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { throw Problem("Which meeting? Give an id from the list, or \"latest\".") }
        if wanted.caseInsensitiveCompare("latest") == .orderedSame { return page(all[0]) }
        if let exact = all.first(where: { Self.id(of: $0.url).caseInsensitiveCompare(wanted) == .orderedSame }) {
            return page(exact)
        }
        let close = all.filter {
            Self.id(of: $0.url).range(of: wanted, options: Meeting.searchOptions) != nil
        }
        switch close.count {
        case 1: return page(close[0])
        case 0: throw Problem("No meeting is called \"\(wanted)\".")
        default:
            let names = close.prefix(8).map { Self.id(of: $0.url) }.joined(separator: "\n  ")
            throw Problem("\"\(wanted)\" fits more than one meeting:\n  \(names)")
        }
    }

    /// The meetings that hold every word of `query`, in a title, a summary, an action item
    /// or one line said. Case and accents are ignored.
    public func search(_ query: String) -> [Found] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return [] }
        func holds(_ text: String) -> Bool {
            words.allSatisfy { text.range(of: $0, options: Meeting.searchOptions) != nil }
        }
        return store.all().compactMap { saved in
            let meeting = saved.meeting
            let lines = meeting.lines.filter { holds($0.text) }
            let actions = (meeting.summary?.actions ?? []).filter { holds($0.text) }
            let summary = meeting.summary.flatMap { holds($0.text) ? $0.text : nil }
            let inTitle = holds(meeting.title)
            guard inTitle || summary != nil || !actions.isEmpty || !lines.isEmpty else { return nil }
            return Found(
                id: Self.id(of: saved.url), title: meeting.title, started: stamp(meeting.started),
                inTitle: inTitle, summary: summary, actionItems: actions.map(Self.row),
                lines: lines.prefix(Self.lineLimit).map(\.plainText),
                moreLines: max(0, lines.count - Self.lineLimit))
        }
    }

    // MARK: As text, for a terminal

    public static func text(for listing: Listing) -> String {
        guard !listing.meetings.isEmpty else { return "No meetings yet." }
        return listing.meetings.map { meeting in
            let day = meeting.started.prefix(16).replacingOccurrences(of: "T", with: " ")
            return "\(day)  \(pad(meeting.duration, to: 8))  \(meeting.id)"
        }.joined(separator: "\n")
    }

    public static func text(for page: Page) -> String {
        var parts = ["\(page.title)\n\(heading(page))"]
        if let summary = page.summary {
            parts.append("Summary\(page.summaryBy.map { " (by \($0))" } ?? "")\n\(summary)")
        }
        if !page.actionItems.isEmpty {
            let rows = page.actionItems.map { item in
                "[\(item.done ? "x" : " ")] \(item.owner.map { "\($0): " } ?? "")\(item.text)"
            }
            parts.append("Action items\n" + rows.joined(separator: "\n"))
        }
        if !page.markedMoments.isEmpty {
            parts.append("Marked moments\n" + page.markedMoments.joined(separator: "\n"))
        }
        parts.append("Transcript\n" + (page.transcript.isEmpty ? "Nothing was said." : page.transcript))
        return parts.joined(separator: "\n\n")
    }

    public static func text(for found: [Found], query: String) -> String {
        guard !found.isEmpty else { return "No meeting has \"\(query)\"." }
        return found.map { meeting in
            var rows = ["\(meeting.id)"]
            if let summary = meeting.summary { rows.append("  Summary: \(summary)") }
            rows += meeting.actionItems.map { "  Action item: \($0)" }
            rows += meeting.lines.map { "  \($0)" }
            if meeting.moreLines > 0 {
                rows.append("  and \(meeting.moreLines) more \(meeting.moreLines == 1 ? "line" : "lines")")
            }
            return rows.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }

    // MARK: Parts

    static func id(of url: URL) -> String { url.deletingPathExtension().lastPathComponent }

    private func listed(_ saved: MeetingStore.Saved) -> Listed {
        Listed(
            id: Self.id(of: saved.url), title: saved.meeting.title,
            started: stamp(saved.meeting.started), duration: Self.clock(saved.meeting.duration),
            source: saved.meeting.source,
            attendees: saved.meeting.attendees.isEmpty ? nil : saved.meeting.attendees, hasSummary: saved.meeting.summary != nil,
            lines: saved.meeting.lines.count)
    }

    private func page(_ saved: MeetingStore.Saved) -> Page {
        let meeting = saved.meeting
        return Page(
            id: Self.id(of: saved.url), title: meeting.title, started: stamp(meeting.started),
            duration: Self.clock(meeting.duration), source: meeting.source,
            attendees: meeting.attendees.isEmpty ? nil : meeting.attendees,
            summary: meeting.summary?.text, summaryBy: meeting.summary?.writer,
            actionItems: (meeting.summary?.actions ?? []).map {
                Page.Action(text: $0.text, owner: $0.owner?.rawValue, done: $0.isDone)
            },
            markedMoments: meeting.markedLines.map(\.plainText),
            transcript: Meeting.plainText(meeting.lines))
    }

    private static func row(_ item: ActionItem) -> String {
        "\(item.owner.map { "\($0.rawValue): " } ?? "")\(item.text)"
    }

    private static func heading(_ page: Page) -> String {
        let day = page.started.prefix(16).replacingOccurrences(of: "T", with: " ")
        return [String(day), page.duration, page.source].compactMap { $0 }.joined(separator: ", ")
    }

    private func stamp(_ date: Date) -> String {
        let format = ISO8601DateFormatter()
        format.timeZone = timeZone
        format.formatOptions = [.withInternetDateTime]
        return format.string(from: date)
    }

    private func day(_ date: Date) -> String { String(stamp(date).prefix(10)) }

    /// 31:04, or 1:02:09 past the hour.
    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let (hours, minutes, tail) = (total / 3600, total % 3600 / 60, String(format: "%02d", total % 60))
        return hours > 0 ? "\(hours):\(String(format: "%02d", minutes)):\(tail)" : "\(minutes):\(tail)"
    }

    private static func pad(_ text: String, to width: Int) -> String {
        text.padding(toLength: max(width, text.count), withPad: " ", startingAt: 0)
    }
}
