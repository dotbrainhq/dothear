import Foundation

/// Tells a Me line that is only the speakers being heard by the microphone.
///
/// Both sides go through the same speech model, so an echo comes back as the same words at
/// the same time. Someone repeating a sentence later, or talking over the call with words
/// of their own, is kept.
enum Echo {
    /// How far apart the two clocks can be, in seconds. Each side counts its own samples.
    static let slack: TimeInterval = 3
    /// The share of a Me line's words that must be in what Them said at that moment.
    static let share = 0.75

    /// - Returns: The Them line `mine` repeats, or nil when it is the person's own words.
    static func source(of mine: TranscriptLine, in lines: [TranscriptLine]) -> TranscriptLine.ID? {
        let said = words(mine.text)
        guard !said.isEmpty else { return nil }
        let nearby = lines.filter {
            $0.speaker == .them && $0.start - slack <= mine.start + mine.length
                && mine.start <= $0.start + $0.length + slack
        }
        guard let last = nearby.last else { return nil }
        let same = shared(said, nearby.flatMap { words($0.text) })
        // A word or two can match by chance ("Okay", "Thank you"), so all of it must.
        let needed = said.count < 4 ? Double(said.count) : (Double(said.count) * share).rounded(.up)
        return Double(same) >= needed ? last.id : nil
    }

    /// Lowercase words without punctuation. A text with no spaces (Japanese) goes by character.
    static func words(_ text: String) -> [String] {
        let parts = text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard parts.count == 1, let only = parts.first, only.count > 6 else { return parts }
        return only.map(String.init)
    }

    /// How many words the two share in the same order.
    static func shared(_ a: [String], _ b: [String]) -> Int {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        var row = [Int](repeating: 0, count: b.count + 1)
        for word in a {
            var diagonal = 0
            for (index, other) in b.enumerated() {
                let above = row[index + 1]
                row[index + 1] = word == other ? diagonal + 1 : max(above, row[index])
                diagonal = above
            }
        }
        return row[b.count]
    }
}
