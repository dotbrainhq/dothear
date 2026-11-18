import AppKit
import DotHearCore
import os

/// The beta switch for naming who is speaking, and the permission it needs.
enum SpeakerNaming {
    static let key = "speakerNames"

    static var isOn: Bool { UserDefaults.standard.bool(forKey: key) }

    /// Reading another app's screen needs the same Accessibility permission dictation uses.
    static var isAllowed: Bool { SpeakerWatch.isAllowed }

    static func askForAccess() { Paster.askToPaste() }

    /// For checking the reader against real calls: with a file path saved under
    /// `speakerNamesLog`, what the reader sees is written there. Nothing is written
    /// otherwise. A row is added only when what it sees changes, so an hour of talk is a
    /// few kilobytes, and the file is added to, never started over.
    static let log: Log? = {
        guard let path = UserDefaults.standard.string(forKey: "speakerNamesLog"), !path.isEmpty,
            FileManager.default.fileExists(atPath: path)
                || FileManager.default.createFile(atPath: path, contents: nil),
            let file = FileHandle(forWritingAtPath: path)
        else { return nil }
        _ = try? file.seekToEnd()
        return Log(file: file)
    }()

    nonisolated final class Log: Sendable {
        private struct Seen {
            var last = ""
            var looks = 0
            var slowest = Duration.zero
        }

        private let file: FileHandle
        private let seen = OSAllocatedUnfairLock(initialState: Seen())

        init(file: FileHandle) { self.file = file }

        /// The first row of a meeting: which call apps were open, so a call the reader
        /// cannot follow yet still says where it was held.
        func started() {
            let known = [
                "com.google.Chrome": "Chrome", "com.apple.Safari": "Safari",
                "company.thebrowser.Browser": "Arc", "com.microsoft.edgemac": "Edge",
                "org.mozilla.firefox": "Firefox", "com.tinyspeck.slackmacgap": "Slack",
                "us.zoom.xos": "Zoom", "com.microsoft.teams2": "Teams",
            ]
            let open = Set(NSWorkspace.shared.runningApplications.compactMap {
                $0.bundleIdentifier.flatMap { known[$0] }
            }).sorted()
            seen.withLock { $0 = Seen() }
            write("meeting started, open: \(open.joined(separator: ", "))")
        }

        func saw(_ look: SpeakerLook?, took: Duration) {
            let words =
                look.map { "\($0.app), \($0.tiles) tiles, speaking: \($0.speaking.joined(separator: " + "))" }
                ?? "no call found"
            let isNew = seen.withLock { seen in
                seen.looks += 1
                seen.slowest = max(seen.slowest, took)
                defer { seen.last = words }
                return seen.last != words
            }
            if isNew { write(words) }
        }

        /// The last row of a meeting: how much reading it took, to keep it light.
        func ended() {
            let (looks, slowest) = seen.withLock { ($0.looks, $0.slowest) }
            let milliseconds = Int(slowest / .milliseconds(1))
            write("meeting ended, \(looks) looks, slowest \(milliseconds) ms")
        }

        private func write(_ words: String) {
            try? file.write(contentsOf: Data("\(Date().timeIntervalSince1970)\t\(words)\n".utf8))
        }
    }
}
