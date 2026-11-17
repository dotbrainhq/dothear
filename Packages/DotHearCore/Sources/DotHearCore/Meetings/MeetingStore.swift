import Foundation

/// The folder of meeting files. The person owns it: every meeting is one Markdown file
/// they can open, move or delete without dotHear.
public struct MeetingStore: Sendable, Equatable {
    /// A meeting together with the file it lives in.
    public struct Saved: Sendable, Equatable, Identifiable {
        public var url: URL
        public var meeting: Meeting
        public var id: URL { url }

        public init(url: URL, meeting: Meeting) {
            self.url = url
            self.meeting = meeting
        }
    }

    public let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    /// Where meetings go until the person picks another folder.
    public static var defaultFolder: URL {
        URL.documentsDirectory.appending(path: "dotHear", directoryHint: .isDirectory)
    }

    /// Every meeting in the folder, newest first. Files dotHear did not write are left out.
    public func all() -> [Saved] {
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        return files.filter { $0.pathExtension == "md" }
            .compactMap { url in
                guard let text = try? String(contentsOf: url, encoding: .utf8),
                    let meeting = MeetingFile.meeting(from: text)
                else { return nil }
                return Saved(url: url, meeting: meeting)
            }
            .sorted { $0.meeting.started > $1.meeting.started }
    }

    /// Writes the meeting. Pass the file it already lives in to update it; the file moves
    /// when the title changed.
    /// - Returns: The file the meeting is in now.
    @discardableResult
    public func save(_ meeting: Meeting, replacing existing: URL? = nil) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = freeURL(for: meeting, besides: existing)
        if let existing, existing != target,
            FileManager.default.fileExists(atPath: existing.path)
        {
            try FileManager.default.moveItem(at: existing, to: target)
        }
        try MeetingFile.markdown(for: meeting).write(to: target, atomically: true, encoding: .utf8)
        return target
    }

    /// Moves the file to the Trash, where the person can still get it back.
    public func moveToTrash(_ url: URL) throws {
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    /// `2026-11-17 Weekly sync.md`, with a number after it when that name is taken.
    private func freeURL(for meeting: Meeting, besides existing: URL?) -> URL {
        let day = meeting.started.formatted(.iso8601.year().month().day().dateSeparator(.dash))
        let name = "\(day) \(Self.fileSafe(meeting.title))"
        var count = 1
        while true {
            let url = folder.appending(path: count == 1 ? "\(name).md" : "\(name) \(count).md")
            if url == existing || !FileManager.default.fileExists(atPath: url.path) { return url }
            count += 1
        }
    }

    static func fileSafe(_ title: String) -> String {
        let cleaned = title.components(separatedBy: CharacterSet(charactersIn: "/:\\\n\r"))
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".")))
        return cleaned.isEmpty ? "Meeting" : String(cleaned.prefix(80))
    }
}
