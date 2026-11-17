import AppKit
import EventKit
import Foundation
import Observation

/// What the Calendar app on this Mac holds for the days ahead. dotHear only reads it:
/// titles, times and guests, for the home page and for naming a meeting started inside
/// an event. Nothing is written back and nothing is sent anywhere.
@Observable
final class Agenda {
    struct Event: Identifiable, Equatable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        /// The calendar it sits in: "Work".
        let calendar: String
        /// "Zoom, with Dana Okafor and 2 others". Empty when the event says neither.
        let about: String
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
        events.last { $0.start.addingTimeInterval(-300) <= now && now < $0.end }
    }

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
            .filter { !$0.isAllDay && $0.status != .canceled }
            .sorted { $0.startDate < $1.startDate }
            .map { event in
                Event(
                    id: "\(event.eventIdentifier ?? event.title ?? "")@\(event.startDate.timeIntervalSince1970)",
                    title: (event.title ?? "").isEmpty ? "No title" : event.title,
                    start: event.startDate, end: event.endDate,
                    calendar: event.calendar?.title ?? "",
                    about: Self.about(event))
            }
    }

    private static func about(_ event: EKEvent) -> String {
        let guests = (event.attendees ?? []).filter { !$0.isCurrentUser }.compactMap(\.name)
        let with: String? =
            switch guests.count {
            case 0: nil
            case 1: "with \(guests[0])"
            case 2: "with \(guests[0]) and \(guests[1])"
            default: "with \(guests[0]) and \(guests.count - 1) others"
            }
        return [place(event), with].compactMap(\.self).joined(separator: ", ")
    }

    /// The call app the event links to, or the room it names.
    private static func place(_ event: EKEvent) -> String? {
        let text = [event.url?.absoluteString, event.location, event.notes]
            .compactMap(\.self).joined(separator: " ").lowercased()
        let apps = [
            ("zoom.us", "Zoom"), ("meet.google.com", "Google Meet"),
            ("teams.microsoft.com", "Microsoft Teams"), ("teams.live.com", "Microsoft Teams"),
            ("webex.com", "Webex"), ("facetime.apple.com", "FaceTime"),
        ]
        if let app = apps.first(where: { text.contains($0.0) }) { return app.1 }
        let room = (event.location ?? "").split(whereSeparator: \.isNewline).first.map(String.init)
        guard let room, !room.isEmpty, !room.lowercased().hasPrefix("http") else { return nil }
        return room
    }

    #if DEBUG
        private static func sample() -> [Event] {
            let calendar = Calendar.current
            let now = Date.now
            func at(day: Int, _ hour: Int, _ minute: Int) -> Date {
                let base = calendar.date(byAdding: .day, value: day, to: calendar.startOfDay(for: now)) ?? now
                return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: base) ?? base
            }
            func event(_ title: String, _ start: Date, _ about: String = "") -> Event {
                Event(
                    id: "\(title)@\(start.timeIntervalSince1970)", title: title, start: start,
                    end: start.addingTimeInterval(1800), calendar: "Work", about: about)
            }
            return [
                event(
                    "Order form review", now.addingTimeInterval(18 * 60),
                    "Zoom, with Dana Okafor and 2 others"),
                event("Hiring chat", now.addingTimeInterval(170 * 60), "Google Meet, with Priya Raman"),
                event("Bakery walk-through", at(day: 1, 10, 0)),
                event("Email draft review", at(day: 1, 15, 30)),
                event("Order form launch", at(day: 2, 9, 0)),
                event("Week wrap-up", at(day: 3, 11, 0)),
            ]
        }
    #endif
}
