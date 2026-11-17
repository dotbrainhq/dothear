import Foundation

/// How dictated words get written: a set of instructions the person owns, kept as a
/// Markdown file. Two come with dotHear and have no file.
public struct Skill: Sendable, Equatable, Identifiable {
    /// The file name for the person's own skills, so a renamed skill keeps its identity.
    public var id: String
    public var name: String
    /// The Markdown the engine follows, heading included.
    public var instructions: String
    /// Names of the apps this skill is used in, the way the Dock shows them.
    public var apps: [String]
    public var url: URL?

    public init(id: String, name: String, instructions: String, apps: [String] = [], url: URL? = nil) {
        self.id = id
        self.name = name
        self.instructions = instructions
        self.apps = apps
        self.url = url
    }

    /// The exact words, pasted at once. No engine is involved.
    public static let plain = Skill(id: "plain", name: "Plain", instructions: "")

    public static let polished = Skill(
        id: "polished", name: "Polished",
        instructions: """
            # Polished
            Tidy what I said so it reads as written text.
            - Keep my meaning and my words. Never add a fact I did not say.
            - Drop filler words and false starts.
            - Fix punctuation and capital letters.
            - Keep names, numbers and product names exactly as spoken.
            """)

    public static let builtIn = [plain, polished]

    public var isBuiltIn: Bool { url == nil }
    /// False for Plain, the one skill that changes nothing.
    public var rewrites: Bool { id != Skill.plain.id }

    /// The skill for the app being typed in: the first one tied to it, or the fallback.
    public static func pick(
        from skills: [Skill], appName: String?, bundleID: String?, fallback: Skill
    ) -> Skill {
        let names = [appName, bundleID].compactMap { $0?.lowercased() }
        return skills.first { skill in
            skill.apps.contains { names.contains($0.lowercased()) }
        } ?? fallback
    }
}

/// A skill as text on disk: optional front matter naming its apps, then the instructions.
/// A plain Markdown guide with no front matter is a skill too.
public enum SkillFile {
    public static func skill(from text: String, at url: URL) -> Skill {
        var body = text
        var apps: [String] = []
        let lines = text.components(separatedBy: "\n")
        if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") {
            for line in lines[1..<end] where line.lowercased().hasPrefix("apps:") {
                apps = line.dropFirst(5).split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            }
            body = lines[(end + 1)...].joined(separator: "\n")
        }
        let instructions = body.trimmingCharacters(in: .whitespacesAndNewlines)
        return Skill(
            id: url.lastPathComponent, name: name(in: instructions, at: url),
            instructions: instructions, apps: apps, url: url)
    }

    public static func text(for skill: Skill) -> String {
        let head = skill.apps.isEmpty ? "" : "---\napps: \(skill.apps.joined(separator: ", "))\n---\n"
        return head + skill.instructions.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }

    /// The first heading, or the file name when the guide has none.
    static func name(in instructions: String, at url: URL) -> String {
        let heading = instructions.components(separatedBy: "\n")
            .first { $0.hasPrefix("# ") }?.dropFirst(2).trimmingCharacters(in: .whitespaces)
        if let heading, !heading.isEmpty { return heading }
        let words = url.deletingPathExtension().lastPathComponent
            .replacing("-", with: " ").replacing("_", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    /// "Support chat" becomes "support-chat".
    static func slug(for name: String) -> String {
        let kept = name.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }
        let slug = String(kept).split(separator: "-").joined(separator: "-")
        return slug.isEmpty ? "skill" : slug
    }
}

/// The folder of the person's own skills.
public struct SkillStore: Sendable {
    public let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    /// Every Markdown file in the folder, by name.
    public func all() -> [Skill] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension.lowercased() == "md" }
            .compactMap { url in
                (try? String(contentsOf: url, encoding: .utf8)).map { SkillFile.skill(from: $0, at: url) }
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Writes a new skill with starter instructions and gives it back.
    public func create(named name: String) throws -> Skill {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let slug = SkillFile.slug(for: name)
        var url = folder.appendingPathComponent("\(slug).md")
        var number = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(slug)-\(number).md")
            number += 1
        }
        let instructions = """
            # \(name)
            Say how dotHear should write what you dictate with this skill.
            - Keep my meaning. Never add a fact I did not say.
            - Drop filler words.
            """
        let skill = Skill(id: url.lastPathComponent, name: name, instructions: instructions, url: url)
        try save(skill)
        return skill
    }

    public func save(_ skill: Skill) throws {
        guard let url = skill.url else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try SkillFile.text(for: skill).write(to: url, atomically: true, encoding: .utf8)
    }

    public func moveToTrash(_ skill: Skill) throws {
        guard let url = skill.url else { return }
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }
}
