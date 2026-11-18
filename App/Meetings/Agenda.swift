import AppKit
import DotHearCore
import EventKit
import Foundation
import Observation

/// What the Calendar app on this Mac holds for the days ahead. dotHear only reads it:
/// titles, times and guests, for the home page and for naming a meeting started inside
/// an event. Nothing is written back and nothing is sent anywhere.
@Observable
final class Agenda {
    struct Event: Identifiable, Equatable {
        /// What starting a meeting needs: the title, the times, the guests and the call.
        let core: CalendarEvent
        /// The calendar it sits in: "Work".
        let calendar: String

        var id: String { core.id }
        var title: String { core.title }
        var start: Date { core.start }
        var end: Date { core.end }
        /// "Zoom, with Dana Okafor and 2 others". Empty when the event says neither.
        var about: String { core.about }
    }

    enum Access { case notAsked, allowed, refused }

    static let wantedKey = "showsCalendar"

    private(set) var access = Access.notAsked
    private(set) var events: [Event] = []
    /// What the person chose: yes from "Show my calendar" or the switch in Settings, no
    /// from "Not now" or the switch, and nothing until they have said either.
    private(set) var wanted = Agenda.storedChoice() {
        didSet { UserDefaults.standard.set(wanted, forKey: Agenda.wantedKey) }
    }

    /// The calendar is read and drawn. False means no event is read at all.
    var isShown: Bool { access == .allowed && wanted != false }
    /// Home may still offer the calendar: macOS was never asked and the person never chose.
    var canOffer: Bool { access == .notAsked && wanted == nil }

    private let store = EKEventStore()
    private var isSample = false

