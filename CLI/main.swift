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

func emit<T: Encodable>(_ value: T, _ text: () -> String) {
    if asJSON {
        FileHandle.standardOutput.write(MeetingTools.json(value, pretty: true) + Data("\n".utf8))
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

switch words.first {
case nil where arguments.contains("--version"):
    print("dothear \(version())")

case nil, "help":
    print(help)

case "list":
    let listing = MeetingReader(folder: access().folder).list()
    emit(listing) { MeetingReader.text(for: listing) }

case "show":
    guard words.count > 1 else { fail("Which meeting? For example: dothear show latest") }
    do {
        let page = try MeetingReader(folder: access().folder)
            .meeting(named: words.dropFirst().joined(separator: " "))
        emit(page) { MeetingReader.text(for: page) }
    } catch {
        fail("\(error)")
    }

case "search":
    guard words.count > 1 else { fail("Search for what? For example: dothear search pricing") }
    let query = words.dropFirst().joined(separator: " ")
    let found = MeetingReader(folder: access().folder).search(query)
    emit(found) { MeetingReader.text(for: found, query: query) }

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
