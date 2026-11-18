import Foundation
import Testing

@testable import DotHearCore

private final class TemplateWriter: Writing, @unchecked Sendable {
    let isSmall: Bool
    let roomForText: Int
    let sendsTo: String? = nil
    private var answers: [String]
    private(set) var asked: [(rules: String, text: String)] = []

    init(_ answers: [String], isSmall: Bool = false, room: Int = 10_000) {
        self.answers = answers
        self.isSmall = isSmall
        roomForText = room
    }

    var name: String { "Test writer" }

    func write(rules: String, text: String) async throws -> String {
        asked.append((rules, text))
        guard !answers.isEmpty else { throw Rewriter.Failed() }
        return answers.removeFirst()
    }
}

private let supplierCall = SummaryTemplate(
    id: "supplier-call.md", name: "Supplier call",
    instructions: "# Supplier call\nKeep it short.\n\n## Prices\nEvery price said.\n\n## Action items\nWhat we wait on.",
    url: URL(fileURLWithPath: "/templates/supplier-call.md"))

struct TemplateFileTests {
    private let anywhere = URL(fileURLWithPath: "/templates/supplier-call.md")

    @Test func theFirstHeadingIsTheName() {
        let template = TemplateFile.template(from: "# Supplier call\n\n## Prices\nEvery price.\n", at: anywhere)
        #expect(template.id == "supplier-call.md")
        #expect(template.name == "Supplier call")
        #expect(template.instructions == "# Supplier call\n\n## Prices\nEvery price.")
        #expect(!template.isBuiltIn)
        #expect(template.shapes)
    }

    @Test func frontMatterIsLeftOut() {
        let template = TemplateFile.template(from: "---\ntags: work\n---\nOnly the prices.\n", at: anywhere)
        #expect(template.name == "Supplier call")
        #expect(template.instructions == "Only the prices.")
    }

    @Test func saysWhatItIsForInItsFirstSentence() {
        #expect(supplierCall.gist == "Keep it short.")
        #expect(SummaryTemplate.standUp.gist == "Notes from a short team check-in. One line for each point.")
        #expect(SummaryTemplate.standard.gist.hasPrefix("One short paragraph"))
    }

    @Test func standardAsksForNothingOfItsOwn() {
        #expect(!SummaryTemplate.standard.shapes)
        #expect(SummaryTemplate.standard.isBuiltIn)
        #expect(SummaryTemplate.builtIn.map(\.name) == ["Standard", "One to one", "Customer call", "Stand-up"])
    }

    @Test func aTemplateThatIsGoneFallsBackToStandard() {
        let all = SummaryTemplate.builtIn + [supplierCall]
        #expect(SummaryTemplate.pick("supplier-call.md", from: all) == supplierCall)
        #expect(SummaryTemplate.pick("deleted.md", from: all) == .standard)
        #expect(SummaryTemplate.pick(nil, from: all) == .standard)
    }
}

struct TemplateStoreTests {
    private func scratch() -> TemplateStore {
        TemplateStore(
            folder: FileManager.default.temporaryDirectory
                .appendingPathComponent("dothear-templates-\(UUID().uuidString)"))
    }

    @Test func aNewTemplateIsAFileWithStarterWords() throws {
        let store = scratch()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        let made = try store.create(named: "Supplier call")
        #expect(made.id == "supplier-call.md")
        let again = try store.create(named: "Supplier call")
        #expect(again.id == "supplier-call-2.md")
        let all = store.all()
        #expect(all.count == 2)
        #expect(all[0].name == "Supplier call")
        #expect(all[0].instructions.contains("## Decided"))
    }

    @Test func aCopyOfOneOfOursIsTheirOwnFile() throws {
        let store = scratch()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        let copy = try store.copy(of: .standUp)
        #expect(copy.name == "Stand-up copy")
        #expect(copy.id == "stand-up-copy.md")
        let read = try #require(store.all().first)
        #expect(read.name == "Stand-up copy")
        #expect(read.instructions.hasPrefix("# Stand-up copy\n"))
        #expect(read.instructions.contains("## Blocked"))
    }

