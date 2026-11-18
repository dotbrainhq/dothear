import AppKit
import ApplicationServices

/// Reads who Google Meet shows as speaking, from Chrome, through the Accessibility permission.
///
/// It reads names and one mark from the page that is already on screen. It records no screen, no
/// sound and no page content, and nothing it reads leaves this Mac.
public final class MeetReader: Sendable {
    /// The names Google gives the parts of the page. Google renames them from time to time.
    public struct Marks: Sendable, Codable, Equatable {
        public var tile = "dkjMxf"
        public var ownPreview = "aGWPv"
        public var speaking = "kssMZb"
        public init() {}
    }

    /// One look at the page.
    public struct Look: Sendable, Equatable {
        /// Everyone on the page who is marked as speaking, by the name on their tile.
        public var speaking: [String]
        /// How many participant tiles the page showed.
        public var tiles: Int
    }

    private let marks: Marks
    private let browsers: [String]

    public init(
        marks: Marks = .init(),
        browsers: [String] = ["com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary"]
    ) {
        self.marks = marks
        self.browsers = browsers
    }

    /// Whether dotHear may read other apps' screens. Without it every look comes back nil.
    public static var isAllowed: Bool { AXIsProcessTrusted() }

    /// Looks at the page every `pause` seconds and records what it saw, until cancelled.
    ///
    /// Kept light on purpose: the call's page is found once and read again from there, and
    /// while no call is on screen it looks only every few seconds.
    /// - Parameter note: Told about every look and how long it took, for checking the
    ///   reader against a real call.
    public func follow(
        into sightings: SpeakerSightings, every pause: Duration = .milliseconds(400),
        whileNoCall wait: Duration = .seconds(4),
        note: (@Sendable (Look?, Duration) -> Void)? = nil
    ) async {
        var page: AXUIElement?
        var asked: Set<pid_t> = []
        while !Task.isCancelled {
            let began = ContinuousClock.now
            let look = look(reusing: &page, asked: &asked)
            note?(look, ContinuousClock.now - began)
            if let look {
                sightings.saw(look.speaking.count == 1 ? look.speaking[0] : nil)
            }
            try? await Task.sleep(for: look == nil ? wait : pause)
        }
        // Chrome keeps building the tree it was asked for, which costs it time. Hand that back.
        for pid in asked {
            AXUIElementSetAttributeValue(
                AXUIElementCreateApplication(pid), "AXManualAccessibility" as CFString, kCFBooleanFalse)
        }
    }

    /// Nil when there is no Meet call open in Chrome, or no permission.
    public func look() -> Look? {
        var page: AXUIElement?
        var asked: Set<pid_t> = []
        return look(reusing: &page, asked: &asked)
    }

    /// - Parameters:
    ///   - page: The call's page from the last look. Read again when it is still a call,
    ///     so Chrome's windows are searched only when it is not.
    ///   - asked: The Chrome processes asked to describe their pages.
    private func look(reusing page: inout AXUIElement?, asked: inout Set<pid_t>) -> Look? {
        guard Self.isAllowed else { return nil }
        if let known = page, isMeet(known), let look = call(on: known) { return look }
        page = nil
        for app in NSWorkspace.shared.runningApplications
        where browsers.contains(app.bundleIdentifier ?? "") {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(element, 0.5)
            // Chrome builds the page's tree only for an app that asks for it.
            if asked.insert(app.processIdentifier).inserted {
                AXUIElementSetAttributeValue(
                    element, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            }
            for window in children(of: element, "AXWindows") {
                for found in pages(in: window, depth: 0) where isMeet(found) {
                    if let look = call(on: found) {
                        page = found
                        return look
                    }
                }
            }
        }
        return nil
    }

    /// Nil for a Meet page with nobody else on it: the page before a call, or after one.
    private func call(on page: AXUIElement) -> Look? {
        var look = Look(speaking: [], tiles: 0)
        var budget = 4000
        read(page, depth: 0, into: &look, budget: &budget)
        return look.tiles > 0 ? look : nil
    }

    // MARK: The page

    private func read(_ element: AXUIElement, depth: Int, into look: inout Look, budget: inout Int) {
        guard depth < 60, budget > 0 else { return }
        budget -= 1
        let classes = self.classes(of: element)
        if classes.contains(marks.tile) {
            var isOwn = false
            var name: String?
            describe(element, depth: 0, isOwn: &isOwn, name: &name)
            guard !isOwn, let name else { return }
            look.tiles += 1
            if classes.contains(marks.speaking), !look.speaking.contains(name) { look.speaking.append(name) }
            return
        }
        for child in children(of: element, "AXChildren") {
            read(child, depth: depth + 1, into: &look, budget: &budget)
        }
    }

    /// A tile's name is the plain text on it. Your own tile is the one holding your preview.
    private func describe(_ element: AXUIElement, depth: Int, isOwn: inout Bool, name: inout String?) {
        guard depth < 25, !isOwn else { return }
        if classes(of: element).contains(marks.ownPreview) { isOwn = true; return }
        if name == nil, string(element, "AXRole") == "AXStaticText" {
            let text = string(element, "AXValue").trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { name = text }
        }
        for child in children(of: element, "AXChildren") {
            describe(child, depth: depth + 1, isOwn: &isOwn, name: &name)
        }
    }

    private func pages(in element: AXUIElement, depth: Int) -> [AXUIElement] {
        guard depth < 40 else { return [] }
        if string(element, "AXRole") == "AXWebArea" { return [element] }
        return children(of: element, "AXChildren").flatMap { pages(in: $0, depth: depth + 1) }
    }

    private func isMeet(_ page: AXUIElement) -> Bool {
        let value = attribute(page, "AXURL")
        let host = (value as? URL)?.host ?? URL(string: value as? String ?? "")?.host
        return host == "meet.google.com"
    }

    // MARK: Accessibility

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
