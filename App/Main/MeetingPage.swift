import DotHearCore
import SwiftUI
import UniformTypeIdentifiers

/// One saved meeting: a nicer way to read the Markdown file on disk.
struct MeetingPage: View {
    let saved: MeetingStore.Saved
    @Environment(Library.self) private var library
    @Environment(Skills.self) private var skills
    @Environment(\.openSettings) private var openSettings
    @AppStorage(SettingsPane.key) private var settingsPane = SettingsPane.general.rawValue
    @State private var showsSummary = false
    @State private var title = ""
    @State private var query = ""
    @State private var nextMatch = 0
    @State private var isAskingToDelete = false
    @FocusState private var isNaming: Bool

    private var meeting: Meeting { saved.meeting }

    var body: some View {
        VStack(spacing: 0) {
            head
            Divider().overlay(Tokens.line)
            if showsSummary {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        summary
                        moments.padding(.horizontal, -20)
                    }
                    .padding(EdgeInsets(top: 18, leading: 20, bottom: 22, trailing: 20))
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(Tokens.ground)
            } else {
                TranscriptScroll(
                    lines: meeting.lines, marked: meeting.marked, query: query,
                    nextMatch: nextMatch,
                    setMarked: { library.setMarked($0, line: $1, in: saved) }
                ) {
                    moments
                    heading("Transcript").padding(.top, 22).padding(.bottom, 4)
                }
            }
            Divider().overlay(Tokens.line)
            HStack {
                Spacer()
                Button("Delete meeting") { isAskingToDelete = true }
                    .buttonStyle(LineButtonStyle())
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .onAppear {
            title = meeting.title
            // A meeting with a summary opens on it; the transcript is one click away.
            showsSummary = meeting.summary != nil || isWriting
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
        .confirmationDialog(
            "Move “\(meeting.title)” to the Trash?", isPresented: $isAskingToDelete
        ) {
            Button("Move to Trash") { library.moveToTrash(saved) }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("The file \(saved.url.lastPathComponent) goes to the Trash. You can put it back from there.")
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
                    library.rename(saved, to: title)
                    isNaming = false
                }
                .onExitCommand {
                    title = meeting.title
                    isNaming = false
                }
                .onChange(of: isNaming) { _, naming in
                    if !naming { title = meeting.title }
                }
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Tokens.ink).frame(height: 1.5).offset(y: 3)
                        .opacity(isNaming ? 1 : 0)
                }
                .accessibilityLabel("Meeting name")
                .help("Click to rename")
                // Opening a meeting should not put the caret in its name.
                .onAppear { Task { isNaming = false } }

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

            HStack(spacing: 8) {
                SideSwitch(showsSummary: $showsSummary)
                if !showsSummary {
                    SearchField(
                        prompt: "Search this meeting", text: $query,
                        count: query.trimmingCharacters(in: .whitespaces).isEmpty
                            ? nil : "\(meeting.lines(matching: query).count) found"
                    ) { nextMatch += 1 }
                    // The one part that gives way when the window is narrow.
                    .frame(minWidth: 170, maxWidth: 300)
                }
                Spacer(minLength: 0)
                if showsSummary, let summary = meeting.summary {
                    CopyButton(words: "Copy summary") { summary.plainText }
                } else if !showsSummary {
                    CopyButton(words: "Copy transcript") { Meeting.plainText(meeting.lines) }
                }
                // The two things done once in a while share one button, so the switch
                // and the search are never squeezed.
                Menu {
                    Button("Export…", action: export)
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([saved.url])
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Tokens.ink)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 34, height: Tokens.controlHeight)
                .background(Tokens.raised, in: RoundedRectangle(cornerRadius: Tokens.controlRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: Tokens.controlRadius)
                        .strokeBorder(Tokens.line, lineWidth: 1)
                )
                .fixedSize()
                .help("Export or show in Finder")
                .accessibilityLabel("More")
            }
            .padding(.top, 14)
        }
        .padding(EdgeInsets(top: 22, leading: 20, bottom: 16, trailing: 20))
    }

    // MARK: Summary

    private var isWriting: Bool { library.beingSummarized.contains(saved.url) }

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
                icon: "text.alignleft", title: "The summary was not written", text: trouble,
                roomy: true
            ) {
                if let writer = skills.rewriter {
                    Button("Try again") { library.summarize(saved.url, with: writer) }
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
            Text(summary.text)
                .font(.system(size: 14))
                .lineSpacing(4)
                .foregroundStyle(Tokens.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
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

            HStack(spacing: 10) {
                if let company = summary.sentTo {
                    Text("Written by \(summary.writer). The transcript was sent to \(company).")
                        .font(Tokens.small)
                        .foregroundStyle(Tokens.ink2)
                } else {
                    Stay(more: "Written by \(summary.writer.lowercasedFirst).")
                }
                Spacer(minLength: 0)
                if let writer = skills.rewriter {
                    Button("Write again") { library.summarize(saved.url, with: writer) }
                        .buttonStyle(LineButtonStyle())
                        .help(
                            writer.sendsTo.map { "Sends this transcript to \($0)" }
                                ?? "Written on this Mac")
                }
            }
            .frame(maxWidth: 680)
            .padding(.top, 22)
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
                Button("Write summary") { library.summarize(saved.url, with: writer) }
                    .buttonStyle(InkButtonStyle(big: false))
                    .padding(.top, 12)
            } else {
                unwrittenNote(
                    skills.writerTrouble.map { "\($0)." }
                        ?? "No one writes summaries yet. Choose the local model, which stays on this Mac, or your own agent."
                )
                Button(skills.writer == .none ? "Choose in Settings" : "Open Settings") {
                    settingsPane = SettingsPane.summaries.rawValue
                    openSettings()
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
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
    }

    private func heading(_ words: String) -> some View {
        Text(words)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Tokens.ink)
            .padding(.horizontal, words == "Transcript" ? 20 : 0)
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

/// One thing to do, with who does it. A click ticks it off, and the tick is saved in the file.
private struct ActionRow: View {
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
                    Who(speaker: owner).frame(width: 38, alignment: .leading)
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
            "\(item.owner.map { "\($0.rawValue): " } ?? "")\(item.text)")
        .accessibilityValue(item.isDone ? "Done" : "Not done")
    }
}

extension String {
    /// "The local model" inside a sentence.
    fileprivate var lowercasedFirst: String {
        prefix(1).lowercased() + dropFirst()
    }
}
