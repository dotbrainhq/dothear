import DotHearCore
import SwiftUI
import UniformTypeIdentifiers

/// One saved meeting: a nicer way to read the Markdown file on disk.
struct MeetingPage: View {
    let saved: MeetingStore.Saved
    @Environment(Library.self) private var library
    @Environment(Skills.self) private var skills
    @Environment(Ask.self) private var ask
    @Environment(\.openWindow) private var openWindow
    @AppStorage(SettingsPane.key) private var settingsPane = SettingsPane.general.rawValue
    @State private var showsSummary = false
    @State private var title = ""
    /// The tick under the name while it is typed: calls with these people take it too.
    @State private var carries = true
    @State private var query = ""
    @State private var isSearching = false
    @State private var nextMatch = 0
    @State private var headWidth: CGFloat = 0
    /// The template picked on this page. Nil until the person picks: then it is the one
    /// the summary was written with, or the one for every meeting.
    @State private var pickedTemplate: String?
    @Environment(Questions.self) private var questions
    @FocusState private var isNaming: Bool

    private var meeting: Meeting { saved.meeting }

    var body: some View {
        VStack(spacing: 0) {
            if ask.isShown {
                // Opened from an answer: the way back is the chat it came from.
                BackLink("Ask", help: "Back to Ask (⌘[)") { library.isReading = false }
            } else {
                BackLink("Meetings", help: "Back to all meetings (⌘[)") {
                    library.isReading = false
                    library.showsAll = true
                }
            }
            head
            Divider().overlay(Tokens.line)
            if showsSummary {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        summary
                        moments.padding(.horizontal, -Tokens.pageSide)
                    }
                    .padding(EdgeInsets(top: 18, leading: Tokens.pageSide, bottom: 22, trailing: Tokens.pageSide))
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(Tokens.ground)
            } else {
                TranscriptScroll(
                    lines: meeting.lines, marked: meeting.marked, query: query,
                    nextMatch: nextMatch, invited: meeting.invitedUnheard,
                    setMarked: { library.setMarked($0, line: $1, in: saved) },
                    setName: { library.setName($0, line: $1, andUnnamed: $2, in: saved) }
                ) {
                    moments
                    heading("Transcript").padding(.top, 22).padding(.bottom, 4)
                }
            }
            Divider().overlay(Tokens.line)
            HStack {
                Spacer()
                Button("Delete meeting") {
                    questions.ask(
                        "Move “\(meeting.title)” to the Trash?",
                        message:
                            "The file \(saved.url.lastPathComponent) goes to the Trash. You can put it back from there.",
                        action: "Move to Trash"
                    ) { library.moveToTrash(saved) }
                }
                    .buttonStyle(LineButtonStyle())
            }
            .padding(.horizontal, Tokens.pageSide)
            .padding(.vertical, 12)
        }
        .onAppear {
            title = meeting.listedTitle
            // A finished meeting opens on its summary, written or not; the transcript is
            // one click away.
            showsSummary = true
            #if DEBUG
                // `-query refund` opens the page already searching; `-meetingTab summary`
                // or `transcript` picks the side.
                query = UserDefaults.standard.string(forKey: "query") ?? ""
                if !query.isEmpty { showsSummary = false }
                if let tab = UserDefaults.standard.string(forKey: "meetingTab") {
                    showsSummary = tab == "summary"
                }
            #endif
        }
        .onChange(of: isWriting) { _, writing in
            if writing { showsSummary = true }
        }
        .onChange(of: showsSummary) { _, summary in
            // Leaving the transcript ends the search, so it is not waiting open on return.
            if summary {
                query = ""
                isSearching = false
            }
        }
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField("Meeting name", text: $title)
                .textFieldStyle(.plain)
                .font(.system(size: 22, weight: .semibold))
                .tracking(-0.2)
                .foregroundStyle(Tokens.ink)
                .focused($isNaming)
                .onSubmit {
                    library.rename(saved, to: title, carrying: carries)
                    isNaming = false
                }
                .onExitCommand {
                    title = meeting.listedTitle
                    isNaming = false
                }
                .onChange(of: isNaming) { _, naming in
                    if naming {
                        carries = meeting.isUntitled || meeting.carries
                    } else {
                        title = meeting.listedTitle
                    }
                }
                .onChange(of: meeting.listedTitle) { _, listed in
                    if !isNaming { title = listed }
                }
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Tokens.ink).frame(height: 1.5).offset(y: 3)
                        .opacity(isNaming ? 1 : 0)
                }
                .accessibilityLabel("Meeting name")
                .help("Click to rename")
                // Opening a meeting should not put the caret in its name.
                .onAppear { Task { isNaming = false } }

            if isNaming, meeting.canCarry {
                let others = library.callsLike(saved)
                VStack(alignment: .leading, spacing: 3) {
                    Toggle("Use this name for other calls with these people", isOn: $carries)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Tokens.ink)
                        .focusable(false)
                    Text(
                        (others == 0
                            ? ""
                            : others == 1 ? "1 saved call gets it now. " : "\(others) saved calls get it now. ")
                            + "Later calls get it when they are saved. Each keeps its own topic under the name."
                    )
                    .font(.system(size: 12.5))
                    .foregroundStyle(Tokens.ink2)
                    .padding(.leading, 20)
                }
                .padding(.top, 12)
                .padding(.bottom, 4)
            }

            HStack(spacing: 14) {
                Text(meeting.dated).monospacedDigit()
                Text(meeting.length).monospacedDigit()
                if let source = meeting.source { Text("From \(source)") }
                Text(saved.url.shortPath).truncationMode(.middle)
            }
            .font(Tokens.small)
            .foregroundStyle(Tokens.ink2)
            .lineLimit(1)
            .padding(.top, 6)

            GuestLine(names: meeting.attendees).padding(.top, 4)

            HStack(spacing: 8) {
                SideSwitch(showsSummary: $showsSummary)
                if !showsSummary {
                    MeetingSearch(
                        text: $query, isOpen: $isSearching,
                        count: query.trimmingCharacters(in: .whitespaces).isEmpty
                            ? nil : "\(meeting.lines(matching: query).count) found"
                    ) { nextMatch += 1 }
                }
                Spacer(minLength: 0)
                Button {
                    ask.scope = saved.url
                    ask.isShown = true
                    library.isReading = false
                } label: {
                    if searchIsOpen {
                        Image(systemName: "bubble.left")
                    } else {
                        Labeled("Ask about this meeting", icon: "bubble.left")
                    }
                }
                .buttonStyle(LineButtonStyle())
                .help("Ask about this meeting")
                .accessibilityLabel("Ask about this meeting")
                if showsSummary, let summary = meeting.summary {
                    CopyButton(words: "Copy summary") { summary.plainText }
                } else if !showsSummary {
                    CopyButton(words: "Copy transcript") { Meeting.plainText(meeting.lines) }
                }
                // While the search is open, or the window is narrow, these two keep their
                // place and give up their words, so the row never has to truncate anything.
                Button(action: export) {
                    if isTight {
                        Image(systemName: "square.and.arrow.up")
                    } else {
                        Labeled("Export…", icon: "square.and.arrow.up")
                    }
                }
                .buttonStyle(LineButtonStyle())
                .help("Export this meeting")
                .accessibilityLabel("Export")
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([saved.url])
                } label: {
                    if isTight {
                        Image(systemName: "folder")
                    } else {
                        Labeled("Show in Finder", icon: "folder")
                    }
                }
                .buttonStyle(LineButtonStyle())
                .help("Show the meeting file in Finder")
                .accessibilityLabel("Show in Finder")
            }
            .padding(.top, 14)
        }
        .padding(EdgeInsets(top: 6, leading: Tokens.pageSide, bottom: 16, trailing: Tokens.pageSide))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { headWidth = $0 }
    }

    private var searchIsOpen: Bool { !showsSummary && (isSearching || !query.isEmpty) }
    private var isTight: Bool { searchIsOpen || headWidth < 880 }

    // MARK: Summary

    private var isWriting: Bool { library.beingSummarized.contains(saved.url) }

    private var template: SummaryTemplate {
        let templates = skills.templates
        if let pickedTemplate { return templates.template(pickedTemplate) }
        return templates.template(named: meeting.summary?.template) ?? templates.every
    }

    private var templatePicker: some View {
        TemplatePicker(
            id: Binding(get: { template.id }, set: { pickedTemplate = $0 }),
            templates: skills.templates)
    }

    @ViewBuilder private var summary: some View {
        if isWriting {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Writing the summary").font(Tokens.body).foregroundStyle(Tokens.ink)
                    Text(
                        skills.rewriter?.sendsTo.map {
                            "The transcript was sent to \($0). This can take a minute."
                        } ?? "The local model is reading the transcript on this Mac."
                    )
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink2)
                }
            }
            .padding(.vertical, 6)
            .accessibilityElement(children: .combine)
        } else if let written = meeting.summary {
            self.written(written)
        } else if let trouble = library.summaryTrouble[saved.url] {
            AlertBlock(
                icon: "text.alignleft", title: trouble.title, text: trouble.text, roomy: true
            ) {
                if let writer = skills.rewriter {
                    Button("Try again") { library.summarize(saved.url, with: writer, template: template) }
                        .buttonStyle(InkButtonStyle(big: false))
                }
                if trouble.byAgent, skills.localModel == .ready {
                    Button("Write it with the local model") {
                        library.summarize(saved.url, with: LocalWriter(), template: template)
                    }
                    .buttonStyle(LineButtonStyle())
                }
            }
            .frame(maxWidth: 740)
        } else {
            unwritten
        }
    }

    private func written(_ summary: MeetingSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heading("Summary").padding(.bottom, 8)
            SummaryBlocks(blocks: summary.blocks)
                .frame(maxWidth: 680, alignment: .leading)

            if !summary.actions.isEmpty {
                heading("Action items").padding(.top, 24).padding(.bottom, 6)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(summary.actions.enumerated()), id: \.offset) { index, item in
                        ActionRow(item: item) {
                            library.setDone(!item.isDone, action: index, in: saved)
                        }
                    }
                }
                .frame(maxWidth: 680, alignment: .leading)
            }

            // The note keeps its own row when the picker would squeeze it.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    madeBy(summary).fixedSize()
                    Spacer(minLength: 0)
                    writeAgain
                }
                VStack(alignment: .leading, spacing: 10) {
                    madeBy(summary)
                    HStack(spacing: 10) { writeAgain }
                }
            }
            .frame(maxWidth: 680, alignment: .leading)
            .padding(.top, 22)
        }
    }

    @ViewBuilder private func madeBy(_ summary: MeetingSummary) -> some View {
        let with = summary.template.map { ", with the \($0) template" } ?? ""
        if let company = summary.sentTo {
            Text("Written by \(summary.writer)\(with). The transcript was sent to \(company).")
                .font(Tokens.small)
                .foregroundStyle(Tokens.ink2)
        } else {
            Stay(more: "Written by \(summary.writer.lowercasedFirst)\(with).")
        }
    }

    @ViewBuilder private var writeAgain: some View {
        if let writer = skills.rewriter {
            templatePicker
            Button("Write again") {
                library.summarize(saved.url, with: writer, template: template)
            }
            .buttonStyle(LineButtonStyle())
            .help(writer.sendsTo.map { "Sends this transcript to \($0)" } ?? "Written on this Mac")
        }
    }

    /// No summary yet: say who would write it and where the transcript would go, then
    /// offer the one button.
    @ViewBuilder private var unwritten: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading("No summary yet").padding(.bottom, 6)
            if meeting.lines.isEmpty {
                unwrittenNote("Nothing was said in this meeting, so there is nothing to summarize.")
            } else if let writer = skills.rewriter {
                unwrittenNote(
                    writer.sendsTo.map {
                        "\(writer.name) can write a summary and the action items. That sends this transcript to \($0)."
                    }
                        ?? "The local model can write a summary and the action items on this Mac. Nothing is sent anywhere."
                )
                HStack(spacing: 14) {
                    Button("Write summary") {
                        library.summarize(saved.url, with: writer, template: template)
                    }
                    .buttonStyle(InkButtonStyle(big: false))
                    templatePicker
                }
                .padding(.top, 12)
            } else {
                unwrittenNote(
                    skills.writerTrouble.map { "\($0)." }
                        ?? "No one writes summaries yet. Choose the local model, which stays on this Mac, or your own agent."
                )
                Button(skills.writer == .none ? "Choose in Settings" : "Open Settings") {
                    settingsPane = SettingsPane.summaries.rawValue
                    openWindow(id: SettingsPane.window)
                }
                .buttonStyle(LineButtonStyle())
                .padding(.top, 12)
            }
        }
    }

    private func unwrittenNote(_ words: String) -> some View {
        Text(words)
            .font(.system(size: 13))
            .lineSpacing(3)
            .foregroundStyle(Tokens.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 560, alignment: .leading)
    }

    @ViewBuilder private var moments: some View {
        let marked = meeting.markedLines
        if !marked.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                heading("Marked moments").padding(.bottom, 2).padding(.top, showsSummary ? 14 : 0)
                ForEach(marked) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(line.timestamp)
                            .font(Tokens.label)
                            .monospacedDigit()
                            .foregroundStyle(Tokens.ink)
                            .frame(width: 52, alignment: .leading)
                        Text(line.text)
                            .font(.system(size: 14))
                            .lineSpacing(3)
                            .foregroundStyle(Tokens.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: 740, alignment: .leading)
                    .background(Tokens.markBackground, in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, Tokens.pageSide)
            .padding(.top, 12)
        }
    }

    private func heading(_ words: String) -> some View {
        Text(words)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Tokens.ink)
            .padding(.horizontal, words == "Transcript" ? Tokens.pageSide : 0)
            .accessibilityAddTraits(.isHeader)
    }

    private func export() {
        let panel = NSSavePanel()
        let markdown = UTType(filenameExtension: "md") ?? .plainText
        panel.allowedContentTypes = [markdown, .plainText]
        panel.nameFieldStringValue = saved.url.lastPathComponent
        panel.message = "Markdown keeps the marked moments. Plain text is the transcript only."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let text =
            url.pathExtension.lowercased() == "txt"
            ? Meeting.plainText(meeting.lines) + "\n" : MeetingFile.markdown(for: meeting)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            library.trouble = "The meeting could not be exported."
        }
    }
}

