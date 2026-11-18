import Foundation

/// What goes in a meeting's summary: a Markdown file the person owns. Its first heading is
/// its name, and each heading after it is one part of the summary. Four come with dotHear
/// and have no file.
public struct SummaryTemplate: Sendable, Equatable, Identifiable {
    /// The file name for the person's own templates, so a renamed one keeps its identity.
    public var id: String
    public var name: String
    /// The Markdown the writer follows, heading included.
    public var instructions: String
    public var url: URL?

    public init(id: String, name: String, instructions: String, url: URL? = nil) {
        self.id = id
        self.name = name
        self.instructions = instructions
        self.url = url
    }

    /// The one paragraph dotHear writes when nobody asked for anything else.
    public static let standard = SummaryTemplate(id: "standard", name: "Standard", instructions: "")

    public static let oneToOne = SummaryTemplate(
        id: "one-to-one", name: "One to one",
        instructions: """
            # One to one
            Notes from a talk between two people who work together.

            ## How things are going
            What each person said about their work and how it is going.

            ## Feedback
            Any feedback given, and who gave it.

            ## Decided
            What the two agreed on.

            ## Still open
            What was left for next time.
            """)

    public static let customerCall = SummaryTemplate(
        id: "customer-call", name: "Customer call",
        instructions: """
            # Customer call
            Notes from a call with a customer.

            ## What they want
            What the customer asked for, in their own words where that helps.

            ## Problems they have today
            What is not working for them now.

            ## What we told them
            Answers, prices and dates we gave.

            ## Still open
            Questions nobody answered yet.
            """)

    public static let standUp = SummaryTemplate(
        id: "stand-up", name: "Stand-up",
        instructions: """
            # Stand-up
            Notes from a short team check-in. One line for each point.

            ## Done
            What was finished since the last one.

            ## Next
            What each person does next.

            ## Blocked
            What is in the way, and who can clear it.
            """)

    public static let builtIn = [standard, oneToOne, customerCall, standUp]

    public var isBuiltIn: Bool { url == nil }
    /// False for Standard, the one template that asks for nothing of its own.
    public var shapes: Bool {
        !instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// What the template is for, in its own first sentence.
    public var gist: String {
        guard shapes else { return "One short paragraph on what was decided and what is still open" }
        let line = instructions.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && !$0.hasPrefix("#") }
        return line ?? "No words yet"
    }

    /// The template with this id, or Standard when it is gone.
    public static func pick(_ id: String?, from templates: [SummaryTemplate]) -> SummaryTemplate {
        templates.first { $0.id == id } ?? .standard
    }
}

/// A template as text on disk. Any Markdown file is one; front matter is left out.
public enum TemplateFile {
    public static func template(from text: String, at url: URL) -> SummaryTemplate {
        var body = text
        let lines = text.components(separatedBy: "\n")
        if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") {
            body = lines[(end + 1)...].joined(separator: "\n")
        }
        let instructions = body.trimmingCharacters(in: .whitespacesAndNewlines)
        return SummaryTemplate(
            id: url.lastPathComponent, name: SkillFile.name(in: instructions, at: url),
            instructions: instructions, url: url)
    }

    public static func text(for template: SummaryTemplate) -> String {
        template.instructions.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }
}

/// The folder of the person's own templates.
public struct TemplateStore: Sendable {
    public let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    /// Every Markdown file in the folder, by name.
    public func all() -> [SummaryTemplate] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension.lowercased() == "md" }
            .compactMap { url in
                (try? String(contentsOf: url, encoding: .utf8)).map {
                    TemplateFile.template(from: $0, at: url)
                }
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Writes a new template with starter words and gives it back.
    public func create(named name: String) throws -> SummaryTemplate {
        try write(
            named: name,
            instructions: """
                # \(name)
                Say what kind of meeting this is for.

                ## Decided
                What was agreed on.

                ## Still open
                What nobody answered yet.
                """)
    }

    /// A file of the person's own that starts as one of dotHear's templates.
    public func copy(of template: SummaryTemplate) throws -> SummaryTemplate {
        let name = "\(template.name) copy"
        var rows = template.instructions.components(separatedBy: "\n")
        if let heading = rows.firstIndex(where: { $0.hasPrefix("# ") }) {
            rows[heading] = "# \(name)"
        } else {
            rows.insert("# \(name)", at: 0)
        }
        return try write(named: name, instructions: rows.joined(separator: "\n"))
    }

    public func save(_ template: SummaryTemplate) throws {
        guard let url = template.url else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try TemplateFile.text(for: template).write(to: url, atomically: true, encoding: .utf8)
    }

    public func moveToTrash(_ template: SummaryTemplate) throws {
        guard let url = template.url else { return }
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    private func write(named name: String, instructions: String) throws -> SummaryTemplate {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let slug = SkillFile.slug(for: name)
        var url = folder.appendingPathComponent("\(slug).md")
        var number = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(slug)-\(number).md")
            number += 1
        }
        let template = SummaryTemplate(
            id: url.lastPathComponent, name: name, instructions: instructions, url: url)
        try save(template)
        return template
    }
}