    @Test func savingWritesTheWordsBack() throws {
        let store = scratch()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        var made = try store.create(named: "Weekly")
        made.instructions = "# Weekly\n\n## Numbers\nEvery number said."
        try store.save(made)
        #expect(store.all().first?.instructions == "# Weekly\n\n## Numbers\nEvery number said.")
    }

    @Test func otherFilesInTheFolderAreNotTemplates() throws {
        let store = scratch()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        _ = try store.create(named: "Weekly")
        try "notes".write(
            to: store.folder.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
        #expect(store.all().map(\.name) == ["Weekly"])
    }
}

struct SummaryTextTests {
    @Test func oneParagraphStaysAsItWas() {
        #expect(SummaryText.normalized("The form goes live Thursday. Slots are next.")
            == "The form goes live Thursday. Slots are next.")
        #expect(SummaryText.normalized("The form goes live Thursday.\nSlots are next.")
            == "The form goes live Thursday. Slots are next.")
    }

    @Test func headingsParagraphsAndListsAreKept() {
        let text = "## Prices\nOat milk is 14 a case.\nUp from 12.\n\n**Delivery**\n* Tuesdays\n- Before nine\n"
        #expect(SummaryText.blocks(in: text) == [
            .heading("Prices"), .paragraph("Oat milk is 14 a case. Up from 12."),
            .heading("Delivery"), .list(["Tuesdays", "Before nine"]),
        ])
        #expect(SummaryText.normalized(text)
            == "### Prices\n\nOat milk is 14 a case. Up from 12.\n\n### Delivery\n\n- Tuesdays\n- Before nine")
    }

    @Test func boldInsideASentenceIsNotAHeading() {
        #expect(SummaryText.blocks(in: "**Dana** sends the hours, **today**")
            == [.paragraph("**Dana** sends the hours, **today**")])
    }

    @Test func emptyPartsAndRepeatedNamesAreDropped() {
        let answer = "# Supplier call\n## Summary\n## Prices\n## Delivery\nTuesdays.\n## Still open\n"
        #expect(SummaryText.shaped(answer, dropping: ["summary", "Supplier call"])
            == "### Delivery\n\nTuesdays.")
    }
}

struct TemplatedSummaryTests {
    private let lines = [
        TranscriptLine(speaker: .them, text: "Oat milk goes up to 14 a case.", start: 2, isFinal: true),
        TranscriptLine(speaker: .me, text: "I'll send the new order by Friday.", start: 9, isFinal: true),
    ]

    private var meeting: Meeting {
        Meeting(title: "Supplier", started: .now, duration: 30, lines: lines)
    }

