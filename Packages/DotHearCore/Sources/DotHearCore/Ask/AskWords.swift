import Foundation

/// The words of a question or a line that carry meaning, cut down so "prices" finds "price".
enum AskWords {
    static func stems(in text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
            .filter { !common.contains($0) && ($0.count > 2 || $0.contains(where: \.isNumber)) }
            .map(stem)
    }

    static func stem(_ word: String) -> String {
        var stem = word
        if word.count >= 6, word.hasSuffix("ing") {
            stem = String(word.dropLast(3))
        } else if word.count >= 5, word.hasSuffix("ies") {
            stem = String(word.dropLast(3)) + "y"
        } else if word.count >= 5, word.hasSuffix("ed") {
            stem = String(word.dropLast(2))
        } else if word.count >= 5, ["sses", "ches", "shes", "xes", "zes"].contains(where: word.hasSuffix) {
            stem = String(word.dropLast(2))
        } else if word.count >= 4, word.hasSuffix("s"), !word.hasSuffix("ss") {
            stem = String(word.dropLast())
        }
        // "price", "prices" and "pricing" meet at "pric".
        if stem.count >= 4, stem.hasSuffix("e") { stem.removeLast() }
        return stem
    }

    /// Words in nearly every question and every meeting. They pick nothing.
    static let common: Set<String> = [
        "the", "and", "for", "are", "was", "were", "has", "have", "had", "did", "does", "not", "but",
        "you", "your", "our", "we", "they", "them", "their", "she", "her", "his", "him", "its",
        "what", "when", "where", "who", "whom", "which", "why", "how", "that", "this", "these",
        "those", "there", "here", "with", "from", "about", "into", "over", "then", "than", "also",
        "any", "all", "can", "could", "would", "should", "will", "shall", "may", "might", "must",
        "been", "being", "say", "said", "says", "tell", "told", "talk", "talked", "get", "got",
        "meeting", "meetings", "call", "calls", "still", "just", "some", "more", "most", "much",
        "many", "one", "two", "out", "now", "last", "latest", "recent", "today", "yesterday",
        "week", "month", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday",
        "sunday", "anything", "something", "thing", "things", "know", "want", "need", "please",
        "me", "my", "mine", "am", "is", "be", "do", "of", "to", "in", "on", "at", "it", "or", "an",
        "as", "by", "if", "so", "up", "us", "no",
    ]
}

/// The days a question names: "yesterday", "on Monday", "last week", "my last three meetings".
struct AskDates: Sendable {
    var calendar: Calendar = .current

    func wanted(in question: String, now: Date, newestFirst: [MeetingStore.Saved]) -> Set<URL> {
        let text = question.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let words = text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        func has(_ phrase: String) -> Bool { text.contains(phrase) }
        let today = calendar.startOfDay(for: now)
        func day(_ back: Int) -> Date { calendar.date(byAdding: .day, value: -back, to: today)! }
        var spans: [Range<Date>] = []

        if words.contains("today") { spans.append(today..<day(-1)) }
        if words.contains("yesterday") { spans.append(day(1)..<today) }
        if let week = calendar.dateInterval(of: .weekOfYear, for: now) {
            if has("this week") { spans.append(week.start..<week.end) }
            if has("last week") {
                spans.append(calendar.date(byAdding: .day, value: -7, to: week.start)!..<week.start)
            }
        }
        if has("this month"), let month = calendar.dateInterval(of: .month, for: now) {
            spans.append(month.start..<month.end)
        }
        // "on Monday" is the newest Monday that is not in the future.
        for (index, name) in Self.weekdays.enumerated() where words.contains(name) {
            let back = (calendar.component(.weekday, from: today) - (index + 1) + 7) % 7
            spans.append(day(back)..<day(back - 1))
        }

        var urls = Set(
            newestFirst.filter { saved in spans.contains { $0.contains(saved.meeting.started) } }
                .map(\.url))
        if let count = Self.lastCount(in: words) {
            urls.formUnion(newestFirst.prefix(count).map(\.url))
        }
        return urls
    }

    static let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
    static let counts = ["two": 2, "three": 3, "four": 4, "five": 5, "six": 6]

    /// "my last meeting" is 1, "the last three meetings" is 3. Nil when neither is said.
    static func lastCount(in words: [String]) -> Int? {
        for (index, word) in words.enumerated() where ["last", "latest", "recent", "previous"].contains(word) {
            let next = words.dropFirst(index + 1).prefix(2)
            guard next.contains(where: { $0 == "meeting" || $0 == "meetings" || $0 == "call" || $0 == "calls" })
            else { continue }
            if let first = next.first, let count = counts[first] ?? Int(first) { return min(max(count, 1), 6) }
            return 1
        }
        return nil
    }
}
