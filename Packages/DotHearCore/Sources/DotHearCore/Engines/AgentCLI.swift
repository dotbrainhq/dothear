import Foundation

/// An agent command line tool the person installed and signed in to. dotHear only starts
/// it; the login stays the tool's own, and no key is ever asked for.
public struct AgentCLI: Sendable, Equatable {
    public enum Kind: String, Sendable, CaseIterable {
        case claude, codex

        public var displayName: String {
            switch self {
            case .claude: "Claude Code"
            case .codex: "Codex"
            }
        }

        /// The company the words are sent to.
        public var provider: String {
            switch self {
            case .claude: "Anthropic"
            case .codex: "OpenAI"
            }
        }

        var command: String { rawValue }
    }

    public let kind: Kind
    public let path: String

    public init(kind: Kind, path: String) {
        self.kind = kind
        self.path = path
    }
}

/// Finds the agent tools on this Mac.
public struct AgentLocator: Sendable {
    let folders: [String]
    let shell: String
    let isExecutable: @Sendable (String) -> Bool
    let process: any ProcessRunning

    public init(
        folders: [String]? = nil,
        shell: String = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh",
        isExecutable: @escaping @Sendable (String) -> Bool = {
            FileManager.default.isExecutableFile(atPath: $0)
        },
        process: any ProcessRunning = SystemProcess()
    ) {
        self.folders = folders ?? Self.usualFolders
        self.shell = shell
        self.isExecutable = isExecutable
        self.process = process
    }

    /// Where these tools install themselves. An app opened from Finder does not get the
    /// shell's search path, so the usual places are looked at directly.
    static var usualFolders: [String] {
        let home = NSHomeDirectory()
        return [
            "\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(home)/.npm-global/bin",
            "\(home)/.bun/bin", "\(home)/.cargo/bin",
        ]
    }

    public func find(_ kind: AgentCLI.Kind) async -> AgentCLI? {
        let name = kind.command
        if let path = folders.map({ "\($0)/\(name)" }).first(where: isExecutable) {
            return AgentCLI(kind: kind, path: path)
        }
        // `name` is one of a few fixed words, so nothing from outside reaches the shell line.
        let outcome = await process.run(
            executable: shell, arguments: ["-ilc", Self.question(for: name)], input: nil,
            environment: ["HOME": NSHomeDirectory(), "SHELL": shell, "TERM": "dumb"],
            folder: nil, timeout: 4)
        // An interactive shell can print a banner first, so the last real path wins.
        let path = outcome.output.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .last { $0.hasPrefix("/") && $0.hasSuffix("/\(name)") && isExecutable($0) }
        return path.map { AgentCLI(kind: kind, path: $0) }
    }

    /// An alias or a function of the same name answers `command -v` with its own text, not
    /// the path, so both are dropped first. They only go away inside this one shell.
    static func question(for name: String) -> String {
        "unalias \(name) 2>/dev/null; unset -f \(name) 2>/dev/null; command -v \(name)"
    }

    public func findAll() async -> [AgentCLI] {
        var found: [AgentCLI] = []
        for kind in AgentCLI.Kind.allCases {
            if let cli = await find(kind) { found.append(cli) }
        }
        return found
    }
}

public struct ProcessOutcome: Sendable, Equatable {
    public var exitCode: Int32
    public var output: String
    public var timedOut = false

    public init(exitCode: Int32, output: String, timedOut: Bool = false) {
        self.exitCode = exitCode
        self.output = output
        self.timedOut = timedOut
    }
}

public protocol ProcessRunning: Sendable {
    func run(
        executable: String, arguments: [String], input: String?, environment: [String: String],
        folder: URL?, timeout: TimeInterval
    ) async -> ProcessOutcome
}

/// Starts a real program, hands it `input`, and waits for what it prints.
public struct SystemProcess: ProcessRunning {
    public init() {}

    @concurrent
    public func run(
        executable: String, arguments: [String], input: String?, environment: [String: String],
        folder: URL?, timeout: TimeInterval
    ) async -> ProcessOutcome {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = folder
        let output = Pipe()
        let entry = Pipe()
        process.standardOutput = output
        // A warning must never read as part of the answer.
        process.standardError = FileHandle.nullDevice
        process.standardInput = input == nil ? FileHandle.nullDevice : entry
        do { try process.run() } catch {
            return ProcessOutcome(exitCode: -1, output: "")
        }
        if let input {
            try? entry.fileHandleForWriting.write(contentsOf: Data(input.utf8))
            try? entry.fileHandleForWriting.close()
        }
        let watchdog = Task {
            try await Task.sleep(for: .seconds(timeout))
            process.terminate()
            return true
        }
        // Reading to the end returns when the program closes its output, which is when it ends.
        let data = (try? output.fileHandleForReading.readToEnd()) ?? Data()
        process.waitUntilExit()
        watchdog.cancel()
        let timedOut = (try? await watchdog.value) ?? false
        return ProcessOutcome(
            exitCode: process.terminationStatus, output: String(decoding: data, as: UTF8.self),
            timedOut: timedOut)
    }
}
