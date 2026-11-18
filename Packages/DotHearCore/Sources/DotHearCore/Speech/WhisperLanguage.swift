import Foundation
import WhisperKit

/// The language Whisper is told to expect. With none set it works the language out again
/// for every sentence, which is where it takes some Hindi for Urdu.
public struct WhisperLanguage: Identifiable, Hashable, Sendable {
    /// Where the chosen code is kept. Empty or missing means work it out.
    public static let key = "whisperLanguage"

    /// The code Whisper knows it by, such as "hi".
    public let code: String
    public let name: String

    public var id: String { code }

    /// Every language Whisper knows, by its English name, A to Z.
    public static let all: [WhisperLanguage] = {
        let english = Locale(identifier: "en")
        // WhisperKit lists some languages under two names. The code is what counts.
        var spelled: [String: String] = [:]
        for (name, code) in Constants.languages.sorted(by: { $0.key < $1.key })
        where spelled[code] == nil {
            spelled[code] = name.capitalized
        }
        return spelled.map { code, fallback in
            let name = english.localizedString(forLanguageCode: code)
            // An unknown code comes back as the code itself.
            return WhisperLanguage(
                code: code, name: name.flatMap { $0 == code ? nil : $0 } ?? fallback)
        }
        .sorted { $0.name < $1.name }
    }()

    /// The code the person chose, or nil to work it out for each sentence.
    public static func current(defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: key).flatMap { code in
            Constants.languageCodes.contains(code) ? code : nil
        }
    }
}
