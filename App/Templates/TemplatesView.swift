import DotHearCore
import SwiftUI

/// Templates: every template as a row, and the page of the one being changed. From
/// `mockups/templates.html`.
struct TemplatesView: View {
    @Environment(Skills.self) private var skills

    private var templates: Templates { skills.templates }

    var body: some View {
        if templates.isEditing {
            TemplatePage(template: templates.selected).id(templates.selected.id)
        } else {
            list
        }
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageHead(
                    title: "Templates",
                    about: "A template says what goes in a meeting's summary. Each one is a Markdown file."
                ) {
                    Button("Open templates folder") { templates.showFolder() }
                        .buttonStyle(QuietButtonStyle())
                    Button {
                        templates.create()
                    } label: {
                        Labeled("New template", icon: "plus")
                    }
                    .buttonStyle(LineButtonStyle())
                }
                PageRule()
                ListHeading("Your templates")
                if templates.own.isEmpty {
                    Text("None yet. Write one for the meetings that need more than a paragraph.")
                        .font(.system(size: 13))
                        .foregroundStyle(Tokens.ink2)
                        .padding(.top, 12)
                } else {
                    rows(templates.own)
                }
                ListHeading("Comes with dotHear")
                rows(SummaryTemplate.builtIn)
            }
            .padding(.horizontal, Tokens.pageSide)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func rows(_ list: [SummaryTemplate]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { index, template in
                let used = templates.everyID == template.id ? "Every meeting" : "When you pick it"
                if index > 0 { PageRule(soft: true) }
                Button {
                    templates.selection = template.id
                    templates.isEditing = true
                } label: {
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(template.name)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Tokens.ink)
                            Text(template.gist)
                                .font(.system(size: 12.5))
                                .foregroundStyle(Tokens.ink2)
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(used).frame(width: 168, alignment: .leading)
                    }
                    .font(.system(size: 12.5))
                    .foregroundStyle(Tokens.ink2)
                    .lineLimit(1)
                }
                .buttonStyle(HomeRowStyle())
                .padding(.horizontal, -HomeRow.pad)
                .accessibilityLabel("\(template.name). \(template.gist). \(used)")
            }
        }
    }
}

/// One template: when it is used, who writes with it, and its words.
private struct TemplatePage: View {
    let template: SummaryTemplate
    @Environment(Skills.self) private var skills
    @Environment(Questions.self) private var questions
    @Environment(\.openWindow) private var openWindow
    @AppStorage(SettingsPane.key) private var settingsPane = SettingsPane.general.rawValue
    @State private var draft: String

    init(template: SummaryTemplate) {
        self.template = template
        _draft = State(initialValue: template.instructions)
    }

