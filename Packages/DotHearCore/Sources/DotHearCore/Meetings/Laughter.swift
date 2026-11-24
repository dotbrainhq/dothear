import Foundation

/// Tells a line that is only a laugh: "Hehehe", "Ha ha ha".
///
/// A speech model writes a cough, a breath or a chair as a laugh. Either way no words were
/// said, so the line is not kept.
public enum Laughter {
    /// True when the text is ha or he, two times or more, and nothing else.
    public static func isAll(_ text: String) -> Bool {
        guard !text.contains(where: { $0.isNumber }) else { return false }
        var letters = Array(text.lowercased().filter(\.isLetter))[...]
        // "Ahaha" starts on the vowel.
        if let first = letters.first, "ae".contains(first), letters.dropFirst().first == "h" {
            letters = letters.dropFirst()
        }
        var laughs = 0
        while letters.first == "h" {
            letters = letters.dropFirst()
            guard let vowel = letters.first, "ae".contains(vowel) else { return false }
            letters = letters.drop { $0 == vowel }
            // "Heh heh": an h that closes the sound, not one that opens the next.
            if letters.first == "h", !(letters.dropFirst().first.map { "ae".contains($0) } ?? false) {
                letters = letters.dropFirst()
            }
            laughs += 1
        }
        return letters.isEmpty && laughs >= 2
    }
}
