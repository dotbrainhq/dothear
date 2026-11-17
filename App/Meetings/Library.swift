import AppKit
import DotHearCore
import SwiftUI

/// The saved meetings: the folder they live in, the list, and the one being read.
@Observable
final class Library {
    static let folderKey = "meetingsFolder"

    private(set) var store: MeetingStore
    private(set) var meetings: [MeetingStore.Saved] = []
    /// Set when a file could not be written, moved or removed. Shown once, in plain words.
    var trouble: String?
    var selection: URL?
    /// True while the main window shows the meeting being heard instead of a saved one.
    var showsLive = false
    /// The small model that checks for the person's own words: fine, on its way, or it failed.
    enum WordModel: Equatable { case ready, downloading, failed }
    private(set) var wordModel = WordModel.ready
    var query = "" {
        didSet { keepSelectionInView() }
    }

    init() {
        let chosen = UserDefaults.standard.string(forKey: Self.folderKey)
        store = MeetingStore(
            folder: chosen.map { URL(filePath: $0, directoryHint: .isDirectory) }
                ?? MeetingStore.defaultFolder)
        reload()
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

    func reload(select url: URL? = nil) {
        meetings = store.all()
        if let url { selection = url }
        keepSelectionInView()
    }

    func rename(_ saved: MeetingStore.Saved, to title: String) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title != saved.meeting.title else { return }
        var meeting = saved.meeting
        meeting.title = title
        write(meeting, over: saved.url, failing: "The meeting could not be renamed.")
    }

    func setMarked(_ isMarked: Bool, line: TranscriptLine.ID, in saved: MeetingStore.Saved) {
        var meeting = saved.meeting
        meeting.setMarked(isMarked, line: line)
        write(meeting, over: saved.url, failing: "The mark could not be saved.")
    }

    func moveToTrash(_ saved: MeetingStore.Saved) {
        do {
            try store.moveToTrash(saved.url)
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
    }

    func showFolder() {
        try? FileManager.default.createDirectory(
            at: store.folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(store.folder)
    }

    // MARK: The word list

    /// A plain text file beside the meetings, so it is as much the person's as they are.
    var wordsFile: URL { store.folder.appending(path: WordList.fileName) }

    var words: [String] {
        (try? String(contentsOf: wordsFile, encoding: .utf8)).map(WordList.words(in:)) ?? []
    }

    /// Opens the word list in the person's own text editor. The first time, it asks before
    /// fetching the model that does the checking: dotHear downloads nothing unasked.
    func editWords() {
        if !ModelStore().isWordModelDownloaded, wordModel != .downloading {
            let megabytes = ModelStore.approximateWordModelBytes / 1_000_000
            let alert = NSAlert()
            alert.messageText = "Download the word model?"
            alert.informativeText =
                "dotHear checks your word list with a second, smaller model. It is about \(megabytes) MB, downloads once, and runs on this Mac only."
            alert.addButton(withTitle: "Download")
            alert.addButton(withTitle: "Not now")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            downloadWordModel()
        }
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

    private func write(_ meeting: Meeting, over url: URL, failing words: String) {
        do {
            // The lines get new identities when read back, so keep the same one selected by file.
            reload(select: try store.save(meeting, replacing: url))
        } catch {
            trouble = words
        }
    }

    private func keepSelectionInView() {
        if selected == nil { selection = shown.first?.url }
    }
}
