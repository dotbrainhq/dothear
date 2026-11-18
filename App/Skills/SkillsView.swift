import DotHearCore
import SwiftUI

/// Skills: every skill as a row, and the page of the one being changed. From
/// `mockups/frame.html`.
struct SkillsView: View {
    @Environment(Skills.self) private var skills

    var body: some View {
        if skills.isEditing {
            SkillPage(skill: skills.selected).id(skills.selected.id)
        } else {
            list
        }
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageHead(
                    title: "Skills",
                    about: "A skill says how dotHear writes what you dictate. Each one is a Markdown file."
                ) {
                    Button("Open skills folder") { skills.showFolder() }
                        .buttonStyle(QuietButtonStyle())
                    Button {
                        skills.create()
                    } label: {
                        Labeled("New skill", icon: "plus")
                    }
                    .buttonStyle(LineButtonStyle())
                }
                PageRule()
                ListHeading("Your skills")
                if skills.own.isEmpty {
                    Text("None yet. Write one for the apps where plain words are not enough.")
                        .font(.system(size: 13))
                        .foregroundStyle(Tokens.ink2)
                        .padding(.top, 12)
                } else {
                    rows(skills.own)
                }
                ListHeading("Comes with dotHear")
                rows(Skill.builtIn)
            }
            .padding(.horizontal, Tokens.pageSide)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func rows(_ list: [Skill]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { index, skill in
                if index > 0 { PageRule(soft: true) }
                Button {
                    skills.selection = skill.id
                    skills.isEditing = true
                } label: {
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(skill.name)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Tokens.ink)
                            Text(gist(skill))
                                .font(.system(size: 12.5))
                                .foregroundStyle(Tokens.ink2)
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(used(skill))
                            .frame(width: 168, alignment: .leading)
                        Text(writer(skill))
                            .frame(width: 132, alignment: .leading)
                    }
                    .font(.system(size: 12.5))
                    .foregroundStyle(Tokens.ink2)
                    .lineLimit(1)
                }
                .buttonStyle(HomeRowStyle())
                .padding(.horizontal, -HomeRow.pad)
                .accessibilityLabel("\(skill.name). \(gist(skill)). \(used(skill)). \(writer(skill))")
            }
        }
    }

    /// What the skill does, in its own first sentence.
    private func gist(_ skill: Skill) -> String {
        switch skill.id {
        case Skill.plain.id: return "Your exact words, pasted at once"
        case Skill.polished.id: return "Fixes filler and punctuation, keeps your words"
        default:
            let line = skill.instructions.components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .first { !$0.isEmpty && !$0.hasPrefix("#") }
            return line ?? "No instructions yet"
        }
    }

    private func used(_ skill: Skill) -> String {
        var places = skill.apps
        if skills.everywhereID == skill.id { places.append(places.isEmpty ? "Every other app" : "every other app") }
        return places.isEmpty ? "No app yet" : places.joined(separator: ", ")
    }

    private func writer(_ skill: Skill) -> String {
        guard skill.rewrites else { return "No writer needed" }
        switch skills.writer {
        case .none: return "No writer yet"
        case .local: return "The local model"
        case .agent(let kind): return kind.displayName
        }
    }
}

/// One skill: where it is used, who writes for it, its instructions, and a try-out.
private struct SkillPage: View {
    let skill: Skill
    @Environment(Skills.self) private var skills
    @Environment(\.openWindow) private var openWindow
    @AppStorage(SettingsPane.key) private var settingsPane = SettingsPane.general.rawValue
    @Environment(DictationSession.self) private var dictation
    @State private var draft: String
    @Environment(Questions.self) private var questions

    init(skill: Skill) {
        self.skill = skill
        _draft = State(initialValue: skill.instructions)
    }

