import Foundation
import NaturalLanguage

/// Leaves the sounds people make while they think (uh, um, ah) out of what was heard.
///
/// A short fixed list, so the result is the same every time. Real words people lean on
/// (like, you know, so) carry meaning often enough that they are never guessed at.
public enum Fillers {
    /// The switch in Settings, General. Off until the person turns it on.
    public static let key = "leaveOutFillers"

    static let sounds: Set<String> = [
        "uh", "uhh", "um", "umm", "uhm", "er", "erm", "ah", "eh", "hm", "hmm", "mm", "mhm",
    ]
    /// Sounds that are a yes or a maybe when they are the whole answer to a question.
    static let answers: Set<String> = ["hm", "hmm", "mm", "mhm"]

    /// Two sounds that are a word together: uh huh is a yes, uh oh is a worry.
    static let pairs: [String: Set<String>] = [
        "uh": ["huh", "oh", "uh"], "mm": ["hmm", "hm", "mm"], "ah": ["ha", "hah"], "um": ["hum"],
    ]

    /// Small words people start again after a sound: "the, uh, the". Only these are
    /// written once. Any other word said twice stays twice, because it may be meant.
    static let restarts: Set<String> = [
        "the", "a", "an", "i", "we", "you", "he", "she", "they", "it", "to", "and", "but", "so",
        "of", "in", "on", "my", "our", "your",
    ]

    /// - Parameter afterQuestion: True when the line before ended in a question mark.
    /// - Returns: The text without the sounds, or nil when nothing else was said.
    public static func clean(_ text: String, afterQuestion: Bool = false) -> String? {
        let tokens = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard tokens.contains(where: isSound) else {
            return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
        }
        if afterQuestion, tokens.allSatisfy({ answers.contains(core($0)) }) { return text }
        let out = leftOut(tokens)
        guard out.contains(true) else { return text }

        var kept: [String] = []
        var atStart = true
        // True when a sound stood where a sentence starts, so the next word takes the capital.
        var capital = false
        // The word before the last sound left out, to catch "the, uh, the".
        var before: String?
        for (index, token) in tokens.enumerated() {
            if out[index] {
                if atStart {
                    capital = true
                } else if let last = kept.last {
                    before = core(last)
                    // "labels are, um, still": the comma belonged to the sound.
                    var word = last
                    if word.hasSuffix(",") { word.removeLast() }
                    if endsSentence(token), let end = token.last {
                        word.append(end)
                        atStart = true
                        before = nil
                    }
                    kept[kept.count - 1] = word
                }
                continue
            }
            var word = token
            if let repeated = before, repeated == core(word), restarts.contains(repeated) {
                // A word said again after the sound is written once.
                let first = kept.removeLast()
                if first.first?.isUppercase == true { word = word.prefix(1).uppercased() + word.dropFirst() }
            } else if capital {
                word = word.prefix(1).uppercased() + word.dropFirst()
            }
            capital = false
            before = nil
            kept.append(word)
            atStart = endsSentence(word)
        }
        return kept.isEmpty ? nil : kept.joined(separator: " ")
    }

    /// Which tokens are sounds to leave out. When a token could be a word, it stays:
    /// ER and 5 mm are not sounds, "eh?" asks something, and Um in the middle of a
    /// sentence with a capital is a name.
    private static func leftOut(_ tokens: [String]) -> [Bool] {
        var out = [Bool](repeating: false, count: tokens.count)
        var atStart = true
        var pairKept = false
        for (index, token) in tokens.enumerated() {
            let wasKeptByPair = pairKept
            pairKept = false
            guard isSound(token), !wasKeptByPair else {
                atStart = endsSentence(token)
                continue
            }
            let letters = token.filter(\.isLetter)
            let shouts = letters.count > 1 && letters == letters.uppercased()
            let quotedOrAsked = token.contains { "\"'“”‘’?".contains($0) }
            let measures = index > 0 && tokens[index - 1].last?.isNumber == true
            let named = !atStart && token.first?.isUppercase == true
            let next = index + 1 < tokens.count ? core(tokens[index + 1]) : ""
            let paired = token.last?.isLetter == true && pairs[core(token)]?.contains(next) == true
            if shouts || quotedOrAsked || measures || named || paired {
                pairKept = paired
                atStart = endsSentence(token)
                continue
            }
            out[index] = true
            if endsSentence(token) { atStart = true }
        }
        return out
    }

    /// The lists are English. A short sample says too little, so it goes by the Mac's
    /// language, unless it is plainly another one ("Um zehn." is German for "at ten").
    public static func isEnglish(
        _ sample: String, short: Bool = Locale.preferredLanguages.first?.hasPrefix("en") ?? true
    ) -> Bool {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        guard let (language, sure) = recognizer.languageHypotheses(withMaximum: 1).first else { return short }
        if sample.split(whereSeparator: \.isWhitespace).count >= 8 { return language == .english }
        return language != .english && sure >= 0.8 ? false : short
    }

    private static func isSound(_ token: String) -> Bool { sounds.contains(core(token)) }

    /// The word without the punctuation around it, in lowercase. "Um," is "um".
    private static func core(_ token: String) -> String {
        token.lowercased().trimmingCharacters(in: CharacterSet.letters.inverted)
    }

    private static func endsSentence(_ token: String) -> Bool {
        token.last.map { ".?!…".contains($0) } ?? false
    }
}
