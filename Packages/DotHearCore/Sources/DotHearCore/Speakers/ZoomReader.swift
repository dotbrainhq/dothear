import AppKit
import ApplicationServices

/// Reads who Zoom shows as speaking, from the Zoom app's meeting window, through the
/// Accessibility permission.
///
/// It reads the names on the participant tiles and their order. It records no screen, no
/// sound and no chat, and nothing it reads leaves this Mac.
public final class ZoomReader: Sendable {
    /// What one part of Zoom's meeting window says about itself.
    public struct Part: Sendable, Equatable {
        public var role: String
        public var description: String
        public var value: String
        public var identifier: String
        public var parts: [Part]

        public init(
            role: String, description: String = "", value: String = "", identifier: String = "",
            parts: [Part] = []
        ) {
            self.role = role
            self.description = description
            self.value = value
            self.identifier = identifier
            self.parts = parts
        }
    }

    private let apps: [String]

    public init(apps: [String] = ["us.zoom.xos"]) {
        self.apps = apps
    }

    /// Nil when Zoom has no meeting with someone else in it, or there is no permission.
    public func look() -> SpeakerLook? {
        guard AXIsProcessTrusted() else { return nil }
        for app in NSWorkspace.shared.runningApplications where apps.contains(app.bundleIdentifier ?? "") {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(element, 0.5)
            for window in children(of: element, "AXWindows")
            where string(window, "AXIdentifier") == Self.meetingWindow {
                var budget = 1500
                if let look = Self.look(at: part(window, depth: 0, budget: &budget)) { return look }
            }
        }
        return nil
    }

    // MARK: The window

    static let meetingWindow = "zm.meeting.window.main"

    /// The rule, apart from the reading, so it can be checked against windows written down
    /// from real calls.
    ///
    /// Zoom writes no "speaking" word anywhere. It keeps the tile of whoever spoke last on top
    /// of the others, so that tile is the last one in its group, wherever it sits on screen.
    /// In speaker view the person speaking is the one large tile outside the strip.
    public static func look(at window: Part) -> SpeakerLook? {
        let large = window.parts.filter(isTile)
        let groups = window.parts.filter { $0.role == "AXTabGroup" && !isTile($0) }
        let small = groups.map { $0.parts.filter(isTile) }.max { $0.count < $1.count } ?? []
        let own = ownName(in: window)

        let everyone = large + small
        let others = everyone.filter { name(of: $0) != own }
        // Alone in the meeting, or still on the page before joining.
        guard everyone.count >= 2, !others.isEmpty else { return nil }

        let speaker = large.count == 1 ? large[0] : large.isEmpty ? small.last : nil
        var look = SpeakerLook(app: "Zoom", speaking: [], tiles: own == nil ? everyone.count - 1 : others.count)
        if let speaker, let name = name(of: speaker), name != own, !isMuted(speaker) {
            look.speaking = [name]
        }
        return look
    }

    /// A participant tile holds one label, the person's name, and at most a picture. The
    /// preview before joining looks alike but holds the camera and microphone buttons.
    private static func isTile(_ part: Part) -> Bool {
        guard part.role == "AXTabGroup" else { return false }
        let buttons = part.parts.filter { $0.role == "AXButton" }
        return buttons.count == 1 && buttons[0].identifier.isEmpty
            && part.parts.allSatisfy { $0.role == "AXButton" || $0.role == "AXImage" }
    }

    /// For someone with a Zoom profile the button reads "View Hana Reed's profile", in
    /// Zoom's language. The tile itself starts with the name and goes on with ", Computer
    /// audio unmuted", so the name is the start of the tile that the button also holds.
    private static func name(of tile: Part) -> String? {
        guard let label = tile.parts.first(where: { $0.role == "AXButton" })?.description
            .trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty
        else { return nil }
        let pieces = tile.description.components(separatedBy: ", ")
        for count in stride(from: pieces.count, to: 0, by: -1) {
            let start = pieces.prefix(count).joined(separator: ", ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !start.isEmpty, label.contains(start) { return start }
        }
        // A tile that says nothing of its own: Zoom's English wording is all there is.
        for ending in ["'s profile", "\u{2019}s profile"] where label.hasPrefix("View ") && label.hasSuffix(ending) {
            let name = label.dropFirst(5).dropLast(ending.count)
            if !name.isEmpty { return String(name) }
        }
        return label
    }

    /// Zoom's English wording. In another language this never says muted, and the tile's
    /// place alone decides.
    private static func isMuted(_ tile: Part) -> Bool {
        let words = tile.description.lowercased()
        return words.contains("audio muted") || words.contains("no audio")
    }

    /// With the participants list open, Zoom marks your own row with "(me)".
    private static func ownName(in part: Part) -> String? {
        if part.role == "AXStaticText", part.value.hasSuffix("me)"),
            let cut = part.value.range(of: " (", options: .backwards)
        {
            return String(part.value[..<cut.lowerBound])
        }
        for inner in part.parts {
            if let name = ownName(in: inner) { return name }
        }
        return nil
    }

    // MARK: Accessibility

    private func part(_ element: AXUIElement, depth: Int, budget: inout Int) -> Part {
        budget -= 1
        var part = Part(
            role: string(element, "AXRole"), description: string(element, "AXDescription"),
            value: string(element, "AXValue"), identifier: string(element, "AXIdentifier"))
        // Buttons, labels and pictures hold nothing the rule reads.
        guard depth < 6, !["AXButton", "AXStaticText", "AXImage", "AXMenuButton"].contains(part.role)
        else { return part }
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

    private func children(of element: AXUIElement, _ name: String) -> [AXUIElement] {
        attribute(element, name) as? [AXUIElement] ?? []
    }
}
