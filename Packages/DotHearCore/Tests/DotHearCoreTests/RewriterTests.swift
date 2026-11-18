import Foundation
import Testing

@testable import DotHearCore

/// Remembers how it was started and answers with a fixed outcome.
private final class FakeProcess: ProcessRunning, @unchecked Sendable {
    let outcome: ProcessOutcome
    private(set) var arguments: [String] = []
    private(set) var input: String?
    private(set) var folder: URL?

    init(_ outcome: ProcessOutcome) { self.outcome = outcome }

    func run(
        executable: String, arguments: [String], input: String?, environment: [String: String],
        folder: URL?, timeout: TimeInterval
    ) async -> ProcessOutcome {
        self.arguments = arguments
        self.input = input
        self.folder = folder
        return outcome
    }
}

struct RewriterTests {
    private let skill = Skill(id: "s.md", name: "Chat", instructions: "No sign-off.")

    private func rewriter(_ kind: AgentCLI.Kind, _ process: FakeProcess) -> Rewriter {
        Rewriter(cli: AgentCLI(kind: kind, path: "/bin/agent"), process: process)
    }

    @Test func claudeGetsTheSkillAsItsRulesAndNoTools() async throws {
        let process = FakeProcess(ProcessOutcome(exitCode: 0, output: "Thanks for waiting.\n"))
        let text = try await rewriter(.claude, process).rewrite("um thanks for waiting", with: skill)
        #expect(text == "Thanks for waiting.")
        #expect(process.input == "um thanks for waiting")
        #expect(process.arguments.contains { $0.contains("No sign-off.") })
        let tools = try #require(process.arguments.firstIndex(of: "--tools"))
        #expect(process.arguments[tools + 1] == "")
        #expect(process.folder?.lastPathComponent == "dotHear-engine")
    }

    @Test func codexGetsRulesAndSpeechTogether() async throws {
        let process = FakeProcess(ProcessOutcome(exitCode: 0, output: "Done."))
        _ = try await rewriter(.codex, process).rewrite("hello there", with: skill)
        #expect(process.input?.contains("No sign-off.") == true)
        #expect(process.input?.hasSuffix("Speech:\nhello there") == true)
        #expect(process.arguments.contains("read-only"))
        // Nothing of the person's own Codex setup takes part, and the prompt still comes last.
        for setting in ["features.hooks=false", "mcp_servers={}", "project_doc_max_bytes=0"] {
            let at = try #require(process.arguments.firstIndex(of: setting))
            #expect(process.arguments[at - 1] == "-c")
        }
        #expect(process.arguments.last == "-")
    }

    @Test func copilotGetsNoToolsAndItsLastMessageIsTheAnswer() async throws {
        let lines = [
            #"{"type":"assistant.message_delta","data":{"deltaContent":"Tha"}}"#,
            #"{"type":"assistant.message","data":{"content":"Let me think.","toolRequests":[]}}"#,
            #"{"type":"assistant.message","data":{"content":"Thanks for waiting."}}"#,
            #"{"type":"result","sessionId":"s","exitCode":0}"#,
        ]
        let process = FakeProcess(ProcessOutcome(exitCode: 0, output: lines.joined(separator: "\n")))
        let text = try await rewriter(.copilot, process).rewrite("um thanks for waiting", with: skill)
        #expect(text == "Thanks for waiting.")
        #expect(process.input?.contains("No sign-off.") == true)
        #expect(process.input?.hasSuffix("Speech:\num thanks for waiting") == true)
        #expect(process.arguments.contains("--available-tools=view"))
        for kind in ["shell", "write", "read", "url", "memory"] {
            #expect(process.arguments.contains("--deny-tool=\(kind)"))
        }
        // Nothing that hands Copilot a permission is ever passed.
        #expect(!process.arguments.contains { $0.hasPrefix("--allow") || $0 == "--yolo" })
    }

