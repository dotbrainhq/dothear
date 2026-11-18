import Foundation

/// A calendar event, as far as starting a meeting for it goes.
public struct CalendarEvent: Sendable, Equatable, Identifiable {
    public var id: String
    public var title: String
    public var start: Date
    public var end: Date
    /// The other people invited, by name.
    public var guests: [String]
    /// Guests the calendar knows only by address.
    public var unnamedGuests: Int
    /// "Zoom", or the room the event names.
    public var place: String?
    /// The event links to a call.
    public var hasCall: Bool

    public init(
        id: String, title: String, start: Date, end: Date, guests: [String] = [],
        unnamedGuests: Int = 0, place: String? = nil, hasCall: Bool = false
    ) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.guests = guests
        self.unnamedGuests = unnamedGuests
        self.place = place
        self.hasCall = hasCall
    }

    /// Someone else is in it, or it has a call link. "Lunch" and "Focus time" are neither.
    public var isMeeting: Bool { hasCall || !guests.isEmpty || unnamedGuests > 0 }

    /// "Zoom, with Dana Okafor and 2 others". Empty when the event says neither.
    public var about: String {
        [place, Guests.with(guests, unnamed: unnamedGuests)].compactMap(\.self)
            .joined(separator: ", ")
    }
}

/// What dotHear does when an event starts. The person picks one in Settings.
public enum EventStartChoice: String, Sendable, CaseIterable {
    /// A note offers to start the meeting.
    case ask
    /// Starts when a call app uses the microphone during the event.
    case byItself
    case nothing
}

/// The rule behind the start note, the panel line and starting by itself. It holds which
/// events the person has already answered for, in memory only.
public struct EventStart: Sendable {
    public enum Note: Equatable, Sendable {
        /// One event starts now.
        case offer(CalendarEvent)
        /// More than one starts at the same time: the person picks.
        case choose([CalendarEvent])
        /// An event starts while another meeting is being heard.
        case next(CalendarEvent)
    }

    /// How long the note stays when nobody answers it.
    public static let noteStays: TimeInterval = 600
    /// A meeting may start this long before its event and still belong to it.
    public static let early: TimeInterval = 300

    public var choice: EventStartChoice
    private var answered: Set<CalendarEvent.ID> = []

    public init(choice: EventStartChoice = .ask) {
        self.choice = choice
    }

    /// The note to show now, if any. It shows at the start time, never before.
    public func note(events: [CalendarEvent], now: Date, isListening: Bool) -> Note? {
        guard choice != .nothing else { return nil }
        let starting = events.filter {
            $0.isMeeting && !answered.contains($0.id) && $0.start <= now
                && now < min($0.end, $0.start.addingTimeInterval(Self.noteStays))
        }
        guard let latest = starting.map(\.start).max() else { return nil }
        let together = starting.filter { $0.start == latest }
        if isListening { return .next(together[0]) }
        return together.count == 1 ? .offer(together[0]) : .choose(together)
    }

    /// The event to start listening for without asking: only when the person chose that,
    /// a call app holds the microphone, nothing is being heard, and exactly one event
    /// they have not answered for is going on. The clock alone is never enough.
    public func startsByItself(
        events: [CalendarEvent], now: Date, isListening: Bool, callApp: String?
    ) -> CalendarEvent? {
        guard choice == .byItself, !isListening, callApp != nil else { return nil }
        let going = Self.going(events, at: now).filter { !answered.contains($0.id) }
        guard let latest = going.map(\.start).max() else { return nil }
        let together = going.filter { $0.start == latest }
        return together.count == 1 ? together[0] : nil
    }

    /// The event the panel offers: from five minutes before it starts until it ends,
    /// answered or not, so a meeting can still be started late.
    public func panelEvent(events: [CalendarEvent], now: Date) -> CalendarEvent? {
        guard choice != .nothing else { return nil }
        return Self.going(events, at: now).max { $0.start < $1.start }
    }

    /// "Order form review is on now", or "starts in 4 min" before its time.
    public static func panelLine(_ event: CalendarEvent, now: Date) -> String {
        guard event.start > now else { return "\(event.title) is on now" }
        let minutes = max(1, Int((event.start.timeIntervalSince(now) / 60).rounded(.up)))
        return "\(event.title) starts in \(minutes) min"
    }

    /// The person said no to these, or a meeting was started for them.
    public mutating func putAway(_ events: [CalendarEvent]) {
        answered.formUnion(events.map(\.id))
    }

    /// A meeting started, however it did: the event it was started for and every event
    /// already under way have their answer. One that starts in a few minutes does not: it
    /// still gets its note, which asks and never cuts.
    public mutating func meetingStarted(
        for event: CalendarEvent? = nil, events: [CalendarEvent], now: Date
    ) {
        putAway(events.filter { $0.start <= now && now < $0.end })
        if let event { putAway([event]) }
    }

    /// The events a meeting started now would belong to.
    public static func going(_ events: [CalendarEvent], at now: Date) -> [CalendarEvent] {
        events.filter {
            $0.isMeeting && $0.start.addingTimeInterval(-early) <= now && now < $0.end
        }
    }
}
