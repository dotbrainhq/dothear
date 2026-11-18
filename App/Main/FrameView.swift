import DotHearCore
import SwiftUI

/// The main window once dotHear is set up: the sidebar, which never changes, and one
/// page beside it. From `mockups/frame.html`.
struct FrameView: View {
    @Environment(MeetingSession.self) private var session
    @Environment(Library.self) private var library
    @Environment(DictationSession.self) private var dictation
    @Environment(Skills.self) private var skills
    @Environment(Ask.self) private var ask

    var body: some View {
        HStack(spacing: 0) {
            Sidebar()
            Rectangle().fill(Tokens.line).frame(width: 1)
            VStack(spacing: 0) {
                problems
                page
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Tokens.ground)
        }
        .ignoresSafeArea()
        .frame(minWidth: 960, idealWidth: 1120, minHeight: 580, idealHeight: 700)
    }

    @ViewBuilder private var page: some View {
        switch Navigator(library: library, skills: skills, session: session, ask: ask).page {
        case .live: LiveView()
        case .meeting(let saved): MeetingPage(saved: saved).id(saved.url)
        case .ask: AskView()
        case .skills, .skill: SkillsView()
        case .templates, .template: TemplatesView()
        case .meetings: MeetingsView()
        case .home: HomeView()
        }
    }

    // MARK: When something is wrong

    @ViewBuilder private var problems: some View {
        if session.showsProblem || library.trouble != nil || library.wordModel != .ready
            || dictation.needsPasteAccess || skills.trouble != nil || skills.templates.trouble != nil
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
                if let trouble = skills.trouble {
                    AlertBlock(
                        icon: "folder", title: trouble,
                        text: "Check that \(skills.store.folder.shortPath) is there and can be written to.",
                        roomy: true
                    ) {
                        Button("OK") { skills.trouble = nil }.buttonStyle(LineButtonStyle())
                    }
                }
                if let trouble = skills.templates.trouble {
                    AlertBlock(
                        icon: "folder", title: trouble,
                        text:
                            "Check that \(skills.templates.store.folder.shortPath) is there and can be written to.",
                        roomy: true
                    ) {
                        Button("OK") { skills.templates.trouble = nil }.buttonStyle(LineButtonStyle())
                    }
                }
            }
            .padding(EdgeInsets(top: 16, leading: 16, bottom: 0, trailing: 16))
        }
    }
}

/// Which page the main window shows, and the moves between pages. The state itself
/// stays where it always was: with the meetings, the skills and the meeting being heard.
struct Navigator {
    let library: Library
    let skills: Skills
    let session: MeetingSession
    let ask: Ask

    enum Page {
        case live
        case meeting(MeetingStore.Saved)
        case ask
        case skills
        case skill
        case templates
        case template
        case meetings
        case home
    }

    /// The meeting being heard comes first, then the saved one being read, then a list.
    var page: Page {
        if library.showsLive, session.phase != .idle || session.outcome == .nothingHeard {
            return .live
        }
        if let saved = library.reading { return .meeting(saved) }
        if ask.isShown { return .ask }
        if skills.isShown { return skills.isEditing ? .skill : .skills }
        if skills.templates.isShown { return skills.templates.isEditing ? .template : .templates }
        let isSearching = !library.query.trimmingCharacters(in: .whitespaces).isEmpty
        return library.showsAll || isSearching ? .meetings : .home
    }

    func showHome() {
        leave()
        library.showsAll = false
        library.query = ""
    }

    func showMeetings() {
        leave()
        library.showsAll = true
    }

    func showAsk() {
        leave()
        ask.isShown = true
    }

    func showSkills() {
        leave()
        skills.reload()
        skills.isEditing = false
        skills.isShown = true
    }

    func showTemplates() {
        leave()
        skills.templates.reload()
        skills.templates.isEditing = false
        skills.templates.isShown = true
    }

    func open(_ url: URL) {
        ask.isShown = false
        skills.isShown = false
        skills.templates.isShown = false
        library.open(url)
    }

    private func leave() {
        library.showsLive = false
        library.isReading = false
        ask.isShown = false
        skills.isShown = false
        skills.templates.isShown = false
    }
}
