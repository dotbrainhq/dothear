import Darwin
import DotHearCore
import Foundation

// dothear: dotHear's command line. It reads the meetings dotHear saved as Markdown files,
// in the folder chosen in the app. It never changes a meeting and never opens a connection.

let arguments = Array(CommandLine.arguments.dropFirst())
let asJSON = arguments.contains("--json")
let words = arguments.filter { !$0.hasPrefix("--") }

let help = """
    dothear: read the meetings dotHear saved on this Mac.

    Usage:
      dothear list              Every meeting, newest first
      dothear show <meeting>    One meeting: summary, action items and transcript.
                                <meeting> is a name from the list, part of one, or "latest"
      dothear search <words>    The meetings and lines that hold every word
      dothear mcp               Let an agent ask for the same three over MCP (stdio)
      dothear --version

    Add --json to list, show or search for JSON output.
    """

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("dothear: \(message)\n".utf8))
    exit(1)
}

/// Prints an answer the way the person's choices allow: with personal data swapped when
/// they asked for that in Settings, Privacy.
func emit<T: Encodable>(_ value: T, to access: AgentAccess, _ text: () -> String) {
    if asJSON {
        let answer = MeetingTools.shown(MeetingTools.json(value, pretty: true), to: access, pretty: true)
        FileHandle.standardOutput.write(answer + Data("\n".utf8))
    } else if access.removesPersonalData {
        var personal = PersonalData()
        print(personal.hide(text()))
    } else {
        print(text())
    }
}

func version() -> String {
    Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
}

/// The app's saved choices. A Debug build can be pointed at a scratch set, so trying the
/// command never touches the real ones.
func access() -> AgentAccess {
    #if DEBUG
        if let scratch = ProcessInfo.processInfo.environment["DOTHEAR_DEFAULTS"], !scratch.isEmpty {
            return AgentAccess(domain: scratch)
        }
    #endif
    return AgentAccess()
}

/// The choices, once reading is allowed. The command cannot tell a person from an agent
/// with a shell, so list, show and search stop where `dothear mcp` stops.
func allowed() -> AgentAccess {
    let choices = access()
    if let refusal = choices.refusal { fail(refusal) }
    return choices
}

/// The connections list the app shows. A scratch set of choices can name a scratch list.
func connections() -> ConnectionLog {
    #if DEBUG
        if let scratch = ProcessInfo.processInfo.environment["DOTHEAR_DEFAULTS"],
            let path = UserDefaults(suiteName: scratch)?.string(forKey: "connectionsFile")
        {
            return ConnectionLog(file: URL(filePath: path))
        }
    #endif
    return ConnectionLog()
}

if let stray = arguments.first(where: { $0.hasPrefix("--") && !["--json", "--version"].contains($0) }) {
    fail("Unknown option \"\(stray)\". Run dothear help.")
}

switch words.first {
case nil where arguments.contains("--version"):
    print("dothear \(version())")

case nil, "help":
    print(help)

case "list":
    let choices = allowed()
    let listing = MeetingReader(folder: choices.folder).list()
    emit(listing, to: choices) { MeetingReader.text(for: listing) }

case "show":
    guard words.count > 1 else { fail("Which meeting? For example: dothear show latest") }
    let choices = allowed()
    do {
        let page = try MeetingReader(folder: choices.folder)
            .meeting(named: words.dropFirst().joined(separator: " "))
        emit(page, to: choices) { MeetingReader.text(for: page) }
    } catch {
        fail("\(error)")
    }

case "search":
    guard words.count > 1 else { fail("Search for what? For example: dothear search pricing") }
    let query = words.dropFirst().joined(separator: " ")
    let choices = allowed()
    let found = MeetingReader(folder: choices.folder).search(query)
    emit(found, to: choices) { MeetingReader.text(for: found, query: query) }

case "mcp":
    // stdio: requests on standard input, one per line; replies on standard output, one per line.
    var server = MeetingTools.server(version: version(), access: { access() }, log: connections())
    while let line = readLine(strippingNewline: true) {
        guard !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            let reply = server.handle(line)
        else { continue }
        FileHandle.standardOutput.write(Data((reply + "\n").utf8))
    }

default:
    fail("Unknown command \"\(words[0])\". Run dothear help.")
}
