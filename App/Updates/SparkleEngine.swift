import DotHearCore
import Foundation
import Sparkle

/// Sparkle does the checking, verifying and installing; dotHear draws everything itself,
/// so no Sparkle window ever opens. An update is downloaded as soon as it is found and
/// then waits: it is installed when the person presses Install, or by Sparkle when
/// dotHear quits.
final class SparkleEngine: NSObject, SPUUserDriver, SPUUpdaterDelegate {
    private unowned let owner: Updates
    private var updater: SPUUpdater?
    private var found: String?
    private var installReply: ((SPUUserUpdateChoice) -> Void)?
    /// The page that says what the found version changes.
    private(set) var notes: URL?

    var checksAutomatically = false {
        didSet { updater?.automaticallyChecksForUpdates = checksAutomatically }
    }

    init?(owner: Updates) {
        self.owner = owner
        super.init()
        let updater = SPUUpdater(
            hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: self)
        // Set before the start, so Sparkle neither checks nor asks by itself.
        updater.automaticallyChecksForUpdates = owner.policy.checksAutomatically
        updater.automaticallyDownloadsUpdates = false
        updater.sendsSystemProfile = false
        updater.updateCheckInterval = 24 * 60 * 60
        do {
            try updater.start()
        } catch {
            return nil
        }
        self.updater = updater
        checksAutomatically = owner.policy.checksAutomatically
    }

    func check() { updater?.checkForUpdates() }

    func install() {
        let reply = installReply
        installReply = nil
        reply?(.install)
    }

    // MARK: SPUUpdaterDelegate

    /// The last word before any check leaves this Mac.
    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        let allowed =
            switch updateCheck {
            case .updates: owner.allows(.byHand)
            case .updatesInBackground: owner.allows(.scheduled)
            default: false
            }
        if !allowed {
            throw NSError(
                domain: "com.dothear.app.updates", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Update checks are off."])
        }
    }

    // MARK: SPUUserDriver

    func show(
        _ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void
    ) {
        // dotHear asks its own question on Home; Sparkle is told what the person chose.
        reply(
            SUUpdatePermissionResponse(
                automaticUpdateChecks: owner.policy.checksAutomatically, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) { owner.began() }

    func showUpdateFound(
        with appcastItem: SUAppcastItem, state: SPUUserUpdateState,
        reply: @escaping (SPUUserUpdateChoice) -> Void
    ) {
        guard !appcastItem.isInformationOnlyUpdate else {
            reply(.dismiss)
            return
        }
        found = appcastItem.displayVersionString
        notes = appcastItem.releaseNotesURL ?? appcastItem.fullReleaseNotesURL ?? appcastItem.infoURL
        if state.stage == .installing {
            // Already unpacked by an earlier launch: only the last step is left.
            installReply = reply
            owner.finished(.ready(appcastItem.displayVersionString))
        } else {
            // Fetch and unpack it now. Nothing is installed until `showReady` is answered.
            reply(.install)
        }
    }

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        installReply = reply
        owner.finished(.ready(found ?? ""))
    }

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        owner.finished(.newest)
        acknowledgement()
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        owner.finished(.failed)
        acknowledgement()
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        acknowledgement()
    }

    func dismissUpdateInstallation() {
        installReply = nil
        owner.dismissed()
    }

    // Progress has no place of its own in dotHear: the line says "Checking…" until the
    // update is ready, and release notes open in the browser.
    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}
    func showDownloadInitiated(cancellation: @escaping () -> Void) {}
    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {}
    func showDownloadDidReceiveData(ofLength length: UInt64) {}
    func showDownloadDidStartExtractingUpdate() {}
    func showExtractionReceivedProgress(_ progress: Double) {}
    func showInstallingUpdate(
        withApplicationTerminated applicationTerminated: Bool,
        retryTerminatingApplication: @escaping () -> Void
    ) {}
    func showUpdateInFocus() {}
}
