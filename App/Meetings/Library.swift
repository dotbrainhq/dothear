import AppKit
import DotHearCore
import SwiftUI

/// The saved meetings: the folder they live in, the list, and the one being read.
@Observable
final class Library {
    static let folderKey = AgentAccess.folderKey

    private(set) var store: MeetingStore
    private(set) var meetings: [MeetingStore.Saved] = []
    /// Set when a file could not be written, moved or removed. Shown once, in plain words.
    var trouble: String?
    var selection: URL?
    /// True while the main window shows the meeting being heard instead of a saved one.
    var showsLive = false
    /// True while one saved meeting is the page; false on a list.
    var isReading = false
    /// True while the page is the list of every meeting; false on home.
    var showsAll = false
    /// The small model that checks for the person's own words: fine, on its way, or it failed.
    enum WordModel: Equatable { case ready, downloading, failed }
    private(set) var wordModel = WordModel.ready
    /// The meetings a writer is reading right now.
    private(set) var beingSummarized: Set<URL> = []
    /// Why the last try at a summary failed, per meeting.
    private(set) var summaryTrouble: [URL: SummaryTrouble] = [:]
    /// The meetings already put to the local model for a topic, so one it will not name
    /// is asked once, not on every reload.
    private var askedForTopic: Set<URL> = []
    private var isNaming = false
    struct SummaryTrouble: Equatable {
        let title: String
        let text: String
        /// An agent was asked, so the local model is another way to get the summary.
        let byAgent: Bool
    }
    var query = "" {
        didSet { keepSelectionInView() }
    }

    /// Told the new folder when the person picks another one for their meetings.
    var onFolderChanged: ((URL) -> Void)?

    init() {
        store = MeetingStore(folder: Self.chosenFolder)
        reload()
    }

    /// The meetings folder the person picked, or the one in Documents until they pick.
    static var chosenFolder: URL {
        UserDefaults.standard.string(forKey: folderKey)
            .map { URL(filePath: $0, directoryHint: .isDirectory) } ?? MeetingStore.defaultFolder
    }

    /// Where skills or templates are kept: in a folder of that name beside the meetings.
    /// When the meetings folder has none yet, the files from the earlier place are copied
    /// in. Nothing is moved or removed, and a copy that fails just leaves the folder empty.
    static func companion(_ name: String, of meetings: URL, from earlier: URL? = nil) -> URL {
        let folder = meetings.appending(path: name, directoryHint: .isDirectory)
        let files = FileManager.default
        let source =
            earlier ?? MeetingStore.defaultFolder.appending(path: name, directoryHint: .isDirectory)
        if source.standardizedFileURL != folder.standardizedFileURL,
            !files.fileExists(atPath: folder.path), files.fileExists(atPath: source.path)
        {
            try? files.createDirectory(at: meetings, withIntermediateDirectories: true)
            try? files.copyItem(at: source, to: folder)
        }
        return folder
    }

