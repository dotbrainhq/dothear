import AppKit
import DotHearCore
import SwiftUI

/// The person's skills, the agent that writes for them, and the skill on screen.
@Observable
final class Skills {
    static let engineKey = "engine"
    static let everywhereKey = "everywhereSkill"

    /// A try-out on the Skills screen.
    enum Trial: Equatable {
        case idle, listening, writing
        case failed(String)
    }

    let store: SkillStore
    private(set) var own: [Skill] = []
    /// The agent tools found on this Mac.
    private(set) var agents: [AgentCLI] = []
    /// True while the main window shows skills instead of meetings.
    var isShown = false
    var selection = Skill.plain.id {
        didSet { if selection != oldValue { forgetTrial() } }
    }
    /// Set when a skill file could not be written or removed. Shown once, in plain words.
    var trouble: String?
    /// The agent that writes for every skill. Nil until the person picks one: nothing
    /// leaves this Mac before that.
    var engine: AgentCLI.Kind? {
        didSet { UserDefaults.standard.set(engine?.rawValue, forKey: Self.engineKey) }
    }
    /// The skill for apps that have none of their own.
    var everywhereID: String {
        didSet { UserDefaults.standard.set(everywhereID, forKey: Self.everywhereKey) }
    }

    private(set) var trial = Trial.idle
    private(set) var said = ""
    private(set) var wrote = ""

    init() {
        let defaults = UserDefaults.standard
        var folder = MeetingStore.defaultFolder.appending(path: "Skills", directoryHint: .isDirectory)
        #if DEBUG
            // `-skillsFolder <path>` keeps a check away from the person's own skills.
            if let path = defaults.string(forKey: "skillsFolder") {
                folder = URL(filePath: path, directoryHint: .isDirectory)
            }
        #endif
        store = SkillStore(folder: folder)
        engine = defaults.string(forKey: Self.engineKey).flatMap(AgentCLI.Kind.init)
        everywhereID = defaults.string(forKey: Self.everywhereKey) ?? Skill.plain.id
        reload()
        Task { agents = await AgentLocator().findAll() }
        #if DEBUG
            // `-showSkills YES` opens on the Skills screen; `-skill <file>` picks one;
            // `-trySaid "words"` runs the try-out on those words.
            isShown = defaults.bool(forKey: "showSkills")
            if let picked = defaults.string(forKey: "skill") { selection = picked }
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

    /// Nil until an agent is both chosen and still installed.
    var rewriter: Rewriter? {
        agents.first { $0.kind == engine }.map { Rewriter(cli: $0) }
    }

    func skill(appName: String?, bundleID: String?) -> Skill {
        Skill.pick(from: own, appName: appName, bundleID: bundleID, fallback: everywhere)
    }

    /// Reads the folder again: the files can be edited in any other app.
    func reload() {
        own = store.all()
    }

    // MARK: Changing skills

    func create() {
        do {
            let skill = try store.create(named: "New skill")
            reload()
            selection = skill.id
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
                "\(rewriter.cli.kind.displayName) did not answer. Check that it is signed in and online.")
        }
    }

    private func forgetTrial() {
        guard trial != .listening else { return }
        trial = .idle
        said = ""
        wrote = ""
    }
}
