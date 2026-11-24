import ApplicationServices

/// One look at a call's window.
public struct SpeakerLook: Sendable, Equatable {
    /// The call app the look came from, such as "Meet" or "Zoom".
    public var app: String
    /// Everyone the app marked as speaking, by the name on their tile.
    public var speaking: [String]
    /// How many other people's tiles the window showed.
    public var tiles: Int

    public init(app: String, speaking: [String], tiles: Int) {
        self.app = app
        self.speaking = speaking
        self.tiles = tiles
    }
}

/// Follows whichever call is open, in Zoom, Google Meet or a Slack huddle, and records who
/// it shows as speaking.
public struct SpeakerWatch: Sendable {
    private let meet: MeetReader
    private let zoom: ZoomReader
    private let slack: SlackReader

    public init(meet: MeetReader = .init(), zoom: ZoomReader = .init(), slack: SlackReader = .init()) {
        self.meet = meet
        self.zoom = zoom
        self.slack = slack
    }

    /// Whether dotHear may read other apps' screens. Without it every look comes back nil.
    public static var isAllowed: Bool { AXIsProcessTrusted() }

    /// Looks every `pause` seconds and records what it saw, until cancelled.
    ///
    /// Kept light on purpose: a call's window is found once and read again from there, and
    /// while no call is on screen it looks only every few seconds.
    /// - Parameter note: Told about every look and how long it took, for checking the
    ///   readers against a real call.
    public func follow(
        into sightings: SpeakerSightings, every pause: Duration = .milliseconds(400),
        whileNoCall wait: Duration = .seconds(4),
        note: (@Sendable (SpeakerLook?, Duration) -> Void)? = nil
    ) async {
        var page: AXUIElement?
        var asked: Set<pid_t> = []
        var huddle: AXUIElement?
        var askedSlack: Set<pid_t> = []
        while !Task.isCancelled {
            let began = ContinuousClock.now
            let look =
                zoom.look() ?? meet.look(reusing: &page, asked: &asked)
                ?? slack.look(reusing: &huddle, asked: &askedSlack)
            note?(look, ContinuousClock.now - began)
            if let look {
                sightings.saw(look.speaking.count == 1 ? look.speaking[0] : nil)
            }
            try? await Task.sleep(for: look == nil ? wait : pause)
        }
        meet.letGo(of: asked)
        slack.letGo(of: askedSlack)
    }
}
