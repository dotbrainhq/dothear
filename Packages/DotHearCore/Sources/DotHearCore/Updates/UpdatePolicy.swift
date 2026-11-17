import Foundation

/// When dotHear may ask the network for a newer version. No check is made until the person
/// says yes, and none at all while "Keep everything on this Mac" is on. A check by hand is
/// one check, allowed with automatic checks off but never under the lock.
public struct UpdatePolicy: Equatable, Sendable {
    public enum Check: Sendable {
        /// The person pressed "Check now" or "Check for updates".
        case byHand
        /// The daily check, made without being asked each time.
        case scheduled
    }

    /// The build knows where to ask and how to verify the answer.
    public var isSetUp: Bool
    /// The person's answer to "Check for updates automatically?". Nil until they give one.
    public var wanted: Bool?
    /// The Privacy lock. It never changes `wanted`, so the choice comes back when it is off.
    public var isLocked: Bool
    /// How many times dotHear has been opened, this one included.
    public var launches: Int

    public init(isSetUp: Bool, wanted: Bool?, isLocked: Bool, launches: Int) {
        self.isSetUp = isSetUp
        self.wanted = wanted
        self.isLocked = isLocked
        self.launches = launches
    }

    public var checksAutomatically: Bool { isSetUp && !isLocked && wanted == true }

    public var canCheckByHand: Bool { isSetUp && !isLocked }

    /// The question is put once, from the second launch on, and never under the lock.
    public var shouldAsk: Bool { isSetUp && !isLocked && wanted == nil && launches >= 2 }

    public func allows(_ check: Check) -> Bool {
        switch check {
        case .byHand: canCheckByHand
        case .scheduled: checksAutomatically
        }
    }

    /// A build can check only when it has both a feed address and the key that proves an
    /// update is dotHear's. With either one empty, no check is ever made.
    public static func isSetUp(feed: String?, key: String?) -> Bool {
        func has(_ value: String?) -> Bool {
            !(value ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard has(feed), has(key), let feed, let url = URL(string: feed) else { return false }
        return url.scheme == "https" && url.host() != nil
    }
}

extension ConnectionLog {
    /// How an update check is listed under Privacy, Connections.
    public static let updateCheck = "Update check"
    public static let updateHost = "dothear.com"

    public func noteUpdateCheck(at date: Date = .now) {
        note(through: Self.updateCheck, to: Self.updateHost, at: date)
    }
}
