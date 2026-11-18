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
        if let path { return AgentCLI(kind: kind, path: path) }
        // Last, so a copy the person installed themselves always wins.
        return Self.insideApps(kind).first(where: isExecutable).map { AgentCLI(kind: kind, path: $0) }
    }

    /// Copies that ship inside another app. The ChatGPT app carries Codex, so some people
    /// have it without ever installing the command.
    static func insideApps(_ kind: AgentCLI.Kind) -> [String] {
        guard kind == .codex else { return [] }
        let inside = "ChatGPT.app/Contents/Resources/codex-cli/bin/codex"
        return ["/Applications/\(inside)", "\(NSHomeDirectory())/Applications/\(inside)"]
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
    /// The end of what the program wrote as errors. Kept apart from `output`, so a warning
    /// never reads as part of the answer.
    public var errors = ""

    public init(exitCode: Int32, output: String, timedOut: Bool = false, errors: String = "") {
        self.exitCode = exitCode
        self.output = output
        self.timedOut = timedOut
        self.errors = errors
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
    /// How much of the program's error text is kept: the end holds the reason.
    static let errorsKept = 2_000
    /// Seconds a stopped program gets to tidy up before it is ended outright.
    static let grace = 3.0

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
        let errors = Pipe()
        let entry = Pipe()
        process.standardOutput = output
        process.standardError = errors
        process.standardInput = input == nil ? FileHandle.nullDevice : entry
        do { try process.run() } catch {
            return ProcessOutcome(exitCode: -1, output: "")
        }
        // Both pipes are read while the program runs. One left unread fills up and the
        // program waits on it for ever.
        let errorReading = errors.fileHandleForReading
        let errorText = Task.detached {
            let data = (try? errorReading.readToEnd()) ?? Data()
            return String(decoding: data.suffix(Self.errorsKept), as: UTF8.self)
        }
        if let input {
            // A long text is larger than the pipe holds, so it is handed over from the side.
            let writing = entry.fileHandleForWriting
            Task.detached {
                try? writing.write(contentsOf: Data(input.utf8))
                try? writing.close()
            }
        }
        let pid = process.processIdentifier
        let watchdog = Task.detached {
            try await Task.sleep(for: .seconds(timeout))
            // Listed before the program is told to stop: once it is gone its helpers
            // belong to nobody and cannot be found again.
            let family = [pid] + ProcessFamily.descendants(of: pid)
            family.forEach { kill($0, SIGTERM) }
            // Its own task: the program ending first must not cut the helpers' time short.
            await Task { try? await Task.sleep(for: .seconds(Self.grace)) }.value
            family.filter { kill($0, 0) == 0 }.forEach { kill($0, SIGKILL) }
            return true
        }
        // Reading to the end returns when the program closes its output, which is when it ends.
        let data = (try? output.fileHandleForReading.readToEnd()) ?? Data()
        process.waitUntilExit()
        watchdog.cancel()
        let timedOut = (try? await watchdog.value) ?? false
        return ProcessOutcome(
            exitCode: process.terminationStatus, output: String(decoding: data, as: UTF8.self),
            timedOut: timedOut, errors: await errorText.value)
    }
}

/// The programs a program started, and the ones those started.
enum ProcessFamily {
    static func descendants(of parent: pid_t) -> [pid_t] {
        var found: [pid_t] = []
        var waiting = [parent]
        while let next = waiting.popLast(), found.count < 500 {
            var children = [pid_t](repeating: 0, count: 256)
            let size = Int32(children.count * MemoryLayout<pid_t>.size)
            let count = Int(proc_listchildpids(next, &children, size))
            guard count > 0 else { continue }
            let real = children.prefix(min(count, children.count)).filter { $0 > 0 }
            found += real
            waiting += real
        }
        return found
    }
}