/// Summary or transcript: the two sides of a meeting's page.
/// The search starts as one small button and opens into a field when asked for, so it
/// takes room in the row only while someone is searching.
private struct MeetingSearch: View {
    @Binding var text: String
    @Binding var isOpen: Bool
    var count: String?
    var submit: () -> Void
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shown: Bool { isOpen || !text.isEmpty }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.controlRadius)
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(shown ? Tokens.ink3 : Tokens.ink)
                .frame(width: 16)
                .accessibilityHidden(true)
            if shown {
                TextField("Search this meeting", text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(Tokens.ink)
                    .focused($isFocused)
                    .onSubmit(submit)
                    .onExitCommand {
                        // Esc clears what was typed first, then closes the field.
                        if text.isEmpty {
                            isFocused = false
                            set(false)
                        } else {
                            text = ""
                        }
                    }
                    .accessibilityLabel("Search this meeting")
                    .transition(.identity)
                if let count {
                    Text(count)
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(Tokens.ink2)
                        .fixedSize()
                        .transition(.identity)
                }
                Button {
                    text = ""
                    isFocused = false
                    set(false)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Tokens.ink2)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .modifier(KeyboardRing(radius: 5))
                .help("Close search")
                .accessibilityLabel("Close search")
                .transition(.identity)
            }
        }
        .padding(.leading, 9)
        .padding(.trailing, shown ? 5 : 9)
        // Open, it takes what the row can spare and no more, so nothing is pushed out.
        .frame(
            minWidth: shown ? 150 : 34, maxWidth: shown ? 250 : 34,
            minHeight: Tokens.controlHeight, maxHeight: Tokens.controlHeight, alignment: .leading
        )
        .background(Tokens.raised, in: shape)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(isFocused ? Tokens.ink : Tokens.line, lineWidth: isFocused ? 1.5 : 1)
        )
        .overlay {
            if !shown {
                Button {
                    set(true)
                    Task { isFocused = true }
                } label: {
                    Color.clear.contentShape(shape)
                }
                .buttonStyle(.plain)
                .modifier(KeyboardRing(radius: Tokens.controlRadius))
                .help("Search this meeting")
                .accessibilityLabel("Search this meeting")
            }
        }
        .onChange(of: isFocused) { _, focused in
            if !focused, text.isEmpty { set(false) }
        }
    }

    private func set(_ open: Bool) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { isOpen = open }
    }
}

