import Foundation
import Testing

@testable import DotHearCore

private let dhaka = TimeZone(identifier: "Asia/Dhaka")!
/// 2026-11-16 10:22:14 in Dhaka.
private let monday = Date(timeIntervalSince1970: 1_794_802_934)

/// A scratch meetings folder with two meetings in it, removed when the test ends.
private final class Scratch {
    let folder = FileManager.default.temporaryDirectory
        .appending(path: "dothear-tests-\(UUID().uuidString)", directoryHint: .isDirectory)

    init() throws {
        let store = MeetingStore(folder: folder)
        var sync = Meeting(title: "Weekly sync", started: monday, duration: 1864, source: "Zoom")
        sync.hear(TranscriptLine(speaker: .them, text: "So the order form goes live Thursday.", start: 1442, isFinal: true))
        sync.hear(TranscriptLine(speaker: .me, text: "After the cutoff we offer store credit, not a refund.", start: 1461, isFinal: true))
        sync.hear(TranscriptLine(speaker: .them, text: "Good. Can you send me the draft?", start: 1503, isFinal: true))
        sync.markLatest()
        sync.summary = MeetingSummary(
            text: "The order form goes live on Thursday. Late orders get store credit.",
            actions: [ActionItem(text: "Send the draft to the team", owner: .me)],
            writer: "The local model")
        try store.save(sync)

        var café = Meeting(title: "Café pricing", started: monday.addingTimeInterval(-86_400), duration: 305)
        café.hear(TranscriptLine(speaker: .me, text: "We keep the café menu at the old price.", start: 12, isFinal: true))
        try store.save(café)

        try "# Shopping\n\n- milk\n".write(
            to: folder.appending(path: "Notes.md"), atomically: true, encoding: .utf8)
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    var reader: MeetingReader { MeetingReader(folder: folder, timeZone: dhaka) }
}

private func object(_ line: String?) -> [String: Any] {
    (try? JSONSerialization.jsonObject(with: Data((line ?? "").utf8))) as? [String: Any] ?? [:]
}

private func text(of reply: String?) -> String {
    let result = object(reply)["result"] as? [String: Any]
    return ((result?["content"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
}

private func isError(_ reply: String?) -> Bool {
    (object(reply)["result"] as? [String: Any])?["isError"] as? Bool ?? false
}

private func call(_ tool: String, _ arguments: [String: String] = [:]) -> String {
    let message: [String: Any] = [
        "jsonrpc": "2.0", "id": 7, "method": "tools/call",
        "params": ["name": tool, "arguments": arguments],
    ]
    return String(decoding: try! JSONSerialization.data(withJSONObject: message), as: UTF8.self)
}

struct MeetingReaderTests {
    @Test func theListIsNewestFirstAndSkipsOtherFiles() throws {
        let scratch = try Scratch()
        let listing = scratch.reader.list(now: monday.addingTimeInterval(86_400))
        #expect(listing.today == "2026-11-17")
        #expect(listing.meetings.map(\.id) == ["2026-11-16 Weekly sync", "2026-11-15 Café pricing"])
        #expect(listing.meetings[0].started == "2026-11-16T10:22:14+06:00")
        #expect(listing.meetings[0].duration == "31:04")
        #expect(listing.meetings[0].hasSummary)
        #expect(listing.meetings[1].hasSummary == false)
        #expect(listing.meetings[0].lines == 3)
    }

    @Test func aMeetingComesWithItsSummaryActionsAndMarks() throws {
        let scratch = try Scratch()
        let page = try scratch.reader.meeting(named: "2026-11-16 Weekly sync")
        #expect(page.summary == "The order form goes live on Thursday. Late orders get store credit.")
        #expect(page.summaryBy == "The local model")
        #expect(page.actionItems == [.init(text: "Send the draft to the team", owner: "Me", done: false)])
        #expect(page.markedMoments == ["[25:03] Them: Good. Can you send me the draft?"])
        #expect(page.transcript.hasPrefix("[24:02] Them: So the order form goes live Thursday.\n[24:21] Me:"))
    }

    @Test func aMeetingWithoutASummarySaysSo() throws {
        let scratch = try Scratch()
        let page = try scratch.reader.meeting(named: "café")
        #expect(page.title == "Café pricing")
        #expect(page.summary == nil)
        #expect(page.actionItems.isEmpty)
        #expect(!MeetingReader.text(for: page).contains("Summary"))
    }

    @Test func latestIsTheNewestAndAVagueNameIsRefused() throws {
        let scratch = try Scratch()
        #expect(try scratch.reader.meeting(named: "latest").title == "Weekly sync")
        #expect(throws: MeetingReader.Problem.self) { try scratch.reader.meeting(named: "2026-11") }
        #expect(throws: MeetingReader.Problem.self) { try scratch.reader.meeting(named: "standup") }
        #expect(throws: MeetingReader.Problem.self) {
            try MeetingReader(folder: scratch.folder.appending(path: "nowhere")).meeting(named: "latest")
        }
    }

    @Test func searchWantsEveryWordAndIgnoresCaseAndAccents() throws {
        let scratch = try Scratch()
        let credit = scratch.reader.search("CREDIT cutoff")
        #expect(credit.map(\.id) == ["2026-11-16 Weekly sync"])
        #expect(credit[0].lines == ["[24:21] Me: After the cutoff we offer store credit, not a refund."])
        #expect(credit[0].summary == nil)

        let cafe = scratch.reader.search("cafe")
        #expect(cafe.map(\.title) == ["Café pricing"])
        #expect(cafe[0].inTitle)

        #expect(scratch.reader.search("credit unicorn").isEmpty)
        #expect(scratch.reader.search("   ").isEmpty)
    }

    @Test func searchReadsSummariesAndActionItemsToo() throws {
        let scratch = try Scratch()
        let found = scratch.reader.search("late orders")
        #expect(found.first?.summary?.hasPrefix("The order form") == true)
        #expect(scratch.reader.search("team").first?.actionItems == ["Me: Send the draft to the team"])
    }

    @Test func aLongMeetingShowsItsFirstMatchesAndCountsTheRest() throws {
        let scratch = try Scratch()
        var long = Meeting(title: "Planning", started: monday.addingTimeInterval(3600))
        for index in 0..<20 {
            long.hear(TranscriptLine(speaker: .me, text: "Budget point \(index)", start: Double(index), isFinal: true))
        }
        try MeetingStore(folder: scratch.folder).save(long)
        let found = scratch.reader.search("budget")
        #expect(found[0].lines.count == MeetingReader.lineLimit)
        #expect(found[0].moreLines == 8)
        #expect(MeetingReader.text(for: found, query: "budget").contains("and 8 more lines"))
    }

    @Test func readingChangesNothingInTheFolder() throws {
        let scratch = try Scratch()
        func state() throws -> [String: Data] {
            var files: [String: Data] = [:]
            for url in try FileManager.default.contentsOfDirectory(at: scratch.folder, includingPropertiesForKeys: nil) {
                files[url.lastPathComponent] = try Data(contentsOf: url)
            }
            return files
        }
        let before = try state()
        _ = scratch.reader.list()
        _ = try scratch.reader.meeting(named: "latest")
        _ = scratch.reader.search("order")
        #expect(try state() == before)
    }

    @Test func theTerminalListHasOneRowAMeeting() throws {
        let scratch = try Scratch()
        let rows = MeetingReader.text(for: scratch.reader.list()).components(separatedBy: "\n")
        #expect(rows == [
            "2026-11-16 10:22  31:04     2026-11-16 Weekly sync",
            "2026-11-15 10:22  5:05      2026-11-15 Café pricing",
        ])
        #expect(MeetingReader.text(for: .init(today: "2026-11-17", meetings: [])) == "No meetings yet.")
    }
}

struct AgentAccessTests {
    @Test func nothingChosenMeansAgentsStayOut() {
        let domain = "com.dothear.tests.\(UUID().uuidString)"
        let access = AgentAccess(domain: domain)
        #expect(access.folder == MeetingStore.defaultFolder)
        #expect(access.keepsOnThisMac == false)
        #expect(access.letsAgentsRead == false)
        #expect(access.refusal?.contains("Summaries") == true)
    }