    /// The meetings the search lets through: a match in the title or in anything said.
    var shown: [MeetingStore.Saved] {
        let wanted = query.trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return meetings }
        return meetings.filter { saved in
            saved.meeting.title.range(of: wanted, options: Meeting.searchOptions) != nil
                || saved.meeting.lines.contains {
                    $0.text.range(of: wanted, options: Meeting.searchOptions) != nil
                }
        }
    }

    var selected: MeetingStore.Saved? {
        shown.first { $0.url == selection }
    }

    /// The meeting that fills the window. The search on the home page does not hide it.
    var reading: MeetingStore.Saved? {
        isReading ? meetings.first { $0.url == selection } : nil
    }

    func open(_ url: URL) {
        selection = url
        showsLive = false
        isReading = true
    }

    func reload(select url: URL? = nil) {
        read()
        if let url {
            selection = url
            isReading = true
        }
        keepSelectionInView()
        nameUntitled()
    }

    /// Gives each meeting with no title of its own a few words on what it was about, one
    /// at a time. Always the local model: nothing leaves this Mac for a row's title.
    private func nameUntitled() {
        guard !isNaming else { return }
        isNaming = true
        Task {
            defer { isNaming = false }
            while let saved = meetings.first(where: { $0.meeting.wantsTopic && !askedForTopic.contains($0.url) }) {
                askedForTopic.insert(saved.url)
                guard let topic = await Summarizer(writer: LocalWriter()).topic(of: saved.meeting),
                    let fresh = meetings.first(where: { $0.url == saved.url })?.meeting, fresh.wantsTopic,
                    let written = try? store.save(fresh.with(topic: topic), replacing: saved.url)
                else { continue }
                let (kept, wasReading) = (selection, isReading)
                read()
                if kept == saved.url { selection = written }
                isReading = wasReading
            }
        }
    }

    /// Reads the folder, and gives each meeting with no title of its own the name carried
    /// from a call with the same people.
    private func read() {
        var all = store.all()
        let carriers = all.map(\.meeting).filter(\.carries)
        if !carriers.isEmpty {
            for index in all.indices {
                all[index].meeting.carried = all[index].meeting.carriedName(from: carriers)
            }
        }
        meetings = all
    }

    /// Names a meeting. With `carrying`, calls with mostly the same people take the name
    /// too. An empty name gives the meeting back the title it started with.
    func rename(_ saved: MeetingStore.Saved, to title: String, carrying: Bool = false) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var meeting = saved.meeting
        if title.isEmpty {
            guard !meeting.isUntitled else { return }
            meeting.title = Meeting.defaultTitle(source: meeting.source)
            meeting.carries = false
        } else {
            // The field shows the listed title, so Return on it untouched changes nothing.
            if meeting.isUntitled, title == meeting.listedTitle { return }
            let carries = carrying && meeting.canCarry
            guard title != meeting.title || carries != meeting.carries else { return }
            meeting.title = title
            meeting.carries = carries
        }
        write(meeting, over: saved.url, failing: "The meeting could not be renamed.")
    }

    /// How many saved calls would take a name carried from this one.
    func callsLike(_ saved: MeetingStore.Saved) -> Int {
        meetings.count { $0.url != saved.url && $0.meeting.isUntitled && $0.meeting.isSameCall(as: saved.meeting) }
    }

    func setMarked(_ isMarked: Bool, line: TranscriptLine.ID, in saved: MeetingStore.Saved) {
        var meeting = saved.meeting
        meeting.setMarked(isMarked, line: line)
        write(meeting, over: saved.url, failing: "The mark could not be saved.")
    }

    func setName(
        _ name: String?, line: TranscriptLine.ID, andUnnamed: Bool, in saved: MeetingStore.Saved
    ) {
        var meeting = saved.meeting
        meeting.setName(name, line: line, andUnnamed: andUnnamed)
        write(meeting, over: saved.url, failing: "The name could not be saved.")
    }

    func moveToTrash(_ saved: MeetingStore.Saved) {
        do {
            try store.moveToTrash(saved.url)
            isReading = false
            reload()
        } catch {
            trouble = "The meeting could not be moved to the Trash."
        }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = store.folder
        panel.prompt = "Use this folder"
        panel.message = "Meetings are saved here as plain Markdown files."
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        UserDefaults.standard.set(folder.path, forKey: Self.folderKey)
        store = MeetingStore(folder: folder)
        selection = nil
        reload()
        onFolderChanged?(folder)
    }

    func showFolder() {
        try? FileManager.default.createDirectory(
            at: store.folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(store.folder)
    }

    // MARK: Summaries

    /// Asks the writer for a summary, in the template's shape, and saves it into the
    /// meeting's file.
    func summarize(_ url: URL, with writer: any Writing, template: SummaryTemplate = .standard) {
        guard !beingSummarized.contains(url),
            let meeting = meetings.first(where: { $0.url == url })?.meeting
        else { return }
        beingSummarized.insert(url)
        summaryTrouble[url] = nil
        Task {
            defer { beingSummarized.remove(url) }
            do {
                let summary = try await Summarizer(writer: writer, template: template).summarize(meeting)
                // Read again: a mark may have changed while the writer worked, and a meeting
                // renamed or deleted meanwhile is left alone.
                guard var fresh = meetings.first(where: { $0.url == url })?.meeting else { return }
                fresh.summary = summary
                if let topic = summary.topic { fresh.topic = topic }
                write(fresh, over: url, failing: "The summary could not be saved.", keepingSelection: true)
            } catch {
                summaryTrouble[url] = Self.trouble(
                    with: writer.name, byAgent: writer.sendsTo != nil,
                    reason: (error as? Rewriter.Failed)?.reason ?? .noAnswer)
            }
        }
    }

    static func trouble(
        with name: String, byAgent: Bool, reason: Rewriter.Failed.Reason = .noAnswer
    ) -> SummaryTrouble {
        let saved = "Your transcript is saved and complete."
        let (cause, advice) =
            switch reason {
            case .notSignedIn:
                ("\(name) is not signed in", " Sign in to \(name) in Terminal, then try again.")
            case .limitReached: ("\(name) has reached its usage limit", " Try again later.")
            case .tooLong: ("This meeting is too long for \(name)", "")
            case .tookTooLong:
                ("\(name) took too long", " Check that this Mac is online, then try again.")
            case .noAnswer: ("\(name) did not answer", " Check that \(name) is signed in and online.")
            }
        return byAgent
            ? SummaryTrouble(
                title: "\(cause), so there is no summary yet", text: saved + advice, byAgent: true)
            : SummaryTrouble(
                title: "The summary was not written",
                text: "The local model could not write it. Your transcript is saved and complete.",
                byAgent: false)
    }

    #if DEBUG
        /// `-summaryTrouble agent|local|notSignedIn|limit|tooLong|slow` draws the block without
        /// asking any writer.
        func rehearseSummaryTrouble() {
            guard let kind = UserDefaults.standard.string(forKey: "summaryTrouble"),
                let url = selection
            else { return }
            let reasons: [String: Rewriter.Failed.Reason] = [
                "notSignedIn": .notSignedIn, "limit": .limitReached, "tooLong": .tooLong,
                "slow": .tookTooLong,
            ]
            summaryTrouble[url] = Self.trouble(
                with: "Claude Code", byAgent: kind != "local", reason: reasons[kind] ?? .noAnswer)
        }
    #endif

    func setDone(_ isDone: Bool, action index: Int, in saved: MeetingStore.Saved) {
        var meeting = saved.meeting
        guard meeting.summary?.actions.indices.contains(index) == true else { return }
        meeting.summary?.actions[index].isDone = isDone
        write(meeting, over: saved.url, failing: "The action item could not be saved.")
    }

    // MARK: The word list

    /// A plain text file beside the meetings, so it is as much the person's as they are.
    var wordsFile: URL { store.folder.appending(path: WordList.fileName) }

    var words: [String] {
        (try? String(contentsOf: wordsFile, encoding: .utf8)).map(WordList.words(in:)) ?? []
    }

    /// Opens the word list in the person's own text editor. The first time, it asks before
    /// fetching the model that does the checking: dotHear downloads nothing unasked.
    func editWords(asking questions: Questions) {
        guard needsWordModel else { return openWords() }
        let megabytes = ModelStore.approximateWordModelBytes / 1_000_000
        questions.ask(
            "Download the word model?",
            message:
                "dotHear checks your word list with a second, smaller model. It is about \(megabytes) MB, downloads once, and runs on this Mac only.",
            action: "Download", cancel: "Not now"
        ) { [self] in
            downloadWordModel()
            openWords()
        }
    }

    /// True until the model that checks the word list is here or on its way.
    var needsWordModel: Bool { !ModelStore().isWordModelDownloaded && wordModel != .downloading }

    private func openWords() {
        do {
            if !FileManager.default.fileExists(atPath: wordsFile.path) {
                try FileManager.default.createDirectory(
                    at: store.folder, withIntermediateDirectories: true)
                try WordList.starter.write(to: wordsFile, atomically: true, encoding: .utf8)
            }
            NSWorkspace.shared.open(wordsFile)
        } catch {
            trouble = "The word list could not be created."
        }
    }

    /// Writes the word list from Settings. False when the file could not be written.
    func saveWords(_ text: String) -> Bool {
        do {
            try FileManager.default.createDirectory(
                at: store.folder, withIntermediateDirectories: true)
            try text.write(to: wordsFile, atomically: true, encoding: .utf8)
            return true
        } catch {
            trouble = "The word list could not be saved."
            return false
        }
    }

    func downloadWordModel() {
        wordModel = .downloading
        Task {
            do {
                try await ModelStore().downloadWordModel()
                wordModel = .ready
            } catch {
                wordModel = .failed
            }
        }
    }

    private func write(
        _ meeting: Meeting, over url: URL, failing words: String, keepingSelection: Bool = false
    ) {
        do {
            // The lines get new identities when read back, so keep the same one selected by file.
            // A summary that arrives while another meeting is open must not pull the page away.
            let written = try store.save(meeting, replacing: url)
            // A tick on the home page changes a meeting's file without opening it.
            let wasReading = isReading
            reload(select: keepingSelection && selection != url ? nil : written)
            isReading = wasReading
        } catch {
            trouble = words
        }
    }

    private func keepSelectionInView() {
        if selected == nil { selection = shown.first?.url }
    }
}