    private var trimmedDraft: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            BackLink("Skills", help: "Back to all skills (⌘[)") { skills.isEditing = false }
            page
        }

        // Typing saves by itself, once the person pauses.
        .task(id: draft) {
            guard !skill.isBuiltIn, trimmedDraft != skill.instructions else { return }
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            var changed = skill
            changed.instructions = trimmedDraft
            skills.save(changed)
        }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(skill.name)
                    .font(.system(size: 22, weight: .semibold))
                    .tracking(-0.3)
                    .foregroundStyle(Tokens.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(skill.url?.shortPath ?? "Comes with dotHear")
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink2)
                    .textSelection(.enabled)
                    .padding(.top, 3)

                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 14) {
                    GridRow {
                        label("Use in")
                        places
                    }
                    GridRow {
                        label("Shortcut")
                        HStack(spacing: 6) {
                            Kbd(DictationShortcut.shared.label)
                            Text("The one shortcut picks this skill in those apps")
                                .font(Tokens.small).foregroundStyle(Tokens.ink2)
                        }
                    }
                    GridRow {
                        label("Written by")
                        writer
                    }
                }
                .padding(.top, 22)

                if skill.rewrites {
                    heading("Instructions").padding(.top, 28)
                    instructions.padding(.top, 8)
                    heading("Try it with your voice").padding(.top, 28)
                    TryOut(skill: skill).padding(.top, 8)
                }

                if !skill.isBuiltIn {
                    HStack {
                        Label(
                            trimmedDraft == skill.instructions ? "Saved to the file" : "Saving",
                            systemImage: trimmedDraft == skill.instructions ? "checkmark" : "ellipsis"
                        )
                        .font(Tokens.small)
                        .foregroundStyle(Tokens.ink2)
                        Spacer()
                        Button("Delete skill") {
                            questions.ask(
                                "Move “\(skill.name)” to the Trash?",
                                message:
                                    "The file \(skill.id) goes to the Trash. You can put it back from there.",
                                action: "Move to Trash"
                            ) { skills.moveToTrash(skill) }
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

    private func heading(_ words: String) -> some View {
        Text(words)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Tokens.ink)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Use in

    private var places: some View {
        let isEverywhere = skills.everywhereID == skill.id
        return Flow(spacing: 6) {
            ForEach(skill.apps, id: \.self) { app in
                Chip(words: app, removeLabel: "Stop using \(skill.name) in \(app)") {
                    skills.removeApp(app, from: skill)
                }
            }
            if isEverywhere {
                Chip(
                    words: "Every other app",
                    removeLabel: "Use Plain in every other app",
                    // Plain is what is left when nothing else is chosen, so it cannot be removed.
                    remove: skill.rewrites ? { skills.everywhereID = Skill.plain.id } : nil)
            }
            if !skill.isBuiltIn {
                Button {
                    skills.addApp(to: skill)
                } label: {
                    Labeled("Add app", icon: "plus")
                }
                .buttonStyle(LineButtonStyle())
            }
            if !isEverywhere {
                Button("Use in every other app") { skills.everywhereID = skill.id }
                    .buttonStyle(LineButtonStyle())
            }
        }
    }

    // MARK: Written by

    @ViewBuilder private var writer: some View {
        if skill.rewrites {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Text(writerName).font(Tokens.body).foregroundStyle(Tokens.ink)
                    Button(skills.writer == .none ? "Choose in Settings" : "Change in Settings") {
                        settingsPane = SettingsPane.summaries.rawValue
                        openWindow(id: SettingsPane.window)
                    }
                    .buttonStyle(LineButtonStyle())
                }
                Text(writerNote)
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink2)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Stay(more: "Your exact words, pasted at once.")
        }
    }

    private var writerName: String {
        switch skills.writer {
        case .none: "No one yet"
        case .local: "The local model"
        case .agent(let kind): kind.displayName
        }
    }

    private var writerNote: String {
        if let rewriter = skills.rewriter {
            guard let company = rewriter.sendsTo else {
                return "Rewrites what you dictate with this skill on this Mac. Nothing leaves it. Every skill and every summary uses the same writer."
            }
            return
                "Sends what you dictate with this skill to \(company), through \(rewriter.name) on this Mac and its own sign-in. Every skill and every summary uses the same writer."
        }
        if let trouble = skills.writerTrouble {
            return "\(trouble). Until that changes, your exact words are pasted."
        }
        return "Choose the local model or your own agent to write with this skill. Until then your exact words are pasted, and nothing leaves this Mac."
    }

    // MARK: Instructions

    @ViewBuilder private var instructions: some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        Group {
            if skill.isBuiltIn {
                Text(skill.instructions)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            } else {
                TextEditor(text: $draft)
                    .scrollContentBackground(.hidden)
                    .tint(Tokens.ink)
                    .padding(EdgeInsets(top: 10, leading: 7, bottom: 10, trailing: 7))
                    .frame(minHeight: 190)
                    .accessibilityLabel("Skill instructions")
            }
        }
        .font(.system(size: 13.5))
        .lineSpacing(4)
        .foregroundStyle(Tokens.ink)
        .background(Tokens.raised, in: shape)
        .overlay(shape.strokeBorder(Tokens.line, lineWidth: 1))
    }
}

