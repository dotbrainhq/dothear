import AppKit
import DotHearCore
import Observation

/// New versions of dotHear. Nothing is asked of the network until the person says yes, and
/// nothing at all while "Keep everything on this Mac" is on. A found update is shown in
/// dotHear's own places and installs only when the person presses Install, or when they quit.
@Observable
final class Updates {
    /// What the last check said, for as long as this launch lasts.
    enum Answer: Equatable {
        case none, checking, newest, failed
        /// A newer version is downloaded and waits to be installed.
        case ready(String)
    }

    static let wantedKey = "updatesWanted"
    private static let launchesKey = "updatesLaunches"
    private static let checkedKey = "updatesLastChecked"
    private static let newestKey = "updatesNewestFor"
    private static let versionKey = "updatesLastVersion"

    /// The build has a feed address and the key that proves an update is dotHear's.
    /// Without both, no check is ever made.
    let isSetUp: Bool
    /// The person's answer to the question on Home, or the switch in Settings.
    private(set) var wanted: Bool?
    private(set) var answer = Answer.none
    private(set) var lastChecked: Date?
    /// Set on the first launch after an update: the version dotHear became.
    private(set) var updatedTo: String?
    /// The version the last finished check called the newest.
    private var newestFor: String?
    private var launches: Int

    @ObservationIgnored private let skills: Skills
    @ObservationIgnored private let meetingIsRunning: () -> Bool
    @ObservationIgnored private var engine: SparkleEngine?
    /// False in a rehearsal, which must leave the person's own choices alone.
    @ObservationIgnored private var saves = true

    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    init(skills: Skills, meetingIsRunning: @escaping () -> Bool) {
        self.skills = skills
        self.meetingIsRunning = meetingIsRunning
        let defaults = UserDefaults.standard
        #if DEBUG
            // A Debug build never updates itself; `-updates <state>` rehearses the screens.
            let isSetUp = false
        #else
            let info = Bundle.main.infoDictionary
            let isSetUp = UpdatePolicy.isSetUp(
                feed: info?["SUFeedURL"] as? String, key: info?["SUPublicEDKey"] as? String)
        #endif
        wanted = defaults.object(forKey: Self.wantedKey) == nil ? nil : defaults.bool(forKey: Self.wantedKey)
        lastChecked = defaults.object(forKey: Self.checkedKey) as? Date
        newestFor = defaults.string(forKey: Self.newestKey)
        launches = defaults.integer(forKey: Self.launchesKey)
        #if DEBUG
            if let state = defaults.string(forKey: "updates") {
                self.isSetUp = true
                rehearse(state)
                return
            }
        #endif
        self.isSetUp = isSetUp
        guard isSetUp else { return }
        launches += 1
        defaults.set(launches, forKey: Self.launchesKey)
        if let before = defaults.string(forKey: Self.versionKey), before != version {
            updatedTo = version
        }
        defaults.set(version, forKey: Self.versionKey)
        engine = SparkleEngine(owner: self)
        watchLock()
    }

    // MARK: What the screens read

    var isLocked: Bool { skills.keepsOnThisMac }

    var policy: UpdatePolicy {
        UpdatePolicy(isSetUp: isSetUp, wanted: wanted, isLocked: isLocked, launches: launches)
    }

    /// Whether the app shows anything about updates. A Release build that is not set up
    /// shows nothing; a Debug build shows the controls and says why they are off.
    var isOffered: Bool {
        #if DEBUG
            true
        #else
            isSetUp
        #endif
    }

    /// The switch as drawn: the person's choice, shown off while the lock holds it.
    var isOn: Bool { wanted == true && !isLocked }
    var asks: Bool { policy.shouldAsk }
    var canCheck: Bool { policy.canCheckByHand && answer != .checking }

    /// The version waiting to be installed. Held back while a meeting is running.
    var ready: String? {
        guard case .ready(let found) = answer, !isLocked, !meetingIsRunning() else { return nil }
        return found
    }

