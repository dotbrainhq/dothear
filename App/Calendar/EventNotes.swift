import AppKit
import DotHearCore
import SwiftUI

/// Watches the calendar for an event that starts, and offers to start its meeting: with a
/// note on the screen, a line in the panel, or by itself when the person chose that.
/// It reads nothing while the calendar is off.
@Observable
final class EventNotes {
    static let choiceKey = "eventStart"

    enum Shown: Equatable {
        case offer(CalendarEvent)
        case choose([CalendarEvent])
        /// An event started while the meeting with this title is being heard.
        case next(CalendarEvent, during: String)
        /// dotHear started by itself, because this app holds the microphone.
        case started(CalendarEvent, because: String)
    }

    private(set) var shown: Shown? {
        didSet { if shown != oldValue { present() } }
    }
    /// The event the panel offers, and its line: "Order form review is on now".
    private(set) var offered: CalendarEvent?
    private(set) var offeredLine = ""
    var choice: EventStartChoice {
        didSet {
            UserDefaults.standard.set(choice.rawValue, forKey: Self.choiceKey)
            rule.choice = choice
            look()
        }
    }

    private var rule: EventStart
    private let session: MeetingSession
    private let agenda: Agenda
    private let window = EventNoteWindow()
    /// The event a meeting is being started for without asking, and the app behind it.
    private var byItself: (event: CalendarEvent, app: String)?
    private var startedUntil = Date.distantPast
    private var day = Calendar.current.startOfDay(for: .now)
    private var isRehearsed = false

    init(session: MeetingSession, agenda: Agenda) {
        self.session = session
        self.agenda = agenda
        let stored = UserDefaults.standard.string(forKey: Self.choiceKey)
        let choice = stored.flatMap(EventStartChoice.init) ?? .ask
        self.choice = choice
        rule = EventStart(choice: choice)
        session.onStarted = { [weak self] event in self?.meetingStarted(for: event) }
        Task { [weak self] in
            while !Task.isCancelled {
                self?.look()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    /// Reads the clock against the calendar: every few seconds, and after each answer.
    func look(now: Date = .now) {
        guard !isRehearsed else { return }
        if session.phase == .idle { byItself = nil }
        if case .started = shown {
            if now < startedUntil, session.isListening { return }
            shown = nil
        }
        let today = Calendar.current.startOfDay(for: now)
        if today != day {
            day = today
            agenda.lookAgain()
        }
        // Not before the first run has asked for the microphone in its own words.
        guard agenda.isShown, UserDefaults.standard.bool(forKey: FirstRunModel.doneKey) else {
            offered = nil
            shown = nil
            return
        }
        let events = agenda.forStarting
        let isBusy = session.phase != .idle
        offer(isBusy ? nil : rule.panelEvent(events: events, now: now), now: now)
        if session.canStart,
            let app = session.callApp,
            let event = rule.startsByItself(
                events: events, now: now, isListening: isBusy, callApp: app)
        {
            // Put away first, so a start that fails is not tried again every few seconds.
            rule.putAway([event])
            byItself = (event, app)
            shown = nil
            session.start(for: event)
            return
        }
        switch rule.note(events: events, now: now, isListening: isBusy) {
        case .offer(let event) where session.canStart: shown = .offer(event)
        case .choose(let events) where session.canStart: shown = .choose(events)
        case .next(let event):
            // Only while words are being heard; not in the seconds a meeting takes to save.
            if session.isListening, let title = session.meeting?.title {
                shown = .next(event, during: title)
            } else {
                shown = nil
            }
        default: shown = nil
        }
    }

    private func offer(_ event: CalendarEvent?, now: Date) {
        let line = event.map { EventStart.panelLine($0, now: now) } ?? ""
        if offered != event { offered = event }
        if offeredLine != line { offeredLine = line }
    }

    // MARK: Answers

    /// "Start meeting" on the note, "Start" on a row of it, or "Start" in the panel.
    func start(_ event: CalendarEvent) {
        putAwayShown()
        rule.putAway([event])
        session.start(for: event)
        look()
    }

    /// "Not this one", "Neither" and "Keep going": no note again for these events.
    func putAwayShown() {
        switch shown {
        case .offer(let event), .next(let event, _): rule.putAway([event])
        case .choose(let events): rule.putAway(events)
        case .started, nil: break
        }
        shown = nil
        look()
    }

    /// "Start new meeting": saves the one being heard, then starts the event's.
    func startNew(_ event: CalendarEvent) {
        rule.putAway([event])
        shown = nil
        session.stopAndStart(for: event)
    }

    /// "Stop" on the note that says dotHear started by itself.
    func stop() {
        shown = nil
        isRehearsed = false
        session.stop()
    }

    /// "OK" on that note.
    func dismiss() {
        isRehearsed = false
        shown = nil
    }

    private func meetingStarted(for event: CalendarEvent?) {
        let now = Date.now
        rule.meetingStarted(for: event, events: agenda.forStarting, now: now)
        if let byItself, byItself.event == event {
            startedUntil = now.addingTimeInterval(10)
            shown = .started(byItself.event, because: byItself.app)
        } else {
            shown = nil
        }
        byItself = nil
        offer(nil, now: now)
    }

    private func present() {
        guard let shown else { return window.hide() }
        window.show(shown, notes: self, session: session)
        AccessibilityNotification.Announcement(Self.spoken(shown)).post()
    }

    static func spoken(_ shown: Shown) -> String {
        switch shown {
        case .offer(let event): "\(event.title) starts now."
        case .choose: "Two events start now. Pick the one you are in."
        case .next(let event, let title):
            "\(event.title) starts now. dotHear is still listening to \(title)."
        case .started(let event, let app):
            "Listening to \(event.title). Started because \(app) is using the microphone during this event."
        }
    }

    #if DEBUG
        /// `-eventNote started` draws the note dotHear shows after starting by itself, for
        /// the first made-up event, without starting anything.
        func rehearseIfAsked() {
            guard UserDefaults.standard.string(forKey: "eventNote") == "started",
                let event = agenda.forStarting.first
            else { return }
            isRehearsed = true
            shown = .started(event, because: "Zoom")
        }
    #endif
}

/// The note's window. It floats over every app at the top right of the screen and never
/// takes the keyboard from the app being worked in.
final class EventNoteWindow {
    private var panel: NSPanel?
    private var host: FirstClickHost<EventNote>?

    func show(_ shown: EventNotes.Shown, notes: EventNotes, session: MeetingSession) {
        let view = EventNote(shown: shown, notes: notes, session: session)
        let panel = panel ?? make(view)
        self.panel = panel
        host?.rootView = view
        host?.layoutSubtreeIfNeeded()
        let size = host?.fittingSize ?? panel.frame.size
        // Under the menu bar of the screen that has it, clear of the corner.
        if let area = (NSScreen.screens.first ?? NSScreen.main)?.visibleFrame {
            panel.setFrame(
                NSRect(
                    x: area.maxX - size.width, y: area.maxY - size.height, width: size.width,
                    height: size.height),
                display: true)
        }
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func make(_ view: EventNote) -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 160),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // The note draws its own shadow, shaped to its corners.
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.setAccessibilityTitle("dotHear")
        let host = FirstClickHost(rootView: view)
        self.host = host
        panel.contentView = host
        return panel
    }
}

/// A button in the note answers the first click, though dotHear is not the app in front.
private final class FirstClickHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
