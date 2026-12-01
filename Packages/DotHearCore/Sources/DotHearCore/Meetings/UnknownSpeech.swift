import AppKit
import NaturalLanguage

/// Tells a line the speech model made up from a language it does not know.
///
/// The model knows 25 European languages. Speech in any other one, Bengali near the
/// microphone say, comes out as words that look European and mean nothing: "Zniku",
/// "Što za klocku?", "Je suis parti." Nothing that was said is in such a line.
public enum UnknownSpeech {
    /// Measured 2026-12-01. Made-up lines scored 0.45 to 0.76. Real words said quietly
    /// scored as low as 0.55, so the score alone decides nothing: the words must also
    /// belong to no language of the meeting.
    static let sureScore: Float = 0.8

    /// - Parameters:
    ///   - confidence: The speech model's score for the line. Nil when the model gives none.
    ///   - earlier: The lines before this one, which say what language the meeting is in.
    ///   - own: The person's own languages. They always count as the meeting's: spoken
    ///     English full of "um" and "uh" has read as Dutch.
    @MainActor public static func isAll(
        _ text: String, confidence: Float?, after earlier: [String],
        own: [String] = Locale.preferredLanguages.map { String($0.prefix(2)) }
    ) -> Bool {
        guard let confidence, confidence < sureScore else { return false }
        let words = text.split { !$0.isLetter && $0 != "'" }.map(String.init)
        guard !words.isEmpty else { return false }

        let meeting = Set(own + [language(of: earlier)].compactMap { $0 })
        let checker = NSSpellChecker.shared
        let lists = meeting.compactMap { code in
            checker.availableLanguages.first { $0 == code }
                ?? checker.availableLanguages.first { $0.hasPrefix(code + "_") }
        }
        // Without a word list for any language of the meeting there is nothing to check against.
        guard !lists.isEmpty else { return false }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        let (language, sure) = recognizer.languageHypotheses(withMaximum: 1).first.map { ($0.key.rawValue, $0.value) } ?? ("", 0)

        let foreign = !meeting.contains(language)
        let real = lists.map { list in
            words.enumerated().filter { place, word in
                // A word list passes a word in letters it does not have ("Tři", "tħaġ"), so an
                // accented word only counts when the line reads as a language of the meeting.
                if foreign, word.unicodeScalars.contains(where: { $0.value >= 0x80 }) { return false }
                // It also passes any capitalized word as a name, and a line starts with a capital.
                let word = place == 0 && words.count > 1 ? word.lowercased() : word
                return checker.checkSpelling(
                    of: word, startingAt: 0, language: list, wrap: false, inSpellDocumentWithTag: 0,
                    wordCount: nil
                ).location == NSNotFound
            }.count
        }.max() ?? 0
        if real == 0 { return true }
        // One misheard word can make a real line read as another language ("Sitten, how
        // about you?"), so most of the words must be unknown too, unless the reading is certain.
        return foreign && sure >= 0.6 && (real * 2 <= words.count || sure >= 0.99)
    }

    /// Nil while fewer than eight words have been said.
    private static func language(of lines: [String]) -> String? {
        let sample = lines.suffix(12).joined(separator: " ")
        guard sample.split(whereSeparator: \.isWhitespace).count >= 8 else { return nil }
        return NLLanguageRecognizer.dominantLanguage(for: sample).map { String($0.rawValue.prefix(2)) }
    }
}