private struct SideSwitch: View {
    @Binding var showsSummary: Bool

    var body: some View {
        HStack(spacing: 2) {
            side("Summary", isOn: showsSummary) { showsSummary = true }
            side("Transcript", isOn: !showsSummary) { showsSummary = false }
        }
        .padding(2)
        .background(Tokens.shell, in: RoundedRectangle(cornerRadius: Tokens.controlRadius + 2))
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.controlRadius + 2)
                .strokeBorder(Tokens.line, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Show")
    }

    private func side(_ words: String, isOn: Bool, pick: @escaping () -> Void) -> some View {
        Button(action: pick) {
            Text(words)
                .font(Tokens.body)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isOn ? Tokens.accentInk : Tokens.ink)
                .padding(.horizontal, 11)
                .frame(height: Tokens.controlHeight - 4)
                .background(
                    isOn ? Tokens.accent : .clear,
                    in: RoundedRectangle(cornerRadius: Tokens.controlRadius)
                )
                .contentShape(RoundedRectangle(cornerRadius: Tokens.controlRadius))
        }
        .buttonStyle(.plain)
        .modifier(KeyboardRing(radius: Tokens.controlRadius))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A summary's parts as they are read: small headings, paragraphs and lists. A summary
/// that is one paragraph looks as it always did.
private struct SummaryBlocks: View {
    let blocks: [SummaryText.Block]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                view(block).padding(.top, gap(above: index))
            }
        }
        .textSelection(.enabled)
    }

    /// A heading stays close to what it names and away from the part before it.
    private func gap(above index: Int) -> CGFloat {
        guard index > 0 else { return 0 }
        if case .heading = blocks[index] { return 18 }
        if case .heading = blocks[index - 1] { return 5 }
        return 10
    }

    @ViewBuilder private func view(_ block: SummaryText.Block) -> some View {
        switch block {
        case .heading(let title):
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Tokens.ink)
                .accessibilityAddTraits(.isHeader)
        case .paragraph(let words):
            prose(words)
        case .list(let items):
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").font(.system(size: 14)).foregroundStyle(Tokens.ink3)
                            .accessibilityHidden(true)
                        prose(item)
                    }
                }
            }
        }
    }

    private func prose(_ words: String) -> some View {
        Text(words)
            .font(.system(size: 14))
            .lineSpacing(4)
            .foregroundStyle(Tokens.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// One thing to do, with who does it. A click ticks it off, and the tick is saved in the file.
struct ActionRow: View {
    let item: ActionItem
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Image(systemName: item.isDone ? "checkmark.square.fill" : "square")
                    .font(.system(size: 14))
                    .foregroundStyle(item.isDone ? Tokens.ink3 : Tokens.ink)
                    .accessibilityHidden(true)
                if let owner = item.owner {
                    if let name = item.name {
                        Who(speaker: owner, name: name)
                    } else {
                        Who(speaker: owner).frame(width: 38, alignment: .leading)
                    }
                }
                Text(item.text)
                    .font(.system(size: 14))
                    .lineSpacing(3)
                    .strikethrough(item.isDone)
                    .foregroundStyle(item.isDone ? Tokens.ink3 : Tokens.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(KeyboardRing(radius: 5))
        .accessibilityLabel(
            "\(item.who.map { "\($0): " } ?? "")\(item.text)")
        .accessibilityValue(item.isDone ? "Done" : "Not done")
    }
}

extension String {
    /// "The local model" inside a sentence.
    fileprivate var lowercasedFirst: String {
        prefix(1).lowercased() + dropFirst()
    }
}