    @Test func aLargeWriterKeepsTheTemplatesParts() async throws {
        let writer = TemplateWriter([
            "SUMMARY\n## Prices\nOat milk is 14 a case.\n\n## Action items\n- We wait on the price list\n\nACTIONS\n- Me: send the new order by Friday"
        ])
        let summary = try await Summarizer(writer: writer, template: supplierCall).summarize(meeting)
        #expect(summary.text
            == "### Prices\n\nOat milk is 14 a case.\n\n### Action items\n\n- We wait on the price list")
        #expect(summary.actions == [ActionItem(text: "Send the new order by Friday", owner: .me)])
        #expect(summary.template == "Supplier call")
        #expect(writer.asked.count == 1)
        #expect(writer.asked[0].rules.contains("Template:\n# Supplier call\nKeep it short."))
        #expect(writer.asked[0].rules.contains("ACTIONS"))
    }

    @Test func aSmallWriterIsAskedForThePartsThenTheActions() async throws {
        let writer = TemplateWriter(
            ["# Supplier call\n**Prices**\nOat milk is 14 a case.", "- Me: send the new order by Friday"],
            isSmall: true)
        let summary = try await Summarizer(writer: writer, template: supplierCall).summarize(meeting)
        #expect(summary.text == "### Prices\n\nOat milk is 14 a case.")
        #expect(summary.actions.map(\.text) == ["Send the new order by Friday"])
        #expect(writer.asked.count == 2)
        #expect(writer.asked[0].rules.contains("Template:\n# Supplier call"))
        #expect(writer.asked[1].rules == Summarizer.actionRules)
    }

    @Test func theTemplatesOwnWordsAreNotSaidBack() async throws {
        let writer = TemplateWriter(
            ["Keep it short.\n\n## Prices\nEvery price said.\nOat milk is 14 a case.\n\n## Action items\nWhat we wait on.", "- none"],
            isSmall: true)
        let summary = try await Summarizer(writer: writer, template: supplierCall).summarize(meeting)
        #expect(summary.text == "### Prices\n\nEvery price said. Oat milk is 14 a case.")
    }

    @Test func aLongMeetingIsJoinedWithTheSameTemplate() async throws {
        let writer = TemplateWriter(
            [
                "SUMMARY\n## Prices\nOat milk is 14.\nACTIONS\n- none",
                "SUMMARY\n## Prices\nNothing new.\nACTIONS\n- Me: send the new order by Friday",
                "## Prices\nOat milk is 14 a case.",
            ], room: 60)
        let summary = try await Summarizer(writer: writer, template: supplierCall).summarize(meeting)
        #expect(writer.asked.count == 3)
        #expect(writer.asked[2].rules.contains("Template:\n# Supplier call"))
        #expect(writer.asked[2].text == "### Prices\n\nOat milk is 14.\n\n### Prices\n\nNothing new.")
        #expect(summary.text == "### Prices\n\nOat milk is 14 a case.")
        #expect(summary.actions.count == 1)
    }

    @Test func standardIsWrittenAsBefore() async throws {
        let writer = TemplateWriter(["SUMMARY\nPrices went up.\nACTIONS\n- none"])
        let summary = try await Summarizer(writer: writer, template: .standard).summarize(meeting)
        #expect(summary.text == "Prices went up.")
        #expect(summary.template == nil)
        #expect(writer.asked[0].rules == Summarizer.bothRules)
    }

    @Test func anAnswerWithNothingInItFails() async {
        let writer = TemplateWriter(["SUMMARY\n## Prices\n\nACTIONS\n- none"])
        await #expect(throws: Rewriter.Failed.self) {
            try await Summarizer(writer: writer, template: supplierCall).summarize(meeting)
        }
    }

    @Test func theFileKeepsThePartsAndTheTemplatesName() throws {
        var meeting = meeting
        meeting.summary = MeetingSummary(
            text: "### Prices\n\nOat milk is 14 a case.\n\n### Delivery\n\n- Tuesdays\n- Before nine",
            actions: [ActionItem(text: "Send the new order by Friday", owner: .me)],
            writer: "The local model", template: "Supplier call")
        let text = MeetingFile.markdown(for: meeting)
        #expect(text.contains("summary_template: \"Supplier call\"\n"))
        #expect(text.contains("## Summary\n\n### Prices\n\nOat milk is 14 a case.\n\n### Delivery\n\n- Tuesdays\n- Before nine\n"))
        let read = try #require(MeetingFile.meeting(from: text))
        #expect(read.summary == meeting.summary)
        #expect(read.lines.count == 2)
    }

    @Test func aPlainSummaryIsSavedAsBefore() throws {
        var meeting = meeting
        meeting.summary = MeetingSummary(text: "Prices went up.", writer: "The local model")
        let text = MeetingFile.markdown(for: meeting)
        #expect(!text.contains("summary_template"))
        #expect(text.contains("## Summary\n\nPrices went up.\n"))
        #expect(MeetingFile.meeting(from: text)?.summary == meeting.summary)
    }

    @Test func aRowInAListStartsWithTheFirstThingSaid() {
        let shaped = MeetingSummary(
            text: "### Prices\n\n- Oat milk is 14 a case\n- Cups stay", writer: "x")
        #expect(shaped.gist == "Oat milk is 14 a case")
        #expect(shaped.plainText == "Prices\n\n- Oat milk is 14 a case\n- Cups stay")
        let plain = MeetingSummary(text: "Prices went up.", writer: "x")
        #expect(plain.gist == "Prices went up.")
        #expect(plain.plainText == "Prices went up.")
    }
}