    init() {
        #if DEBUG
            // `-agenda sample` draws made-up events, `-agenda ask` the state before macOS
            // was asked, and `-agenda off` a refusal, all without touching the calendar.
            // `-showsCalendar NO` with any of them is the switch in Settings turned off.
            switch UserDefaults.standard.string(forKey: "agenda") {
            case "sample":
                isSample = true
                access = .allowed
                reload()
                return
            case "ask":
                isSample = true
                wanted = nil
                return
            case "off":
                isSample = true
                access = .refused
                return
            default: break
            }
        #endif
        NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.lookAgain() }
        }
        lookAgain()
    }

    /// Reads the permission and the events again: after macOS answered, after the calendar
    /// changed, and when the person comes back to dotHear.
    func lookAgain() {
        guard !isSample else { return }
        access =
            switch EKEventStore.authorizationStatus(for: .event) {
            case .fullAccess: .allowed
            case .notDetermined: .notAsked
            default: .refused
            }
        reload()
    }

    /// Turns the calendar on or off for the whole app. On asks macOS when it was never
    /// asked; macOS shows its own question once. Off forgets the events already read.
    func show(_ on: Bool) {
        wanted = on
        if on, access == .notAsked, !isSample {
            store.requestFullAccessToEvents { [weak self] _, _ in
                Task { @MainActor in self?.lookAgain() }
            }
        }
        reload()
    }

    /// Opens System Settings at Privacy & Security, Calendars: the only place the macOS
    /// permission can be given back or taken away.
    func openSystemSettings() {
        let address = "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }

    /// The saved choice. "Not now" from before the switch existed counts as no.
    private static func storedChoice() -> Bool? {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: wantedKey) != nil { return defaults.bool(forKey: wantedKey) }
        return defaults.bool(forKey: "calendarAskDismissed") ? false : nil
    }

    // MARK: What the home page shows

    /// The event going on now, counting the five minutes before it starts.
    func current(at now: Date) -> Event? {
        events.last { $0.start.addingTimeInterval(-EventStart.early) <= now && now < $0.end }
    }

    /// Every event as the start rule reads it. Empty while the calendar is off.
    var forStarting: [CalendarEvent] { events.map(\.core) }

    /// Today's events that have not started.
    func ahead(of now: Date) -> [Event] {
        events.filter { $0.start > now && Calendar.current.isDate($0.start, inSameDayAs: now) }
    }

    /// The days after today, each with its events, a handful at most.
    func later(than now: Date) -> [(day: Date, events: [Event])] {
        let calendar = Calendar.current
        let coming = events.filter { !calendar.isDate($0.start, inSameDayAs: now) && $0.start > now }
        let byDay = Dictionary(grouping: coming.prefix(8)) { calendar.startOfDay(for: $0.start) }
        return byDay.keys.sorted().map { (day: $0, events: byDay[$0] ?? []) }
    }

    // MARK: Reading

    private func reload() {
        guard isShown else { return events = [] }
        #if DEBUG
            if isSample { return events = Self.sample() }
        #endif
        let calendar = Calendar.current
        let from = calendar.startOfDay(for: .now)
        guard let to = calendar.date(byAdding: .day, value: 8, to: from) else { return }
        let found = store.events(
            matching: store.predicateForEvents(withStart: from, end: to, calendars: nil))
        events =
            found
            .filter { !$0.isAllDay && $0.status != .canceled && !Self.isDeclined($0) }
            .sorted { $0.startDate < $1.startDate }
            .map { event in
                // People only: a room or a projector is invited too, and is no guest.
                let others = (event.attendees ?? []).filter {
                    !$0.isCurrentUser && $0.participantType != .room
                        && $0.participantType != .resource
                }
                var seen: Set<String> = []
                let names = others.compactMap { Guests.name(from: $0.name) }
                    .filter { seen.insert($0).inserted }
                let place = Self.place(event)
                return Event(
                    core: CalendarEvent(
                        id: "\(event.eventIdentifier ?? event.title ?? "")@\(event.startDate.timeIntervalSince1970)",
                        title: (event.title ?? "").isEmpty ? "No title" : event.title,
                        start: event.startDate, end: event.endDate, guests: names,
                        // Known only by an address: counted, never written out.
                        unnamedGuests: others.count { Guests.name(from: $0.name) == nil },
                        place: place.name, hasCall: place.isCall),
                    calendar: event.calendar?.title ?? "")
            }
    }

    /// The person said no to this one.
    private static func isDeclined(_ event: EKEvent) -> Bool {
        (event.attendees ?? []).contains { $0.isCurrentUser && $0.participantStatus == .declined }
    }

    /// The call app the event links to, or the room it names.
    private static func place(_ event: EKEvent) -> (name: String?, isCall: Bool) {
        let text = [event.url?.absoluteString, event.location, event.notes]
            .compactMap(\.self).joined(separator: " ").lowercased()
        let apps = [
            ("zoom.us", "Zoom"), ("meet.google.com", "Google Meet"),
            ("teams.microsoft.com", "Microsoft Teams"), ("teams.live.com", "Microsoft Teams"),
            ("webex.com", "Webex"), ("facetime.apple.com", "FaceTime"),
        ]
        if let app = apps.first(where: { text.contains($0.0) }) { return (app.1, true) }
        let room = (event.location ?? "").split(whereSeparator: \.isNewline).first.map(String.init)
        guard let room, !room.isEmpty, !room.lowercased().hasPrefix("http") else {
            return (nil, false)
        }
        return (room, false)
    }

    #if DEBUG
        /// Kept from launch, so a made-up event does not move each time it is read.
        private static let sampleNow = Date.now

        /// `-eventIn 0` puts the first made-up event at launch (seconds; 18 minutes when
        /// not given), and `-eventTie YES` adds a second one at the same time.
        private static func sample() -> [Event] {
            let calendar = Calendar.current
            let now = sampleNow
            let defaults = UserDefaults.standard
            let first = now.addingTimeInterval(
                defaults.object(forKey: "eventIn") == nil ? 18 * 60 : defaults.double(forKey: "eventIn"))
            func at(day: Int, _ hour: Int, _ minute: Int) -> Date {
                let base = calendar.date(byAdding: .day, value: day, to: calendar.startOfDay(for: now)) ?? now
                return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: base) ?? base
            }
            func event(
                _ title: String, _ start: Date, _ place: String? = nil, guests: [String] = [],
                unnamed: Int = 0
            ) -> Event {
                Event(
                    core: CalendarEvent(
                        id: "\(title)@\(start.timeIntervalSince1970)", title: title, start: start,
                        end: start.addingTimeInterval(1800), guests: guests, unnamedGuests: unnamed,
                        place: place, hasCall: place != nil),
                    calendar: "Work")
            }
            let crew = [
                "Dana Okafor", "Priya Raman", "Luis Ortega", "Mei Tanaka", "Jonas Weber",
                "Amara Diallo", "Tom Hale", "Sofia Marin",
            ]
            var events = [
                event(
                    "Order form review", first, "Zoom",
                    guests: ["Dana Okafor", "Priya Raman", "Luis Ortega"]),
                event(
                    "Hiring chat", first.addingTimeInterval(152 * 60), "Google Meet",
                    guests: ["Priya Raman"]),
                event("Bakery walk-through", at(day: 1, 10, 0)),
                event("Email draft review", at(day: 1, 15, 30)),
                event("Order form launch", at(day: 2, 9, 0)),
                event("Week wrap-up", at(day: 3, 11, 0)),
            ]
            if defaults.bool(forKey: "eventTie") {
                events.insert(event("Design crit", first, "Google Meet", guests: crew), at: 1)
            }
            return events.sorted { $0.start < $1.start }
        }
    #endif
}
