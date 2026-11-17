import Foundation
import Testing

@testable import DotHearCore

private let anywhere = URL(fileURLWithPath: "/skills/support-chat.md")

struct SkillFileTests {
    @Test func readsAppsAndNameFromTheFile() {
        let skill = SkillFile.skill(
            from: "---\napps: Slack, Google Chrome\n---\n# Support chat\nShort sentences.\n",
            at: anywhere)
        #expect(skill.id == "support-chat.md")
        #expect(skill.name == "Support chat")
        #expect(skill.apps == ["Slack", "Google Chrome"])
        #expect(skill.instructions == "# Support chat\nShort sentences.")
    }

    @Test func aPlainGuideIsASkillNamedAfterItsFile() {
        let skill = SkillFile.skill(from: "Write like a pirate.\n", at: anywhere)
        #expect(skill.name == "Support chat")
        #expect(skill.apps.isEmpty)
        #expect(skill.instructions == "Write like a pirate.")
    }

    @Test func writesBackWhatItRead() {
        let text = "---\napps: Slack, Mail\n---\n# Email\nBe brief.\n"
        #expect(SkillFile.text(for: SkillFile.skill(from: text, at: anywhere)) == text)
        let bare = "# Email\nBe brief.\n"
        #expect(SkillFile.text(for: SkillFile.skill(from: bare, at: anywhere)) == bare)
    }

    @Test func makesFileNamesFromSkillNames() {
        #expect(SkillFile.slug(for: "Support chat") == "support-chat")
        #expect(SkillFile.slug(for: "  Réponse / e-mail!  ") == "réponse-e-mail")
        #expect(SkillFile.slug(for: "!!!") == "skill")
    }
}

struct SkillPickTests {
    private let slack = Skill(id: "a.md", name: "Slack reply", instructions: "x", apps: ["Slack"])
    private let mail = Skill(id: "b.md", name: "Email", instructions: "y", apps: ["com.apple.mail"])

    @Test func picksTheSkillTiedToTheApp() {
        let skills = [slack, mail]
        #expect(Skill.pick(from: skills, appName: "slack", bundleID: nil, fallback: .plain) == slack)
        #expect(
            Skill.pick(from: skills, appName: "Mail", bundleID: "com.apple.mail", fallback: .plain)
                == mail)
    }

    @Test func fallsBackWhenNoSkillIsTiedToTheApp() {
        #expect(
            Skill.pick(from: [slack], appName: "Notes", bundleID: "com.apple.Notes", fallback: .polished)
                == .polished)
        #expect(Skill.pick(from: [], appName: nil, bundleID: nil, fallback: .plain) == .plain)
    }

    @Test func onlyPlainLeavesTheWordsAlone() {
        #expect(!Skill.plain.rewrites)
        #expect(Skill.polished.rewrites)
        #expect(slack.rewrites)
    }
}

struct SkillStoreTests {
    private func store() -> SkillStore {
        SkillStore(
            folder: FileManager.default.temporaryDirectory
                .appendingPathComponent("dothear-skills-\(UUID().uuidString)"))
    }

    @Test func createsSavesAndListsSkills() throws {
        let store = store()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        #expect(store.all().isEmpty)

        var chat = try store.create(named: "Support chat")
        let second = try store.create(named: "Support chat")
        #expect(chat.id == "support-chat.md")
        #expect(second.id == "support-chat-2.md")

        chat.apps = ["Slack"]
        chat.instructions = "# Chat\nNo sign-off."
        try store.save(chat)
        let read = store.all()
        #expect(read.map(\.name) == ["Chat", "Support chat"])
        #expect(read[0].apps == ["Slack"])
        #expect(read[0].id == "support-chat.md")
    }
}
