import Foundation

/// The names and terms the speech model tends to get wrong, kept by the person in a plain
/// text file, one to a line. After each sentence is written down, a second small model
/// listens for these and puts the right spelling in.
public enum WordList {
    public static let fileName = "Words.txt"

    /// More than this slows the check and starts to change words that were heard right.
    public static let limit = 200

    public static let starter = """
        # Words dotHear should know. One word or name on each line.
        # Add names, products and terms it keeps getting wrong, spelled the way you want them.
        # Lines that start with # are ignored. Changes count from the next meeting.

        """

    /// The words in the file's text: no notes, no blanks, nothing twice, nothing under three letters.
    public static func words(in text: String) -> [String] {
        var seen = Set<String>()
        var words: [String] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let word = line.trimmingCharacters(in: .whitespaces)
            guard word.count >= 3, !word.hasPrefix("#"), seen.insert(word.lowercased()).inserted
            else { continue }
            words.append(word)
            if words.count == limit { break }
        }
        return words
    }
}