    @Test func theSavedChoicesAreRead() {
        let domain = "com.dothear.tests.\(UUID().uuidString)"
        let saved = UserDefaults(suiteName: domain)!
        defer { saved.removePersistentDomain(forName: domain) }
        saved.set("/tmp/some meetings", forKey: AgentAccess.folderKey)
        saved.set(true, forKey: AgentAccess.agentsKey)
        let access = AgentAccess(domain: domain)
        #expect(access.folder.path == "/tmp/some meetings")
        #expect(access.refusal == nil)
    }

    @Test func theLockWinsOverTheSwitch() {
        let folder = URL(filePath: "/tmp")
        #expect(AgentAccess(folder: folder, keepsOnThisMac: true, letsAgentsRead: true).refusal?.contains("Privacy") == true)
        #expect(AgentAccess(folder: folder, keepsOnThisMac: false, letsAgentsRead: true).refusal == nil)
    }
}

struct MCPServerTests {
    private func server(_ scratch: Scratch, lock: Bool = false, on: Bool = true, log: ConnectionLog) -> MCPServer {
        let folder = scratch.folder
        return MeetingTools.server(
            version: "1.0.0",
            access: { AgentAccess(folder: folder, keepsOnThisMac: lock, letsAgentsRead: on) },
            log: log)
    }

