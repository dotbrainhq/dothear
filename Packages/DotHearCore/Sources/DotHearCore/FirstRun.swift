/// The first run, one step per screen: welcome, two permissions, the model, then "Say something".
/// It holds no audio and no windows, only where the person is and what they answered.
public struct FirstRun: Sendable, Equatable {
    public enum Step: Int, Sendable, CaseIterable {
        case welcome, microphone, systemAudio, speechModel, tryIt
    }

    /// What the person answered when asked for a permission.
    public enum Access: Sendable, Equatable {
        case notAsked
        case allowed
        /// macOS said no. Only System Settings can change it now.
        case refused
        /// "Not now": never asked, or left refused on purpose.
        case later
    }

    /// How one of the four named steps shows in the progress row.
    public enum Mark: Sendable, Equatable {
        case upcoming, current, done
        /// Passed without the permission. Shown as passed, without the check.
        case skipped
    }

    public private(set) var step: Step = .welcome
    public private(set) var microphone: Access
    public private(set) var systemAudio: Access
    public private(set) var isModelReady = false
    public private(set) var isFinished = false

    /// Pass what macOS already reports, so a permission granted earlier is not asked again.
    public init(microphone: Access = .notAsked, systemAudio: Access = .notAsked) {
        self.microphone = microphone
        self.systemAudio = systemAudio
    }

    /// "Set up dotHear" on the welcome screen.
    public mutating func begin() {
        guard step == .welcome else { return }
        step = .microphone
        skipAllowedPermissions()
    }

    /// The answer for the permission on screen. Allowed and "Not now" move on; refused stays,
    /// so the screen can offer System Settings.
    public mutating func answer(_ access: Access) {
        switch step {
        case .microphone: microphone = access
        case .systemAudio: systemAudio = access
        default: return
        }
        guard access == .allowed || access == .later else { return }
        step = Step(rawValue: step.rawValue + 1) ?? step
        skipAllowedPermissions()
    }

    public mutating func modelBecameReady() { isModelReady = true }

    /// "Continue" on the model screen. Does nothing until the model is ready.
    public mutating func continueFromModel() {
        guard step == .speechModel, isModelReady else { return }
        step = .tryIt
    }

    /// "Start using dotHear".
    public mutating func finish() {
        guard step == .tryIt else { return }
        isFinished = true
    }

    public var canHearMe: Bool { microphone == .allowed }
    public var canHearThem: Bool { systemAudio == .allowed }

    public func mark(for named: Step) -> Mark {
        if named.rawValue > step.rawValue { return .upcoming }
        if named == step { return .current }
        switch named {
        case .microphone: return microphone == .allowed ? .done : .skipped
        case .systemAudio: return systemAudio == .allowed ? .done : .skipped
        default: return .done
        }
    }

    private mutating func skipAllowedPermissions() {
        if step == .microphone, microphone == .allowed { step = .systemAudio }
        if step == .systemAudio, systemAudio == .allowed { step = .speechModel }
    }
}