/// "You said" beside what the skill wrote. Nothing is pasted anywhere during a test.
private struct TryOut: View {
    let skill: Skill
    @Environment(Skills.self) private var skills
    @Environment(DictationSession.self) private var dictation

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                side("You said", skills.said, empty: "Speak a sentence the way you would dictate it.")
                side(
                    "\(skill.name) wrote", skills.wrote,
                    empty: "What \(skill.name) makes of it shows here.")
            }
            HStack(spacing: 8) {
                Button {
                    skills.speak(with: dictation)
                } label: {
                    if skills.trial == .listening {
                        Labeled("Stop and write", icon: "stop.fill")
                    } else {
                        Labeled("Speak a new test", icon: "mic.fill")
                    }
                }
                .buttonStyle(LineButtonStyle())
                .disabled(skills.trial == .writing)
                Button("Run again") { skills.runAgain() }
                    .buttonStyle(LineButtonStyle())
                    .disabled(skills.said.isEmpty || skills.trial == .writing || skills.trial == .listening)
                switch skills.trial {
                case .listening: Sign(state: .listening(elapsed: ""))
                case .writing: Sign(state: .busy("Writing"))
                default: EmptyView()
                }
                Spacer(minLength: 0)
            }
            if case .failed(let reason) = skills.trial {
                Label(reason, systemImage: "exclamationmark.circle")
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink)
            }
            Text("Nothing is pasted anywhere during a test.")
                .font(Tokens.small)
                .foregroundStyle(Tokens.ink2)
        }
    }

    private func side(_ title: String, _ words: String, empty: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        return VStack(alignment: .leading, spacing: 5) {
            Text(title).font(Tokens.sectionTitle).foregroundStyle(Tokens.ink2)
            Text(words.isEmpty ? empty : words)
                .font(.system(size: 13.5))
                .lineSpacing(3)
                .foregroundStyle(words.isEmpty ? Tokens.ink2 : Tokens.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
        .background(Tokens.raised, in: shape)
        .overlay(shape.strokeBorder(Tokens.line, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// An app a skill is used in, with a way to take it off.
private struct Chip: View {
    let words: String
    let removeLabel: String
    var remove: (() -> Void)?

    var body: some View {
        HStack(spacing: 2) {
            Text(words).font(Tokens.body).foregroundStyle(Tokens.ink)
            if let remove {
                Button(action: remove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Tokens.ink2)
                        .frame(width: 22, height: Tokens.controlHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .modifier(KeyboardRing(radius: 5))
                .accessibilityLabel(removeLabel)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, remove == nil ? 10 : 2)
        .frame(height: Tokens.controlHeight)
        .background(Tokens.accentSoft, in: RoundedRectangle(cornerRadius: Tokens.controlRadius))
    }
}

/// Lays chips and buttons out in rows, wrapping when a row is full.
private struct Flow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let points = arrange(width: bounds.width, subviews).points
        for (subview, point) in zip(subviews, points) {
            subview.place(
                at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, _ subviews: Subviews) -> (size: CGSize, points: [CGPoint]) {
        var points: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + rowHeight), points)
    }
}
