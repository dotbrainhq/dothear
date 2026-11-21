import Foundation
import NaturalLanguage

/// Swaps names and contact details for stand-ins like "Person 1" before text goes to an
/// agent, and puts the real ones back in what the agent answers. Everything here runs on
/// this Mac, with the language tools macOS already has. It can miss a name it does not
/// recognise, and it finds nothing in text written without capital letters.
public struct PersonalData: Sendable {
    public enum Kind: String, Sendable, CaseIterable {
        case person = "Person"
        case company = "Company"
        case place = "Place"
        case email = "Email"
        case phone = "Phone"
        case card = "Card"
    }

    /// What was said, by the stand-in that took its place.
    public private(set) var real: [String: String] = [:]
    private var standIns: [String: String] = [:]
    private var counts: [Kind: Int] = [:]
    private let known: [String]

    /// - Parameter people: Names already known, such as the speakers of a meeting. They are
    ///   swapped wherever they appear, whether or not the tagger sees them as names.
    public init(people: [String] = []) {
        known = people.filter { !$0.isEmpty }.sorted { $0.count > $1.count }
    }

    public var isEmpty: Bool { real.isEmpty }

    /// The text with every find swapped. The same name gets the same stand-in each time.
    public mutating func hide(_ text: String) -> String {
        var finds: [(range: Range<String.Index>, kind: Kind)] = []
        func add(_ range: Range<String.Index>, _ kind: Kind) {
            guard !finds.contains(where: { $0.range.overlaps(range) }) else { return }
            finds.append((range, kind))
        }
        for range in Self.cards(in: text) { add(range, .card) }
        for range in Self.matches(of: Self.email, in: text) { add(range, .email) }
        for range in Self.phones(in: text) { add(range, .phone) }
        for name in known {
            var from = text.startIndex
            while let range = text.range(of: name, options: .caseInsensitive, range: from..<text.endIndex) {
                add(range, .person)
                from = range.upperBound
            }
        }
        for (range, kind) in Self.names(in: text) { add(range, kind) }

        // Numbered in reading order, swapped from the end so the ranges stay true.
        finds.sort { $0.range.lowerBound < $1.range.lowerBound }
        let swaps = finds.map { ($0.range, standIn(for: String(text[$0.range]), $0.kind)) }
        var hidden = text
        for (range, standIn) in swaps.reversed() { hidden.replaceSubrange(range, with: standIn) }
        return hidden
    }

    /// The agent's answer with the real words back in place.
    public func restore(_ text: String) -> String {
        var restored = text
        // "Person 12" before "Person 1".
        for standIn in real.keys.sorted(by: { $0.count > $1.count }) {
            guard let said = real[standIn] else { continue }
            let pattern = NSRegularExpression.escapedPattern(for: standIn) + #"(?!\d)"#
            restored = restored.replacingOccurrences(
                of: pattern, with: NSRegularExpression.escapedTemplate(for: said),
                options: [.regularExpression, .caseInsensitive])
        }
        return restored
    }

    private mutating func standIn(for said: String, _ kind: Kind) -> String {
        let key = kind.rawValue + " " + said.lowercased()
        if let standIn = standIns[key] { return standIn }
        counts[kind, default: 0] += 1
        let standIn = "\(kind.rawValue) \(counts[kind, default: 1])"
        standIns[key] = standIn
        real[standIn] = said
        return standIn
    }

    // MARK: Finding

    private static let email = #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#
    private static let cardShape = #"(?<![\d])(?:\d[ -]?){12,18}\d(?![\d])"#

    private static func matches(of pattern: String, in text: String) -> [Range<String.Index>] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text) }
    }

    /// Runs of 13 to 19 digits that pass the check every payment card number passes.
    private static func cards(in text: String) -> [Range<String.Index>] {
        matches(of: cardShape, in: text).filter { isCardNumber(String(text[$0])) }
    }

    static func isCardNumber(_ text: String) -> Bool {
        let digits = text.compactMap(\.wholeNumberValue)
        guard (13...19).contains(digits.count) else { return false }
        var sum = 0
        for (place, digit) in digits.reversed().enumerated() {
            let doubled = place % 2 == 1 ? digit * 2 : digit
            sum += doubled > 9 ? doubled - 9 : doubled
        }
        return sum % 10 == 0
    }

    private static func phones(in text: String) -> [Range<String.Index>] {
        guard
            let detector = try? NSDataDetector(
                types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue)
        else { return [] }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text) }
    }

    private static func names(in text: String) -> [(Range<String.Index>, Kind)] {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        var found: [(Range<String.Index>, Kind)] = []
        tagger.enumerateTags(
            in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
            options: [.omitPunctuation, .omitWhitespace, .joinNames]
        ) { tag, range in
            switch tag {
            case .personalName: found.append((range, .person))
            case .organizationName: found.append((range, .company))
            case .placeName: found.append((range, .place))
            default: break
            }
            return true
        }
        return found
    }
}

/// Wraps a writer that sends text out: personal data is swapped before the text goes, and
/// put back in the answer. The rules are dotHear's or the person's own skill, so they go
/// as written.
public struct PrivateWriter: Writing {
    let writer: any Writing

    public init(_ writer: any Writing) { self.writer = writer }

    public var name: String { writer.name }
    public var sendsTo: String? { writer.sendsTo }
    public var roomForText: Int { writer.roomForText }
    public var isSmall: Bool { writer.isSmall }

    public func write(rules: String, text: String) async throws -> String {
        var data = PersonalData()
        let hidden = data.hide(text)
        return data.restore(try await writer.write(rules: rules, text: hidden))
    }
}

extension PersonalData {
    /// JSON for an agent with every piece of text swapped. Ids stay, so the agent can still
    /// ask for a meeting by the id it was given. Nothing comes back, so nothing is restored.
    public static func hidden(inJSON data: Data, pretty: Bool = false) -> Data {
        guard let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        else { return data }
        var personal = PersonalData()
        func walk(_ value: Any, key: String?) -> Any {
            switch value {
            case let text as String: return key == "id" ? text : personal.hide(text)
            case let list as [Any]: return list.map { walk($0, key: key) }
            case let table as [String: Any]:
                // In a fixed order, so the same answer numbers people the same way.
                var changed: [String: Any] = [:]
                for name in table.keys.sorted() { changed[name] = walk(table[name] as Any, key: name) }
                return changed
            default: return value
            }
        }
        let changed = walk(object, key: nil)
        var options: JSONSerialization.WritingOptions = [.sortedKeys, .withoutEscapingSlashes, .fragmentsAllowed]
        if pretty { options.insert(.prettyPrinted) }
        return (try? JSONSerialization.data(withJSONObject: changed, options: options)) ?? data
    }
}