    @Test func copilotWithNoMessageIsNoAnswer() async {
        let process = FakeProcess(
            ProcessOutcome(exitCode: 0, output: #"{"type":"result","sessionId":"s","exitCode":0}"#))
        await #expect(throws: Rewriter.Failed(.noAnswer)) {
            try await rewriter(.copilot, process).rewrite("x", with: skill)
        }
    }

    @Test func piGetsTheRulesApartAndNoTools() async throws {
        let process = FakeProcess(ProcessOutcome(exitCode: 0, output: "Thanks for waiting.\n"))
        let text = try await rewriter(.pi, process).rewrite("um thanks for waiting", with: skill)
        #expect(text == "Thanks for waiting.")
        #expect(process.input == "um thanks for waiting")
        let rules = try #require(process.arguments.firstIndex(of: "--system-prompt"))
        #expect(process.arguments[rules + 1].contains("No sign-off."))
        for flag in ["--print", "--no-tools", "--no-session", "--no-context-files", "--no-mcp"] {
            #expect(process.arguments.contains(flag))
        }
    }

    @Test func theReadOnlyToolsNeverGetAPermission() async throws {
        let expected: [(AgentCLI.Kind, [String])] = [
            (.cursor, ["-p", "--mode", "ask"]),
            (.droid, ["exec", "--only-tools", "Read"]),
            (.qwen, ["--approval-mode", "plan", "shell,write,edit", "--safe-mode"]),
        ]
        let grants = ["--yolo", "--force", "-f", "--auto", "--allow-all", "--skip-permissions-unsafe"]
        for (kind, wanted) in expected {
            let process = FakeProcess(ProcessOutcome(exitCode: 0, output: "Thanks for waiting."))
            let text = try await rewriter(kind, process).rewrite("um thanks for waiting", with: skill)
            #expect(text == "Thanks for waiting.")
            for argument in wanted { #expect(process.arguments.contains(argument)) }
            #expect(!process.arguments.contains { grants.contains($0) })
            #expect(kind.canReadFiles)
            // The rules reach the tool, apart when it takes them apart and else before the speech.
            let said = process.arguments.joined(separator: " ") + (process.input ?? "")
            #expect(said.contains("No sign-off."))
            #expect(process.input?.hasSuffix("um thanks for waiting") == true)
        }
        #expect(AgentCLI.Kind.allCases.filter(\.canReadFiles) == [.cursor, .droid, .qwen])
    }

    @Test func cursorIsLookedForByItsOwnCommandName() async {
        let locator = AgentLocator(
            folders: ["/a"], isExecutable: { $0 == "/a/cursor-agent" },
            process: FakeProcess(ProcessOutcome(exitCode: 1, output: "")))
        #expect(await locator.find(.cursor)?.path == "/a/cursor-agent")
    }

    @Test func aFailedOrSilentAgentThrows() async {
        for outcome in [
            ProcessOutcome(exitCode: 1, output: "Thanks."),
            ProcessOutcome(exitCode: 0, output: "  \n"),
            ProcessOutcome(exitCode: 0, output: "Thanks.", timedOut: true),
        ] {
            await #expect(throws: Rewriter.Failed.self) {
                try await rewriter(.claude, FakeProcess(outcome)).rewrite("x", with: skill)
            }
        }
    }

    @Test func aFailureCarriesTheToolsOwnReason() async {
        let cases: [(ProcessOutcome, Rewriter.Failed.Reason)] = [
            (ProcessOutcome(exitCode: 1, output: "Not logged in · Please run /login"), .notSignedIn),
            (
                ProcessOutcome(
                    exitCode: 1, output: "",
                    errors: "ERROR: unexpected status 401 Unauthorized: Missing bearer"),
                .notSignedIn
            ),
            (
                ProcessOutcome(
                    exitCode: 1, output: "",
                    errors: "Error: Authentication required. Please run 'agent login' first"),
                .notSignedIn
            ),
            (ProcessOutcome(exitCode: 1, output: "", errors: "You've hit your usage limit."), .limitReached),
            (ProcessOutcome(exitCode: 1, output: "Prompt is too long"), .tooLong),
            (ProcessOutcome(exitCode: 1, output: "", errors: "boom"), .noAnswer),
            (ProcessOutcome(exitCode: 0, output: "Thanks.", timedOut: true), .tookTooLong),
        ]
        for (outcome, reason) in cases {
            await #expect(throws: Rewriter.Failed(reason)) {
                try await rewriter(.codex, FakeProcess(outcome)).rewrite("x", with: skill)
            }
        }
    }

    @Test func aGoodAnswerThatNamesALimitIsStillAnAnswer() async throws {
        let process = FakeProcess(ProcessOutcome(exitCode: 0, output: "We hit the usage limit twice."))
        #expect(try await rewriter(.claude, process).rewrite("x", with: skill)
            == "We hit the usage limit twice.")
    }

    @Test func stripsFencesAndQuotesAroundTheAnswer() {
        #expect(Rewriter.clean("```\nHi there.\n```") == "Hi there.")
        #expect(Rewriter.clean("```text\nHi there.\n```\n") == "Hi there.")
        #expect(Rewriter.clean("\"Hi there.\"") == "Hi there.")
        #expect(Rewriter.clean("“Hi there.”") == "Hi there.")
        #expect(Rewriter.clean("\"Hi\" and \"bye\"") == "\"Hi\" and \"bye\"")
        #expect(Rewriter.clean("  Hi there. \n") == "Hi there.")
    }
}

