import DotHearCore
import SwiftUI
import UniformTypeIdentifiers

/// One saved meeting: a nicer way to read the Markdown file on disk.
struct MeetingPage: View {
    let saved: MeetingStore.Saved
    @Environment(Library.self) private var library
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
            TranscriptScroll(
                lines: meeting.lines, marked: meeting.marked, query: query, nextMatch: nextMatch,
                setMarked: { library.setMarked($0, line: $1, in: saved) }
            ) {
                moments
                heading("Transcript").padding(.top, 22).padding(.bottom, 4)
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
            #if DEBUG
                // `-query refund` opens the page already searching.
                query = UserDefaults.standard.string(forKey: "query") ?? ""
            #endif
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
                SearchField(
                    prompt: "Search this meeting", text: $query,
                    count: query.trimmingCharacters(in: .whitespaces).isEmpty
                        ? nil : "\(meeting.lines(matching: query).count) found"
                ) { nextMatch += 1 }
                // Gives way first, so the three buttons never push the page wider than the window.
                .frame(minWidth: 150, maxWidth: 240)
                Spacer(minLength: 0)
                CopyButton(words: "Copy transcript") { Meeting.plainText(meeting.lines) }
                Button(action: export) { Labeled("Export", icon: "arrow.down.to.line") }
                    .buttonStyle(LineButtonStyle())
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([saved.url])
                } label: {
                    Labeled("Show in Finder", icon: "folder")
                }
                .buttonStyle(LineButtonStyle())
            }
            .padding(.top, 14)
        }
        .padding(EdgeInsets(top: 22, leading: 20, bottom: 16, trailing: 20))
    }

    @ViewBuilder private var moments: some View {
        let marked = meeting.markedLines
        if !marked.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                heading("Marked moments").padding(.bottom, 2)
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
