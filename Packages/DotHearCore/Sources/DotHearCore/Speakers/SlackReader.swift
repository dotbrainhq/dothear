import AppKit
import ApplicationServices

/// Reads who a Slack huddle shows as speaking, from the Slack app, through the Accessibility
/// permission.
///
/// It reads the names on the huddle's tiles and one mark. It records no screen, no sound and
/// no messages, and nothing it reads leaves this Mac.
public final class SlackReader: Sendable {
    /// The names Slack gives the parts of a huddle. Slack renames them from time to time.
    public struct Marks: Sendable, Codable, Equatable {
        public var tile = "p-huddle_peer_tile"
        public var speaking = "p-huddle_peer_tile__overlay--active_speaker"
        /// How the identifier of your own tile begins.
        public var ownTile = "huddle-grid-gridcell-self"
        public init() {}
    }

    /// What one part of a huddle says about itself.
    public struct Part: Sendable, Equatable {
        public var role: String
        public var value: String
        public var identifier: String
        public var classes: [String]
        public var parts: [Part]

        public init(
            role: String = "AXGroup", value: String = "", identifier: String = "", classes: [String] = [],
            parts: [Part] = []
        ) {
            self.role = role
            self.value = value
            self.identifier = identifier
            self.classes = classes
            self.parts = parts
        }
    }

    private let marks: Marks
    private let apps: [String]

    public init(marks: Marks = .init(), apps: [String] = ["com.tinyspeck.slackmacgap"]) {
        self.marks = marks
        self.apps = apps
    }

    /// Slack keeps building the tree it was asked for, which costs it time. Hands that back.
    func letGo(of asked: Set<pid_t>) {
        for pid in asked {
            AXUIElementSetAttributeValue(
                AXUIElementCreateApplication(pid), "AXManualAccessibility" as CFString, kCFBooleanFalse)
        }
    }

    /// Nil when Slack has no huddle with someone else in it, or there is no permission.
    public func look() -> SpeakerLook? {
        var grid: AXUIElement?
        var asked: Set<pid_t> = []
        return look(reusing: &grid, asked: &asked)
    }

    /// - Parameters:
    ///   - grid: The part of the window holding the huddle's tiles at the last look. Read
    ///     again while it still holds a huddle, so Slack's windows are searched only when it
    ///     does not. Slack lays the tiles out anew when someone starts or stops presenting.
    ///   - asked: The Slack processes asked to describe their windows.
    func look(reusing grid: inout AXUIElement?, asked: inout Set<pid_t>) -> SpeakerLook? {
        guard AXIsProcessTrusted() else { return nil }
        if let known = grid, let look = huddle(in: known) { return look }
        grid = nil
        for app in NSWorkspace.shared.runningApplications where apps.contains(app.bundleIdentifier ?? "") {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(element, 0.5)
            // Slack builds a window's tree only for an app that asks for it.
            if asked.insert(app.processIdentifier).inserted {
                AXUIElementSetAttributeValue(
                    element, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            }
            for window in children(of: element, "AXWindows") {
                var budget = 4000
                guard let found = tiles(in: window, depth: 0, budget: &budget).holder,
                    let look = huddle(in: found)
                else { continue }
                grid = found
                return look
            }
        }
        return nil
    }

    private func huddle(in grid: AXUIElement) -> SpeakerLook? {
        var budget = 1500
        return Self.look(at: part(grid, depth: 0, budget: &budget), marks: marks)
    }

    // MARK: The huddle

    /// The rule, apart from the reading, so it can be checked against huddles written down
    /// from real calls.
    ///
    /// Slack marks the tile of whoever is speaking, and the identifier of your own tile says
    /// it is yours. A tile's name is the plain text on it.
    public static func look(at huddle: Part, marks: Marks = .init()) -> SpeakerLook? {
        var look = SpeakerLook(app: "Slack", speaking: [], tiles: 0)
        var seen: Set<String> = []
        read(huddle, marks: marks, into: &look, seen: &seen)
        return look.tiles > 0 ? look : nil
    }

    private static func read(_ part: Part, marks: Marks, into look: inout SpeakerLook, seen: inout Set<String>) {
        guard part.classes.contains(marks.tile) else {
            for inner in part.parts { read(inner, marks: marks, into: &look, seen: &seen) }
            return
        }
        guard !part.identifier.hasPrefix(marks.ownTile), let name = name(on: part),
            seen.insert(part.identifier.isEmpty ? name : part.identifier).inserted
        else { return }
        look.tiles += 1
        if isMarked(part, marks.speaking), !look.speaking.contains(name) { look.speaking.append(name) }
    }

    private static func name(on part: Part) -> String? {
        if part.role == "AXStaticText" {
            let text = part.value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { return text }
        }
        for inner in part.parts {
            if let name = name(on: inner) { return name }
        }
        return nil
    }

    private static func isMarked(_ part: Part, _ mark: String) -> Bool {
        part.classes.contains(mark) || part.parts.contains { isMarked($0, mark) }
    }

    // MARK: Accessibility

    /// The smallest part of a window that holds every tile in it, whichever layout Slack is
    /// showing, so the next look reads the tiles and not the messages beside them.
    private func tiles(
        in element: AXUIElement, depth: Int, budget: inout Int
    ) -> (count: Int, holder: AXUIElement?) {
        guard depth < 70, budget > 0 else { return (0, nil) }
        budget -= 1
        if classes(of: element).contains(marks.tile) { return (1, nil) }
        var count = 0
        var holders = 0
        var inner: AXUIElement?
        for child in children(of: element, "AXChildren") {
            let found = tiles(in: child, depth: depth + 1, budget: &budget)
            guard found.count > 0 else { continue }
            count += found.count
            holders += 1
            inner = found.holder
        }
        return (count, holders == 1 && inner != nil ? inner : count > 0 ? element : nil)
    }

    private func part(_ element: AXUIElement, depth: Int, budget: inout Int) -> Part {
        budget -= 1
        var part = Part(role: string(element, "AXRole"), classes: classes(of: element))
        if part.role == "AXStaticText" {
            part.value = string(element, "AXValue")
            return part
        }
        if part.classes.contains(marks.tile) { part.identifier = string(element, "AXDOMIdentifier") }
        guard depth < 12 else { return part }
        for child in children(of: element, "AXChildren") where budget > 0 {
            part.parts.append(self.part(child, depth: depth + 1, budget: &budget))
        }
        return part
    }

    private func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var value: AnyObject?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private func string(_ element: AXUIElement, _ name: String) -> String {
        attribute(element, name) as? String ?? ""
    }

    private func classes(of element: AXUIElement) -> [String] {
        attribute(element, "AXDOMClassList") as? [String] ?? []
    }

    private func children(of element: AXUIElement, _ name: String) -> [AXUIElement] {
        attribute(element, name) as? [AXUIElement] ?? []
    }
}
