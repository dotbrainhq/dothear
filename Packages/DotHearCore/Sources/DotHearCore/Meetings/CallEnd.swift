import Foundation

/// The rule for ending a meeting by itself: the call it was started for is over.
///
/// A call is going while a call app holds the microphone. When the app lets go and stays
/// away, the call has ended. A meeting started with no call app never ends by itself.
public struct CallEnd: Sendable {
    /// How long the microphone must stay free. Changing headphones frees it for a moment.
    public static let wait: TimeInterval = 15

    private var hadCall = false
    private var freeSince: Date?

    public init() {}

    /// Asked every few seconds while a meeting is heard.
    /// - Parameters:
    ///   - micHeld: A call app holds the microphone right now.
    ///   - callShows: A call's window was just seen. Only known with speaker names on, and
    ///     it keeps a call that frees the microphone on mute from ending the meeting.
    /// - Returns: True once, when the meeting should stop and save.
    public mutating func isOver(micHeld: Bool, callShows: Bool = false, now: Date = .now) -> Bool {
        if micHeld || callShows {
            hadCall = hadCall || micHeld
            freeSince = nil
            return false
        }
        guard hadCall else { return false }
        guard let since = freeSince else {
            freeSince = now
            return false
        }
        guard now.timeIntervalSince(since) >= Self.wait else { return false }
        hadCall = false
        freeSince = nil
        return true
    }
}