    private var templates: Templates { skills.templates }
    private var trimmedDraft: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            BackLink("Templates", help: "Back to all templates (⌘[)") { templates.isEditing = false }
            page
        }
        // Typing saves by itself, once the person pauses.
        .task(id: draft) {
            guard !template.isBuiltIn, trimmedDraft != template.instructions else { return }
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            var changed = template
            changed.instructions = trimmedDraft
            templates.save(changed)
        }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(template.name)
                    .font(.system(size: 22, weight: .semibold))
                    .tracking(-0.3)
                    .foregroundStyle(Tokens.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(template.url?.shortPath ?? "Comes with dotHear")
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink2)
                    .textSelection(.enabled)
                    .padding(.top, 3)

                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 14) {
                    GridRow {
                        label("Use for")
                        use
                    }
                    GridRow {
                        label("Written by")
                        writer
                    }
                }
                .padding(.top, 22)

                Text("Template")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Tokens.ink)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 28)
                words.padding(.top, 8)
                note.padding(.top, 10)

                if !template.isBuiltIn {
                    HStack {
                        Label(
                            trimmedDraft == template.instructions ? "Saved to the file" : "Saving",
                            systemImage: trimmedDraft == template.instructions ? "checkmark" : "ellipsis"
                        )
                        .font(Tokens.small)
                        .foregroundStyle(Tokens.ink2)
                        Spacer()
                        Button("Delete template") {
                            questions.ask(
                                "Move “\(template.name)” to the Trash?",
                                message:
                                    "The file \(template.id) goes to the Trash. You can put it back from there. Summaries already written with it stay as they are.",
                                action: "Move to Trash"
                            ) { templates.moveToTrash(template) }
                        }
                        .buttonStyle(LineButtonStyle())
                    }
                    .padding(.top, 28)
                }
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding(EdgeInsets(top: 6, leading: Tokens.pageSide, bottom: 32, trailing: Tokens.pageSide))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func label(_ words: String) -> some View {
        Text(words)
            .font(Tokens.label)
            .foregroundStyle(Tokens.ink2)
            .frame(width: 84, alignment: .leading)
    }

    private func quiet(_ words: String) -> some View {
        Text(words)
            .font(Tokens.small)
            .foregroundStyle(Tokens.ink2)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Use for

    @ViewBuilder private var use: some View {
        HStack(spacing: 10) {
            if templates.everyID == template.id {
                Text("Every meeting.").font(Tokens.body).foregroundStyle(Tokens.ink)
                if template.shapes {
                    Button("Use only when picked") { templates.everyID = SummaryTemplate.standard.id }
                        .buttonStyle(LineButtonStyle())
                }
            } else {
                Text("Meetings where you pick it.").font(Tokens.body).foregroundStyle(Tokens.ink)
                Button("Use for every meeting") { templates.everyID = template.id }
                    .buttonStyle(LineButtonStyle())
            }
        }
    }

    // MARK: Written by

    private var writer: some View {
        HStack(spacing: 10) {
            Text(writerName).font(Tokens.body.weight(.semibold)).foregroundStyle(Tokens.ink)
            Button(skills.writer == .none ? "Choose in Settings" : "Change in Settings") {
                settingsPane = SettingsPane.summaries.rawValue
                openWindow(id: SettingsPane.window)
            }
            .buttonStyle(LineButtonStyle())
            if skills.writer == .local { Stay() }
        }
    }

    private var writerName: String {
        switch skills.writer {
        case .none: "No one yet"
        case .local: "The local model"
        case .agent(let kind): kind.displayName
        }
    }

    // MARK: The words

    @ViewBuilder private var words: some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        Group {
            if template.isBuiltIn {
                Text(template.shapes ? template.instructions : "\(template.gist).")
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            } else {
                TextEditor(text: $draft)
                    .scrollContentBackground(.hidden)
                    .tint(Tokens.ink)
                    .padding(EdgeInsets(top: 10, leading: 7, bottom: 10, trailing: 7))
                    .frame(minHeight: 240)
                    .accessibilityLabel("Template")
            }
        }
        .font(.system(size: 13.5))
        .lineSpacing(4)
        .foregroundStyle(Tokens.ink)
        .background(Tokens.raised, in: shape)
        .overlay(shape.strokeBorder(Tokens.line, lineWidth: 1))
    }

    @ViewBuilder private var note: some View {
        if !template.isBuiltIn {
            quiet(
                "The first heading is the template's name. Each heading after it becomes a part of the summary, and the words under it say what to write there. Action items are always listed by themselves, below the summary."
            )
        } else if template.shapes {
            HStack(spacing: 10) {
                Button("Make a copy to change") { templates.copy(template) }
                    .buttonStyle(LineButtonStyle())
                quiet("The copy is a file of your own in the templates folder.")
            }
        }
    }
}

/// Which template the next summary of a meeting is written with. Choosing changes
/// nothing until the person asks for the summary.
struct TemplatePicker: View {
    @Binding var id: String
    let templates: Templates

    var body: some View {
        HStack(spacing: 8) {
            Text("Template").font(Tokens.small).foregroundStyle(Tokens.ink2)
            Menu {
                ForEach(templates.own) { row($0) }
                if !templates.own.isEmpty { Divider() }
                ForEach(SummaryTemplate.builtIn) { row($0) }
            } label: {
                // One text, so the arrow stays after the name: a menu's label puts a
                // picture of its own first.
                Text(templates.template(id).name + "  ")
                    + Text(Image(systemName: "chevron.down")).font(.system(size: 9, weight: .semibold))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .font(Tokens.body)
            .foregroundStyle(Tokens.ink)
            .fixedSize()
            .padding(.horizontal, 11)
            .frame(height: Tokens.controlHeight)
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: Tokens.controlRadius))
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.controlRadius).strokeBorder(Tokens.line, lineWidth: 1)
            )
            .modifier(KeyboardRing(radius: Tokens.controlRadius))
            .accessibilityLabel("Template")
            .accessibilityValue(templates.template(id).name)
        }
    }

    private func row(_ template: SummaryTemplate) -> some View {
        Toggle(
            template.name,
            isOn: Binding(
                get: { templates.template(id).id == template.id }, set: { _ in id = template.id }))
    }
}