    private func scratchLog() -> ConnectionLog {
        ConnectionLog(file: FileManager.default.temporaryDirectory.appending(path: "dothear-log-\(UUID().uuidString).json"))
    }

    @Test func itIntroducesItselfAndListsThreeReadOnlyTools() throws {
        var server = server(try Scratch(), log: scratchLog())
        let hello = object(server.handle(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","clientInfo":{"name":"claude-code","version":"2"}}}"#))
        let result = hello["result"] as? [String: Any]
        #expect(result?["protocolVersion"] as? String == "2025-06-18")
        #expect((result?["serverInfo"] as? [String: Any])?["name"] as? String == "dothear")
        #expect(server.client == "claude-code")
        #expect(server.handle(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil)

        let listed = object(server.handle(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#))
        let tools = (listed["result"] as? [String: Any])?["tools"] as? [[String: Any]] ?? []
        #expect(tools.compactMap { $0["name"] as? String } == ["list_meetings", "get_meeting", "search_meetings"])
    }

    @Test func anAgentCanFindWhatWasDecided() throws {
        let scratch = try Scratch()
        let log = scratchLog()
        var server = server(scratch, log: log)
        _ = server.handle(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"claude-code"}}}"#)

        #expect(text(of: server.handle(call("list_meetings"))).contains("2026-11-16 Weekly sync"))
        let meeting = server.handle(call("get_meeting", ["meeting": "2026-11-16 Weekly sync"]))
        #expect(text(of: meeting).contains("store credit, not a refund"))
        #expect(!isError(meeting))
        #expect(text(of: server.handle(call("search_meetings", ["query": "refund"]))).contains("[24:21] Me:"))

        let entry = try #require(log.entries().first)
        #expect(entry.through == "MCP")
        #expect(entry.to == "claude-code")
        #expect(entry.times == 3)
    }

    @Test func theLockTurnsEveryToolAwayAndNothingIsLogged() throws {
        let log = scratchLog()
        var server = server(try Scratch(), lock: true, log: log)
        for request in [call("list_meetings"), call("get_meeting", ["meeting": "latest"]), call("search_meetings", ["query": "order"])] {
            let reply = server.handle(request)
            #expect(isError(reply))
            #expect(text(of: reply).contains("keeping everything on this Mac"))
            #expect(!text(of: reply).contains("order form"))
        }
        #expect(log.entries().isEmpty)
    }

    @Test func agentsStayOutUntilThePersonLetsThemIn() throws {
        let log = scratchLog()
        var server = server(try Scratch(), on: false, log: log)
        let reply = server.handle(call("list_meetings"))
        #expect(isError(reply))
        #expect(text(of: reply).contains("Settings, Summaries"))
        #expect(log.entries().isEmpty)
    }

    @Test func aBadCallIsAnsweredNotCrashedOn() throws {
        let log = scratchLog()
        var server = server(try Scratch(), log: log)
        #expect(isError(server.handle(call("get_meeting"))))
        #expect(isError(server.handle(call("get_meeting", ["meeting": "standup"]))))
        #expect((object(server.handle(call("delete_meeting")))["error"] as? [String: Any])?["code"] as? Int == -32602)
        #expect((object(server.handle("not json"))["error"] as? [String: Any])?["code"] as? Int == -32700)
        #expect(log.entries().isEmpty)
    }
}