struct AgentLocatorTests {
    @Test func findsAToolInTheUsualFolders() async {
        let locator = AgentLocator(
            folders: ["/a", "/b"], isExecutable: { $0 == "/b/codex" },
            process: FakeProcess(ProcessOutcome(exitCode: 1, output: "")))
        #expect(await locator.find(.codex) == AgentCLI(kind: .codex, path: "/b/codex"))
        #expect(await locator.find(.claude) == nil)
    }

    @Test func asksTheLoginShellWhenTheFoldersDoNotHaveIt() async {
        let locator = AgentLocator(
            folders: [], isExecutable: { $0 == "/n/bin/codex" },
            process: FakeProcess(ProcessOutcome(exitCode: 0, output: "banner\n/n/bin/codex\n")))
        #expect(await locator.find(.codex)?.path == "/n/bin/codex")
        #expect(await locator.findAll().map(\.kind) == [.codex])
    }

    @Test func oneShellAnswersForEveryMissingTool() async {
        let shell = FakeProcess(ProcessOutcome(exitCode: 0, output: "/n/bin/pi\n/n/bin/copilot\n"))
        let locator = AgentLocator(
            folders: ["/a"],
            isExecutable: { ["/a/claude", "/n/bin/pi", "/n/bin/copilot"].contains($0) }, process: shell)
        #expect(await locator.findAll().map(\.kind) == [.claude, .copilot, .pi])
        #expect(AgentCLI.Kind.allCases.count == 7)
        // Asked once, and only about the tools the folders did not have.
        let question = shell.arguments.last ?? ""
        #expect(question.contains("command -v pi") && question.contains("command -v copilot"))
        #expect(!question.contains("command -v claude"))
    }

    @Test func findsCodexInsideTheChatGPTAppWhenNothingElseHasIt() async {
        let inApp = "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex"
        let missing = FakeProcess(ProcessOutcome(exitCode: 1, output: ""))
        let onlyApp = AgentLocator(folders: ["/a"], isExecutable: { $0 == inApp }, process: missing)
        #expect(await onlyApp.find(.codex)?.path == inApp)
        #expect(await onlyApp.find(.claude) == nil)
        let both = AgentLocator(
            folders: ["/a"], isExecutable: { $0 == inApp || $0 == "/a/codex" }, process: missing)
        #expect(await both.find(.codex)?.path == "/a/codex")
    }

    @Test func theShellQuestionGetsPastAnAliasOrAFunction() async throws {
        let shell = try #require(["/bin/zsh", "/bin/bash"].first {
            FileManager.default.isExecutableFile(atPath: $0)
        })
        for hidden in ["alias ls='ls -G'", "ls() { command ls \"$@\"; }"] {
            let outcome = await SystemProcess().run(
                executable: shell,
                arguments: ["-c", "\(hidden)\n\(AgentLocator.question(for: "ls"))"],
                input: nil, environment: ["PATH": "/bin:/usr/bin"], folder: nil, timeout: 4)
            #expect(outcome.output.trimmingCharacters(in: .whitespacesAndNewlines) == "/bin/ls")
        }
    }
}

struct SystemProcessTests {
    private func run(_ script: String, input: String? = nil, timeout: TimeInterval = 10) async
        -> ProcessOutcome
    {
        await SystemProcess().run(
            executable: "/bin/sh", arguments: ["-c", script], input: input,
            environment: ["PATH": "/bin:/usr/bin"], folder: nil, timeout: timeout)
    }

    @Test func keepsErrorsApartFromTheAnswer() async {
        let outcome = await run("echo answer; echo 'Not logged in' >&2; exit 3")
        #expect(outcome.exitCode == 3)
        #expect(outcome.output == "answer\n")
        #expect(outcome.errors == "Not logged in\n")
    }

    @Test func aLongTextAndLoudErrorsDoNotJamThePipes() async {
        let text = String(repeating: "word ", count: 60_000)
        let outcome = await run("yes error | head -c 300000 >&2; cat", input: text)
        #expect(outcome.output == text)
        #expect(outcome.errors.count == SystemProcess.errorsKept)
    }

    @Test func aTimeoutStopsTheHelpersToo() async {
        // An odd length nobody else sleeps for, so the helper can be looked up by it.
        let nap = "71.\(Int.random(in: 100_000...999_999))"
        let outcome = await run("sleep \(nap) & sleep \(nap); wait", timeout: 1)
        #expect(outcome.timedOut)
        let left = await run("pgrep -f 'sleep \(nap)' | wc -l")
        #expect(left.output.trimmingCharacters(in: .whitespacesAndNewlines) == "0")
    }
}
