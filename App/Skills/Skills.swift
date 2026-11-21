import AppKit
import DotHearCore
import SwiftUI

/// Who does the writing step: nobody, the model on this Mac, or one of the person's agents.
enum WriterChoice: Hashable {
    case none, local
    case agent(AgentCLI.Kind)

    init(stored: String?) {
        if stored == "local" {
            self = .local
        } else if let kind = stored.flatMap(AgentCLI.Kind.init) {
            self = .agent(kind)
        } else {
            self = .none
        }
    }

    var stored: String? {
        switch self {
        case .none: nil
        case .local: "local"
        case .agent(let kind): kind.rawValue
        }
    }
}

/// The person's skills, the one writer for the whole app, and the skill on screen.
@Observable
final class Skills {
    static let engineKey = "engine"
    static let everywhereKey = "everywhereSkill"
    static let lockKey = AgentAccess.lockKey

    /// A try-out on the Skills screen.
    enum Trial: Equatable {
        case idle, listening, writing
        case failed(String)
    }

    private(set) var store: SkillStore
    /// What a summary holds. Kept here because the one writer above writes those too.
    let templates = Templates()
    private(set) var own: [Skill] = []
    /// The agent tools found on this Mac.
    private(set) var agents: [AgentCLI] = []
    /// True while the main window shows skills instead of meetings.
    var isShown = false
    /// True while one skill is the page; false on the list of skills.
    var isEditing = false
    var selection = Skill.plain.id {
        didSet { if selection != oldValue { forgetTrial() } }
    }
    /// Set when a skill file could not be written or removed. Shown once, in plain words.
    var trouble: String?
    /// Who writes summaries and polished dictation. None until the person picks: nothing
    /// leaves this Mac before that.
    var writer: WriterChoice {
        didSet { UserDefaults.standard.set(writer.stored, forKey: Self.engineKey) }
    }
    /// The Privacy lock: while it is on, no writer that sends text out is used.
    var keepsOnThisMac: Bool {
        didSet { UserDefaults.standard.set(keepsOnThisMac, forKey: Self.lockKey) }
    }
    /// Whether `dothear mcp` answers an agent. Off until the person turns it on, and the
    /// lock above wins over it.
    var letsAgentsRead: Bool {
        didSet { UserDefaults.standard.set(letsAgentsRead, forKey: AgentAccess.agentsKey) }
    }
    /// Names and contact details are swapped for stand-ins before text goes to an agent.
    var removesPersonalData: Bool {
        didSet { UserDefaults.standard.set(removesPersonalData, forKey: AgentAccess.personalDataKey) }
    }
    /// Read again whenever the person comes back: Apple Intelligence can be switched on meanwhile.
    private(set) var localModel = LocalWriter.state
    let connections: ConnectionLog = {
        #if DEBUG
            // `-connectionsFile <path>` keeps a test run out of the person's own list.
            if let path = UserDefaults.standard.string(forKey: "connectionsFile") {
                return ConnectionLog(file: URL(filePath: path))
            }
        #endif
        return ConnectionLog()
    }()
    /// The skill for apps that have none of their own.
    var everywhereID: String {
        didSet { UserDefaults.standard.set(everywhereID, forKey: Self.everywhereKey) }
    }

    private(set) var trial = Trial.idle
    private(set) var said = ""
    private(set) var wrote = ""