/// A summary as the few kinds of Markdown dotHear keeps: small headings, paragraphs and
/// lists. Whatever a writer sends is brought down to these, so the meeting file stays
/// readable and its own `## ` sections are never broken by a summary.
public enum SummaryText {
    public enum Block: Sendable, Equatable {
        case heading(String)
        case paragraph(String)
        case list([String])
    }

    static let headingMark = "### "

    public static func blocks(in text: String) -> [Block] {
        var blocks: [Block] = []
        var words: [String] = []
        var items: [String] = []
        func close() {
            if !words.isEmpty { blocks.append(.paragraph(words.joined(separator: " "))) }
            if !items.isEmpty { blocks.append(.list(items)) }
            words = []
            items = []
        }
        for raw in text.components(separatedBy: .newlines) {
            let row = raw.trimmingCharacters(in: .whitespaces)
            if row.isEmpty || row.hasPrefix("```") {
                close()
            } else if let title = heading(row) {
                close()
                if !title.isEmpty { blocks.append(.heading(title)) }
            } else if let mark = ["- ", "* ", "• "].first(where: row.hasPrefix) {
                if !words.isEmpty { close() }
                let item = row.dropFirst(mark.count).trimmingCharacters(in: .whitespaces)
                if !item.isEmpty { items.append(item) }
            } else {
                if !items.isEmpty { close() }
                words.append(row)
            }
        }
        close()
        return blocks
    }

    public static func text(for blocks: [Block]) -> String {
        blocks.map { block in
            switch block {
            case .heading(let title): headingMark + title
            case .paragraph(let words): words
            case .list(let items): items.map { "- \($0)" }.joined(separator: "\n")
            }
        }
        .joined(separator: "\n\n")
    }

    /// Any text in the kept form. One plain paragraph comes back as it was.
    public static func normalized(_ text: String) -> String {
        self.text(for: blocks(in: text))
    }

    /// A writer's answer in the kept form, without a heading that only repeats one of
    /// `names` ("Summary", the template's own name), without the template's own words
    /// said back, and without parts left empty.
    static func shaped(_ answer: String, dropping names: [String], echoing template: String = "") -> String {
        let unwanted = Set(names.map { $0.lowercased() })
        let echoes = Set(blocks(in: template).compactMap { block -> String? in
            if case .paragraph(let words) = block { words.lowercased() } else { nil }
        })
        var kept: [Block] = []
        for block in blocks(in: answer) {
            if case .paragraph(let words) = block, echoes.contains(words.lowercased()) { continue }
            if case .heading(let title) = block {
                if unwanted.contains(title.lowercased()) { continue }
                // A heading right after a heading means the first part had nothing in it.
                if case .heading = kept.last { kept.removeLast() }
            }
            kept.append(block)
        }
        if case .heading = kept.last { kept.removeLast() }
        return text(for: kept)
    }

    /// The title when the row is a heading: `## Prices`, or a line that is only `**Prices**`.
    private static func heading(_ row: String) -> String? {
        let hashes = row.prefix { $0 == "#" }.count
        if (1...6).contains(hashes), row.dropFirst(hashes).hasPrefix(" ") {
            return bare(String(row.dropFirst(hashes)))
        }
        if row.count > 4, row.hasPrefix("**"), row.hasSuffix("**"),
            !row.dropFirst(2).dropLast(2).contains("**")
        {
            return bare(String(row.dropFirst(2).dropLast(2)))
        }
        return nil
    }

    private static func bare(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "*:#")))
    }
}