    /// The version row in Settings: "dotHear 1.0.0 is the newest version".
    var title: String {
        if let ready { return "dotHear \(ready) is ready" }
        let known = answer == .newest || (lastChecked != nil && newestFor == version)
        return known && !isLocked ? "dotHear \(version) is the newest version" : "dotHear \(version)"
    }

    /// Under the version row: when the last check was, or what the running one is doing.
    var detail: String {
        if !isLocked {
            if ready != nil { return "You have \(version)." }
            if answer == .checking { return "Checking…" }
            if answer == .failed { return "Could not check. Try again later." }
        }
        guard let lastChecked else { return "Never checked" }
        let time = lastChecked.formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(lastChecked) { return "Last checked today at \(time)" }
        let day = lastChecked.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        return "Last checked \(day) at \(time)"
    }

    // MARK: What the person does

    /// The answer to the question, or the switch. Kept as chosen under the lock.
    func choose(_ on: Bool) {
        wanted = on
        if saves { UserDefaults.standard.set(on, forKey: Self.wantedKey) }
        engine?.checksAutomatically = policy.checksAutomatically
    }

    /// One check, now.
    func check() {
        guard canCheck else { return }
        #if DEBUG
            if engine == nil {
                answer = .checking
                Task {
                    try? await Task.sleep(for: .seconds(1.2))
                    finished(.newest)
                }
                return
            }
        #endif
        engine?.check()
    }

    /// Installs the waiting version and opens dotHear again.
    func install() {
        guard ready != nil else { return }
        engine?.install()
    }

    func openWhatIsNew() {
        let address = engine?.notes ?? URL(string: "https://dothear.com/changelog")
        if let address { NSWorkspace.shared.open(address) }
    }

    /// The "Updated to" line has been read; it is shown for one launch only.
    func forgetUpdated() { updatedTo = nil }

    // MARK: What the engine reports

    /// Asked before every check. The answer is the rule, and a check that goes ahead is
    /// counted under Privacy, Connections.
    func allows(_ check: UpdatePolicy.Check) -> Bool {
        guard policy.allows(check) else { return false }
        skills.connections.noteUpdateCheck()
        return true
    }

    func began() { answer = .checking }

    func finished(_ result: Answer) {
        answer = result
        guard result != .failed, result != .none else { return }
        lastChecked = .now
        newestFor = result == .newest ? version : nil
        guard saves else { return }
        UserDefaults.standard.set(lastChecked, forKey: Self.checkedKey)
        UserDefaults.standard.set(newestFor, forKey: Self.newestKey)
    }

    /// The engine let go of what it was showing: a check or a waiting update ended.
    func dismissed() {
        switch answer {
        case .checking, .ready: answer = .none
        case .none, .newest, .failed: break
        }
    }

    /// Turning the lock on stops the daily check at once; turning it off brings back
    /// what the person chose.
    private func watchLock() {
        withObservationTracking {
            _ = skills.keepsOnThisMac
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.engine?.checksAutomatically = self.policy.checksAutomatically
                self.watchLock()
            }
        }
    }

    #if DEBUG
        /// `-updates first|ask|off|on|checking|newest|ready|failed|updated` draws one state
        /// with no engine and no network. Add `-keepOnThisMac YES` for the locked state and
        /// `-updatesCheckedHoursAgo 25` to move the last check to another day.
        private func rehearse(_ state: String) {
            saves = false
            launches = 2
            let hours = UserDefaults.standard.double(forKey: "updatesCheckedHoursAgo")
            let checked = Date.now.addingTimeInterval(-hours * 3600)
            lastChecked = nil
            newestFor = nil
            switch state {
            case "first":
                wanted = nil
                launches = 1
            case "ask": wanted = nil
            case "off": wanted = false
            case "checking":
                wanted = true
                answer = .checking
            case "ready":
                wanted = true
                lastChecked = checked
                answer = .ready("1.1.0")
            case "failed":
                wanted = true
                answer = .failed
            case "updated":
                wanted = true
                updatedTo = "1.1.0"
            default:
                wanted = true
                lastChecked = checked
                newestFor = version
                if state == "newest" { answer = .newest }
            }
        }
    #endif
}
