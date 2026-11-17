import Foundation

/// One tool an agent can call. Every dotHear tool reads; none changes a meeting.
public struct MCPTool: Sendable {
    public let name: String
    public let description: String
    /// Argument name to its description. All arguments are strings.
    public let arguments: [String: String]
    public let required: [String]
    /// The JSON the tool answers with.
    public let run: @Sendable ([String: String]) throws -> Data

    public init(
        name: String, description: String, arguments: [String: String] = [:],
        required: [String] = [], run: @escaping @Sendable ([String: String]) throws -> Data
    ) {
        self.name = name
        self.description = description
        self.arguments = arguments
        self.required = required
        self.run = run
    }
}

/// The Model Context Protocol over stdio: one JSON-RPC 2.0 message per line in, one per
/// line out. It talks only to the program that started it and opens no connection.
public struct MCPServer: Sendable {
    static let versions = ["2025-06-18", "2025-03-26", "2024-11-05"]

    let name: String
    let version: String
    let tools: [MCPTool]
    /// Asked before every tool call. A sentence back means no, and the agent is told why.
    let refusal: @Sendable () -> String?
    /// Told the agent's name each time a tool handed it text.
    let answered: @Sendable (String) -> Void
    /// The agent's own name for itself, from its first message.
    public private(set) var client = "An agent"

    public init(
        name: String, version: String, tools: [MCPTool],
        refusal: @escaping @Sendable () -> String? = { nil },
        answered: @escaping @Sendable (String) -> Void = { _ in }
    ) {
        self.name = name
        self.version = version
        self.tools = tools
        self.refusal = refusal
        self.answered = answered
    }

    /// The reply line, or nil for a notification.
    public mutating func handle(_ line: String) -> String? {
        guard
            let message = (try? JSONSerialization.jsonObject(with: Data(line.utf8)))
                as? [String: Any]
        else {
            return encode([
                "jsonrpc": "2.0", "id": NSNull(),
                "error": ["code": -32700, "message": "Parse error"],
            ])
        }
        guard let id = message["id"] else { return nil }
        let params = message["params"] as? [String: Any] ?? [:]
        func reply(_ result: [String: Any]) -> String? {
            encode(["jsonrpc": "2.0", "id": id, "result": result])
        }
        func failure(_ code: Int, _ text: String) -> String? {
            encode(["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": text]])
        }
        func told(_ text: String, isError: Bool = false) -> String? {
            var result: [String: Any] = ["content": [["type": "text", "text": text]]]
            if isError { result["isError"] = true }
            return reply(result)
        }

        switch message["method"] as? String {
        case "initialize":
            if let given = (params["clientInfo"] as? [String: Any])?["name"] as? String,
                !given.trimmingCharacters(in: .whitespaces).isEmpty
            {
                client = String(given.prefix(60))
            }
            let asked = params["protocolVersion"] as? String
            return reply([
                "protocolVersion": asked.flatMap { Self.versions.contains($0) ? $0 : nil }
                    ?? Self.versions[0],
                "capabilities": ["tools": [String: Any]()],
                "serverInfo": ["name": name, "version": version],
            ])
        case "ping":
            return reply([:])
        case "tools/list":
            return reply([
                "tools": tools.map { tool in
                    [
                        "name": tool.name, "description": tool.description,
                        "inputSchema": [
                            "type": "object",
                            "properties": tool.arguments.mapValues {
                                ["type": "string", "description": $0]
                            },
                            "required": tool.required,
                        ] as [String: Any],
                    ] as [String: Any]
                }
            ])
        case "tools/call":
            guard let tool = tools.first(where: { $0.name == params["name"] as? String }) else {
                return failure(-32602, "Unknown tool")
            }
            if let no = refusal() { return told(no, isError: true) }
            let given = (params["arguments"] as? [String: Any] ?? [:])
                .compactMapValues { $0 as? String }
            if let absent = tool.required.first(where: { given[$0] == nil }) {
                return told("Missing argument: \(absent)", isError: true)
            }
            do {
                let json = try tool.run(given)
                answered(client)
                return told(String(decoding: json, as: UTF8.self))
            } catch {
                return told("\(error)", isError: true)
            }
        default:
            return failure(-32601, "Method not found")
        }
    }

    func encode(_ object: [String: Any]) -> String? {
        (try? JSONSerialization.data(withJSONObject: object, options: [.withoutEscapingSlashes]))
            .map { String(decoding: $0, as: UTF8.self) }
    }
}
