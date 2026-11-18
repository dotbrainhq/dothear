import Foundation

/// The people invited to a calendar event, as dotHear keeps them: names only.
public enum Guests {
    /// A name as it can sit in the file's `attendees:` row: on one line, with no comma,
    /// because a comma is what parts one name from the next. Nil when nothing is left, or
    /// when the calendar only knows an email address.
    public static func name(from raw: String?) -> String? {
        guard let raw else { return nil }
        let clean = raw.split(whereSeparator: \.isNewline).joined(separator: " ")
            .replacing(",", with: " ")
            .split(separator: " ").joined(separator: " ")
        // The same cleaning a name on a line gets, so an invited name can be put on one.
        return clean.contains("@") ? nil : TranscriptLine.name(from: clean)
    }

    /// The file's row: `Dana Okafor, Priya Raman`.
    public static func row(_ names: [String]) -> String {
        names.compactMap(name(from:)).joined(separator: ", ")
    }

    public static func names(inRow row: String) -> [String] {
        var seen: Set<String> = []
        return row.split(separator: ",").compactMap { name(from: String($0)) }
            .filter { seen.insert($0).inserted }
    }

    /// Everyone, as a sentence part: "Dana Okafor, Priya Raman and Luis Ortega".
    public static func all(_ names: [String]) -> String {
        switch names.count {
        case 0: ""
        case 1: names[0]
        default: names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        }
    }

    /// What the meeting page shows before it is unfolded: everyone up to three, and two
    /// names with a count after that.
    /// - Returns: The names to write out, and how many are folded away.
    public static func folded(_ names: [String]) -> (shown: String, others: Int) {
        guard names.count > 3 else { return (all(names), 0) }
        return (names.prefix(2).joined(separator: ", "), names.count - 2)
    }

    /// "with Dana Okafor and 2 others", for a line about an event. `unnamed` are guests the
    /// calendar knows only by address: counted, never written out.
    public static func with(_ names: [String], unnamed: Int = 0) -> String? {
        let count = names.count + unnamed
        guard let first = names.first else {
            return count == 0 ? nil : "with \(count) \(count == 1 ? "guest" : "guests")"
        }
        switch count {
        case 1: return "with \(first)"
        case 2 where names.count == 2: return "with \(first) and \(names[1])"
        default: return "with \(first) and \(count - 1) \(count == 2 ? "other" : "others")"
        }
    }
}