    init() {
        let defaults = UserDefaults.standard
        var folder = Library.companion("Skills", of: Library.chosenFolder)
        #if DEBUG
            // `-skillsFolder <path>` keeps a check away from the person's own skills.
            if let path = defaults.string(forKey: "skillsFolder") {
                folder = URL(filePath: path, directoryHint: .isDirectory)
            }
        #endif
        store = SkillStore(folder: folder)
        writer = WriterChoice(stored: defaults.string(forKey: Self.engineKey))
        keepsOnThisMac = defaults.bool(forKey: Self.lockKey)
        letsAgentsRead = defaults.bool(forKey: AgentAccess.agentsKey)
        removesPersonalData = defaults.bool(forKey: AgentAccess.personalDataKey)
        everywhereID = defaults.string(forKey: Self.everywhereKey) ?? Skill.plain.id
        reload()
        Task { agents = await AgentLocator().findAll() }
        #if DEBUG
            // `-showSkills YES` opens on the Skills screen; `-skill <file>` picks one;
            // `-trySaid "words"` runs the try-out on those words.
            isShown = defaults.bool(forKey: "showSkills")
            if let picked = defaults.string(forKey: "skill") {
                selection = picked
                isEditing = true
            }
            if let words = defaults.string(forKey: "trySaid") {
                said = words
                trial = .writing
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    await run()
                }
            }
        #endif
    }

    var all: [Skill] { Skill.builtIn + own }
    var selected: Skill { all.first { $0.id == selection } ?? .plain }
    var everywhere: Skill { all.first { $0.id == everywhereID } ?? .plain }

    /// Nil until a writer is chosen and can be used right now: the local model ready, or
    /// the agent still installed and the lock off.
    var rewriter: (any Writing)? {
        switch writer {
        case .none: return nil
        case .local: return localModel == .ready ? LocalWriter() : nil
        case .agent(let kind):
            guard !keepsOnThisMac, let cli = agents.first(where: { $0.kind == kind }) else {
                return nil
            }
            let connections = connections
            let noted = NotedWriter(Rewriter(cli: cli)) { name, company in
                connections.note(through: name, to: company)
            }
            return removesPersonalData ? PrivateWriter(noted) : noted
        }
    }

    /// Why the chosen writer cannot write right now, in a few plain words. Nil when it can,
    /// and when none is chosen.
    var writerTrouble: String? {
        guard rewriter == nil else { return nil }
        switch writer {
        case .none: return nil
        case .local: return "The local model is not ready on this Mac"
        case .agent(let kind):
            return keepsOnThisMac
                ? "\(kind.displayName) is off while everything is kept on this Mac"
                : "\(kind.displayName) was not found on this Mac"
        }
    }

    func skill(appName: String?, bundleID: String?) -> Skill {
        Skill.pick(from: own, appName: appName, bundleID: bundleID, fallback: everywhere)
    }

    /// The meetings folder changed, and skills and templates live beside the meetings.
    func follow(_ meetings: URL) {
        templates.follow(meetings)
        #if DEBUG
            if UserDefaults.standard.string(forKey: "skillsFolder") != nil { return reload() }
        #endif
        store = SkillStore(folder: Library.companion("Skills", of: meetings, from: store.folder))
        isEditing = false
        reload()
    }

    /// Reads the folder again: the files can be edited in any other app.
    func reload() {
        own = store.all()
        templates.reload()
        localModel = LocalWriter.state
    }

    // MARK: Changing skills

    func create() {
        do {
            let skill = try store.create(named: "New skill")
            reload()
            selection = skill.id
            isEditing = true
        } catch {
            trouble = "The skill could not be created."
        }
    }

    func save(_ skill: Skill) {
        do {
            try store.save(skill)
            reload()
        } catch {
            trouble = "The skill could not be saved."
        }
    }

    func moveToTrash(_ skill: Skill) {
        do {
            try store.moveToTrash(skill)
            if everywhereID == skill.id { everywhereID = Skill.plain.id }
            selection = Skill.plain.id
            isEditing = false
            reload()
        } catch {
            trouble = "The skill could not be moved to the Trash."
        }
    }

    /// Asks which app, then ties it to this skill alone.
    func addApp(to skill: Skill) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications", directoryHint: .isDirectory)
        panel.prompt = "Use here"
        panel.message = "\(skill.name) will write what you dictate in this app."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let name = url.deletingPathExtension().lastPathComponent
        for var other in own where other.id != skill.id && other.apps.contains(name) {
            other.apps.removeAll { $0 == name }
            save(other)
        }
        var skill = skill
        if !skill.apps.contains(name) { skill.apps.append(name) }
        save(skill)
    }

    func removeApp(_ name: String, from skill: Skill) {
        var skill = skill
        skill.apps.removeAll { $0 == name }
        save(skill)
    }

    func showFolder() {
        try? FileManager.default.createDirectory(at: store.folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(store.folder)
    }

    // MARK: Trying a skill

    /// Starts listening for a test sentence, or ends it and runs the skill on it.
    func speak(with dictation: DictationSession) {
        guard trial == .listening else {
            if let reason = dictation.startTest() {
                trial = .failed("\(reason).")
            } else {
                trial = .listening
            }
            return
        }
        trial = .writing
        Task {
            guard let heard = await dictation.endTest(), !heard.isEmpty else {
                trial = .failed("Nothing was heard. Speak a full sentence, then stop.")
                return
            }
            said = heard
            await run()
        }
    }

    func runAgain() {
        guard !said.isEmpty, trial != .listening else { return }
        trial = .writing
        Task { await run() }
    }

    private func run() async {
        let skill = selected
        guard skill.rewrites else {
            wrote = said
            trial = .idle
            return
        }
        guard let rewriter else {
            trial = .failed("Choose who writes first.")
            return
        }
        do {
            let text = try await rewriter.rewrite(said, with: skill)
            // The person may have moved to another skill while the agent wrote.
            guard skill.id == selection else { return }
            wrote = text
            trial = .idle
        } catch {
            guard skill.id == selection else { return }
            trial = .failed(
                rewriter.sendsTo == nil
                    ? "The local model could not write this. Try again."
                    : Self.trialTrouble(
                        with: rewriter.name, reason: (error as? Rewriter.Failed)?.reason ?? .noAnswer))
        }
    }

    static func trialTrouble(with name: String, reason: Rewriter.Failed.Reason) -> String {
        switch reason {
        case .notSignedIn: "\(name) is not signed in. Sign in to it in Terminal, then try again."
        case .limitReached: "\(name) has reached its usage limit. Try again later."
        case .tookTooLong: "\(name) took too long. Check that this Mac is online."
        case .tooLong, .noAnswer: "\(name) did not answer. Check that it is signed in and online."
        }
    }

    private func forgetTrial() {
        guard trial != .listening else { return }
        trial = .idle
        said = ""
        wrote = ""
    }
}
