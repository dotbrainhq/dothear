import Foundation

/// Something that can write: the model on this Mac, or the person's own agent.
public protocol Writing: Sendable {
    /// How the interface names it: "Claude Code", "The local model".
    var name: String { get }
    /// The company the text is sent to. Nil when the writing happens on this Mac.
    var sendsTo: String? { get }
    /// How many characters of a transcript fit in one request, with room left for the answer.
    var roomForText: Int { get }
    /// A small model does one job per request well and two jobs badly.
    var isSmall: Bool { get }

    func write(rules: String, text: String) async throws -> String
}

extension Writing {
    /// Sends dictated words through a skill and gives back the text to paste.
    public func rewrite(_ said: String, with skill: Skill) async throws -> String {
        let text = Rewriter.clean(try await write(rules: Rewriter.rules(for: skill), text: said))
        guard !text.isEmpty else { throw Rewriter.Failed() }
        return text
    }
}

/// Wraps a writer that sends text out, and tells `sent` each time it did. The Privacy
/// pane's list of connections is built from this.
public struct NotedWriter: Writing {
    let writer: any Writing
    let sent: @Sendable (_ name: String, _ company: String) -> Void

    public init(_ writer: any Writing, sent: @escaping @Sendable (String, String) -> Void) {
        self.writer = writer
        self.sent = sent
    }

    public var name: String { writer.name }
    public var sendsTo: String? { writer.sendsTo }
    public var roomForText: Int { writer.roomForText }
    public var isSmall: Bool { writer.isSmall }

    public func write(rules: String, text: String) async throws -> String {
        if let company = writer.sendsTo { sent(writer.name, company) }
        return try await writer.write(rules: rules, text: text)
    }
}
