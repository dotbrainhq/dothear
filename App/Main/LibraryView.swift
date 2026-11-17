import DotHearCore
import SwiftUI

/// The main window: every meeting on the left, and on the right the one being read, or
/// the one being heard while a meeting runs.
struct LibraryView: View {
    @Environment(MeetingSession.self) private var session
    @Environment(Library.self) private var library
    @Environment(DictationSession.self) private var dictation

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 236)
                .frame(maxHeight: .infinity)
                .background(Tokens.shell)
            Divider().overlay(Tokens.line)
            VStack(spacing: 0) {
                if session.showsProblem || library.trouble != nil || library.wordModel != .ready
                    || dictation.needsPasteAccess
                {
                    VStack(spacing: 8) {
                        ProblemBlocks(roomy: true)
                        if dictation.needsPasteAccess { PasteAccessBlock(roomy: true) }
                        if library.wordModel == .downloading {
                            AlertBlock(
                                icon: "arrow.down.to.line", title: "Downloading the word model",
                                text: "Your word list counts from the first meeting after it finishes.",
                                roomy: true
                            ) {}
                        } else if library.wordModel == .failed {
                            AlertBlock(
                                icon: "arrow.down.to.line",
                                title: "The word model could not be downloaded",
                                text: "Check the internet connection. Meetings still work, without your word list.",
                                roomy: true
                            ) {
                                Button("Try again") { library.downloadWordModel() }
                                    .buttonStyle(LineButtonStyle())
                            }
                        }
                        if let trouble = library.trouble {
                            AlertBlock(
                                icon: "folder", title: trouble,
                                text: "Check that \(library.store.folder.shortPath) is there and can be written to.",
                                roomy: true
                            ) {
                                Button("OK") { library.trouble = nil }
                                    .buttonStyle(LineButtonStyle())
                            }
                        }
                    }
                    .padding(EdgeInsets(top: 16, leading: 16, bottom: 0, trailing: 16))
                }
                page
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Tokens.ground)
        }
        .ignoresSafeArea()
        .frame(minWidth: 900, idealWidth: 1040, minHeight: 528, idealHeight: 648)
    }

    // MARK: The list

    private var sidebar: some View {
        @Bindable var library = library
        return VStack(alignment: .leading, spacing: 12) {
            SectionSwitch()
            SearchField(prompt: "Search all meetings", text: $library.query)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let meeting = session.meeting { now(meeting) }
                    let today = library.shown.filter(\.meeting.isToday)
                    let earlier = library.shown.filter { !$0.meeting.isToday }
                    if library.meetings.isEmpty {
                        if session.meeting == nil { note("None yet") }
                    } else if library.shown.isEmpty {
                        note("No meeting has those words")
                    }
                    group("Today", today)
                    group("Earlier", earlier)
                }
            }
            .scrollIndicators(.never)

            if session.meeting == nil {
                Button {
                    session.start()
                } label: {
                    Labeled("Start meeting", icon: "mic.fill")
                }
                .buttonStyle(LineButtonStyle(wide: true))
                .disabled(!session.canStart)
            }
            WhereWordsGo().padding(.horizontal, 8).padding(.bottom, 2)
        }
        // The top clears the window's three buttons.
        .padding(EdgeInsets(top: 46, leading: 10, bottom: 12, trailing: 10))
    }

    private func note(_ words: String) -> some View {
        Text(words).font(Tokens.body).foregroundStyle(Tokens.ink2).padding(.horizontal, 8)
    }

    /// The meeting being heard, kept at the top of the list until it is saved.
    private func now(_ meeting: Meeting) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Now")
                .font(Tokens.sectionTitle)
                .foregroundStyle(Tokens.ink2)
                .padding(.horizontal, 8)
                .accessibilityAddTraits(.isHeader)
            Button {
                library.showsLive = true
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(meeting.title)
                        .foregroundStyle(showsLive ? Tokens.accentInk : Tokens.ink)
                    HStack(spacing: 5) {
                        Circle().fill(Tokens.lamp).frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text("Listening, \(session.clock)")
                            .font(.system(size: 11.5))
                            .monospacedDigit()
                            .foregroundStyle(showsLive ? Tokens.accentInk.opacity(0.85) : Tokens.ink2)
                    }
                }
            }
            .buttonStyle(RowButtonStyle(selected: showsLive, roomy: true))
            .accessibilityAddTraits(showsLive ? .isSelected : [])
        }
    }

    /// The right side shows the meeting being heard, or what became of it when nothing
    /// was said. A saved meeting takes the page back by being picked.
    private var showsLive: Bool {
        library.showsLive && (session.phase != .idle || session.outcome == .nothingHeard)
    }

    @ViewBuilder private func group(_ title: String, _ meetings: [MeetingStore.Saved]) -> some View {
        if !meetings.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Tokens.sectionTitle)
                    .foregroundStyle(Tokens.ink2)
                    .padding(.horizontal, 8)
                    .accessibilityAddTraits(.isHeader)
                ForEach(meetings) { saved in
                    let isSelected = !showsLive && saved.url == library.selection
                    Button {
                        library.selection = saved.url
                        library.showsLive = false
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(saved.meeting.title)
                                .foregroundStyle(isSelected ? Tokens.accentInk : Tokens.ink)
                            Text(saved.meeting.listed)
                                .font(.system(size: 11.5))
                                .monospacedDigit()
                                .foregroundStyle(isSelected ? Tokens.accentInk.opacity(0.85) : Tokens.ink2)
                        }
                    }
                    .buttonStyle(RowButtonStyle(selected: isSelected, roomy: true))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    // MARK: The page

    @ViewBuilder private var page: some View {
        if showsLive {
            LiveView()
        } else if let saved = library.selected {
            MeetingPage(saved: saved).id(saved.url)
        } else if library.meetings.isEmpty {
            resting(
                "No meetings yet",
                "Each meeting dotHear writes down is listed here, and saved as a plain file in \(library.store.folder.shortPath)."
            )
        } else {
            resting("Nothing found", "No meeting has those words in its title or in what was said.")
        }
    }

    private func resting(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Sign(state: session.sign)
            Text(title)
                .font(.system(size: 24, weight: .bold))
                .tracking(-0.4)
                .foregroundStyle(Tokens.ink)
                .padding(.top, 10)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(.system(size: 15))
                .lineSpacing(3)
                .foregroundStyle(Tokens.ink2)
                .frame(maxWidth: 420, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(36)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
