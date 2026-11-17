import Foundation

/// The three things an agent can ask dotHear for, and the server that answers them.
public enum MeetingTools {
    /// How a read by an agent is named in the connections list.
    public static let logName = "MCP"

    /// - Parameter access: Read again for every call, so a change in Settings counts at once.
    public static func all(access: @escaping @Sendable () -> AgentAccess) -> [MCPTool] {
        [
            MCPTool(
                name: "list_meetings",
                description:
                    "Every meeting dotHear has saved on this Mac, newest first, with an id, title, local start time and length. Also gives today's date on this Mac."
            ) { _ in
                json(MeetingReader(folder: access().folder).list())
            },
            MCPTool(
                name: "get_meeting",
                description:
                    "One meeting in full: its transcript (Me is the person, Them is everyone else on the call), plus the summary, action items and marked moments when it has them.",
                arguments: ["meeting": "An id from list_meetings, part of a title, or \"latest\"."],
                required: ["meeting"]
            ) { given in
                json(try MeetingReader(folder: access().folder).meeting(named: given["meeting"] ?? ""))
            },
            MCPTool(
                name: "search_meetings",
                description:
                    "The meetings that hold every word given, in a title, summary, action item or one line said, with the lines that match.",
                arguments: ["query": "One or more words. Case and accents are ignored."],
                required: ["query"]
            ) { given in
                let found = MeetingReader(folder: access().folder).search(given["query"] ?? "")
                return json(found)
            },
        ]
    }

    /// The server `dothear mcp` runs. It refuses while the lock is on or agents are not let
    /// in, and writes each answered call into the connections list.
    public static func server(
        version: String, access: @escaping @Sendable () -> AgentAccess,
        log: ConnectionLog = ConnectionLog()
    ) -> MCPServer {
        MCPServer(
            name: "dothear", version: version, tools: all(access: access),
            refusal: { access().refusal },
            answered: { client in log.note(through: logName, to: client) })
    }

    public static func json<T: Encodable>(_ value: T, pretty: Bool = false) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting =
            pretty
            ? [.sortedKeys, .withoutEscapingSlashes, .prettyPrinted]
            : [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(value)) ?? Data("null".utf8)
    }
}
