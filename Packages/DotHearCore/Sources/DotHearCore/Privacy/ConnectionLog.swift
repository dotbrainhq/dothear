import Foundation

/// A record of each time dotHear handed text to an agent, kept in a small file on this
/// Mac. The Privacy pane shows it, so "nothing left this Mac" can be checked, not trusted.
public struct ConnectionLog: Sendable {
    public struct Entry: Sendable, Codable, Equatable, Identifiable {
        /// "Claude Code"
        public var through: String
        /// "Anthropic"
        public var to: String
        public var times: Int
        public var last: Date

        public var id: String { "\(through) \(to)" }
    }

    let file: URL

    public init(file: URL = ConnectionLog.usualFile) {
        self.file = file
    }

    public static var usualFile: URL {
        URL.applicationSupportDirectory.appending(path: "dotHear/connections.json")
    }

    /// Newest first.
    public func entries() -> [Entry] {
        guard let data = try? Data(contentsOf: file),
            let entries = try? JSONDecoder().decode([Entry].self, from: data)
        else { return [] }
        return entries.sorted { $0.last > $1.last }
    }

    public func note(through: String, to: String, at date: Date = .now) {
        var entries = entries()
        if let index = entries.firstIndex(where: { $0.through == through && $0.to == to }) {
            entries[index].times += 1
            entries[index].last = date
        } else {
            entries.append(Entry(through: through, to: to, times: 1, last: date))
        }
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(entries).write(to: file, options: .atomic)
    }
}
