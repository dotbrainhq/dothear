import Foundation

/// What the person decided in dotHear's Settings about agents, read from the app's saved
/// choices. The `dothear` command reads the same ones, so it finds the meetings folder
/// the app uses and stops when the app says stop.
public struct AgentAccess: Sendable, Equatable {
    /// Where the app keeps its choices.
    public static let appDomain = "com.dothear.app"
    public static let folderKey = "meetingsFolder"
    public static let lockKey = "keepOnThisMac"
    public static let agentsKey = "agentsCanRead"
    public static let personalDataKey = "removePersonalData"

    public var folder: URL
    /// The "Keep everything on this Mac" lock.
    public var keepsOnThisMac: Bool
    /// Off until the person turns it on.
    public var letsAgentsRead: Bool
    /// Names and contact details are swapped for stand-ins in what an agent reads.
    public var removesPersonalData: Bool

    public init(
        folder: URL, keepsOnThisMac: Bool = false, letsAgentsRead: Bool = false,
        removesPersonalData: Bool = false
    ) {
        self.folder = folder
        self.keepsOnThisMac = keepsOnThisMac
        self.letsAgentsRead = letsAgentsRead
        self.removesPersonalData = removesPersonalData
    }

    /// The choices saved under `domain`. Anything never chosen reads as the careful answer.
    public init(domain: String = AgentAccess.appDomain) {
        let saved = UserDefaults(suiteName: domain)
        self.init(
            folder: saved?.string(forKey: Self.folderKey)
                .map { URL(filePath: $0, directoryHint: .isDirectory) } ?? MeetingStore.defaultFolder,
            keepsOnThisMac: saved?.bool(forKey: Self.lockKey) ?? false,
            letsAgentsRead: saved?.bool(forKey: Self.agentsKey) ?? false,
            removesPersonalData: saved?.bool(forKey: Self.personalDataKey) ?? false)
    }

    /// Why an agent gets nothing right now, in words it can pass on. Nil when it may read.
    /// The lock comes first: it wins over the switch.
    public var refusal: String? {
        if keepsOnThisMac {
            return
                "dotHear is keeping everything on this Mac, so agents cannot read meetings. The person can change that in dotHear, under Settings, Privacy."
        }
        if !letsAgentsRead {
            return
                "Agents cannot read meetings until the person turns that on in dotHear, under Settings, Summaries."
        }
        return nil
    }
}
