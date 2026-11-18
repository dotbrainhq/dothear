import Foundation

/// The keys that start a dictation: several pressed together, or one key by itself.
public enum Shortcut: Equatable, Sendable {
    case keys(Keys)
    case alone(LoneKey)

    /// What dictation uses until the person picks something else.
    public static let dictation = Shortcut.keys(
        Keys(code: 49, modifiers: [.control, .option], name: "Space"))

    public struct Modifiers: OptionSet, Sendable {
        public let rawValue: Int

        public init(rawValue: Int) { self.rawValue = rawValue }

        public static let control = Modifiers(rawValue: 1)
        public static let option = Modifiers(rawValue: 2)
        public static let shift = Modifiers(rawValue: 4)
        public static let command = Modifiers(rawValue: 8)

        /// In the order macOS draws them.
        var symbols: String {
            (contains(.control) ? "⌃" : "") + (contains(.option) ? "⌥" : "")
                + (contains(.shift) ? "⇧" : "") + (contains(.command) ? "⌘" : "")
        }
    }

    public struct Keys: Equatable, Sendable {
        /// The key's place on the keyboard, as macOS numbers it.
        public var code: Int
        public var modifiers: Modifiers
        /// What is printed on the key: "Space", "D", "F5".
        public var name: String

        public init(code: Int, modifiers: Modifiers, name: String) {
            self.code = code
            self.modifiers = modifiers
            self.name = name
        }
    }

    /// A modifier on the right side of the keyboard, where it is rarely used for typing.
    public enum LoneKey: String, Sendable, CaseIterable {
        case rightOption, rightCommand

        public var code: Int { self == .rightOption ? 61 : 54 }

        /// The key's own bit among the left and right modifier bits macOS reports.
        var bit: UInt { self == .rightOption ? 0x40 : 0x10 }

        var symbol: String { self == .rightOption ? "⌥" : "⌘" }

        public init?(code: Int) {
            guard let key = Self.allCases.first(where: { $0.code == code }) else { return nil }
            self = key
        }
    }

    /// As drawn on a key: "⌃⌥Space", "Right ⌥".
    public var label: String {
        switch self {
        case .keys(let keys): keys.modifiers.symbols + keys.name
        case .alone(let key): "Right " + key.symbol
        }
    }

    /// As read aloud: "Control Option Space".
    public var spoken: String {
        ["⌃": "Control ", "⌥": "Option ", "⇧": "Shift ", "⌘": "Command "]
            .reduce(label) { $0.replacing($1.key, with: $1.value) }
            .trimmingCharacters(in: .whitespaces)
    }

    /// What Settings says under a single key, so nobody wonders what became of its usual job.
    public var note: String? {
        guard case .alone(let key) = self else { return nil }
        return "Dictation starts when you press right \(key.symbol) by itself. With another key it types as usual."
    }

    // MARK: Saving

    /// One line for the saved choices: "rightOption", or "49,3,Space".
    public var saved: String {
        switch self {
        case .keys(let keys): "\(keys.code),\(keys.modifiers.rawValue),\(keys.name)"
        case .alone(let key): key.rawValue
        }
    }

    public init?(saved: String) {
        if let key = LoneKey(rawValue: saved) {
            self = .alone(key)
            return
        }
        let parts = saved.split(separator: ",", maxSplits: 2).map(String.init)
        guard parts.count == 3, let code = Int(parts[0]), let modifiers = Int(parts[1]),
            !parts[2].isEmpty
        else { return nil }
        self = .keys(Keys(code: code, modifiers: Modifiers(rawValue: modifiers), name: parts[2]))
    }

    // MARK: Keys that cannot be used

    /// Why a shortcut is turned down, in words for the person.
    public struct Refusal: Equatable, Sendable {
        public let reason: String
        public let advice: String
    }

    /// What every Mac app already does with ⌘ and one key.
    private static let everyApp: Set<String> = [
        "A", "C", "F", "H", "M", "N", "O", "P", "Q", "S", "T", "V", "W", "X", "Z", ",", "Space",
        "Tab", "`",
    ]

    /// Said when macOS or another app already has the keys.
    public var taken: Refusal {
        Refusal(
            reason: "\(label) is already used by macOS or another app.",
            advice: "Press other keys.")
    }

    /// - Parameter own: dotHear's other shortcuts, each with what it does: "starts a meeting".
    /// - Returns: Why these keys cannot start a dictation, or nil when they can.
    public func refusal(own: [(shortcut: Shortcut, does: String)] = []) -> Refusal? {
        guard case .keys(let keys) = self else { return nil }
        let isFunctionKey = keys.name.wholeMatch(of: /F\d+/) != nil
        if keys.modifiers.isDisjoint(with: [.control, .option, .command]), !isFunctionKey {
            return Refusal(
                reason: "\(label) by itself would start a dictation every time you type it.",
                advice: "Add ⌃, ⌥ or ⌘.")
        }
        if let mine = own.first(where: { $0.shortcut.isSameKeys(as: self) }) {
            return Refusal(reason: "\(label) already \(mine.does).", advice: "Press other keys.")
        }
        let commandOnly = keys.modifiers.subtracting(.shift) == .command
        if commandOnly, Self.everyApp.contains(keys.name) { return taken }
        return nil
    }

    /// True when both are the same press, whatever the key is called.
    public func isSameKeys(as other: Shortcut) -> Bool {
        switch (self, other) {
        case (.keys(let a), .keys(let b)): a.code == b.code && a.modifiers == b.modifiers
        case (.alone(let a), .alone(let b)): a == b
        default: false
        }
    }
}

/// Follows one key that starts dictation by itself. The key keeps its usual job: once
/// another key joins it, the dictation that began is dropped.
public struct LoneKeyWatch: Sendable {
    public enum Change: Equatable, Sendable {
        case pressed, released
        /// Another key joined in, so this press was for typing.
        case abandoned
    }

    /// The left and right ⌃, ⇧, ⌥ and ⌘ bits in the modifier flags macOS reports.
    private static let everyModifier: UInt = 0x207F

    private let key: Shortcut.LoneKey
    private var isDown = false
    /// The modifiers held before this change. A press only counts from empty hands.
    private var before: UInt = 0

    public init(_ key: Shortcut.LoneKey) { self.key = key }

    /// - Parameter flags: The raw modifier flags of the event.
    public mutating func modifiersChanged(to flags: UInt) -> Change? {
        let held = flags & Self.everyModifier
        defer { before = held }
        if !isDown {
            guard held == key.bit, before == 0 else { return nil }
            isDown = true
            return .pressed
        }
        isDown = false
        return held & key.bit == 0 ? .released : .abandoned
    }

    /// Any other key going down.
    public mutating func keyPressed() -> Change? {
        guard isDown else { return nil }
        isDown = false
        return .abandoned
    }
}
