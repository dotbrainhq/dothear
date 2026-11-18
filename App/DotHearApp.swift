import SwiftUI

@main
struct DotHearApp: App {
    @State private var library: Library
    @State private var session: MeetingSession
    @State private var dictation: DictationSession
    @State private var skills: Skills
    @State private var agenda: Agenda
    @State private var notes: EventNotes
    @State private var updates: Updates
    /// The chat on the Ask page. It is kept as long as dotHear runs, and no longer.
    @State private var ask = Ask()
    /// One per window that asks: a question is drawn in the window it belongs to.
    @State private var questions = Questions()
    @State private var settingsQuestions = Questions()

    init() {
        let library = Library()
        let session = MeetingSession(library: library)
        _library = State(initialValue: library)
        _session = State(initialValue: session)
        let skills = Skills()
        _skills = State(initialValue: skills)
        let agenda = Agenda()
        _agenda = State(initialValue: agenda)
        _updates = State(
            initialValue: Updates(skills: skills, meetingIsRunning: { session.meeting != nil }))
        session.event = { agenda.current(at: .now)?.core }
        _notes = State(initialValue: EventNotes(session: session, agenda: agenda))
        _dictation = State(
            initialValue: DictationSession(meetings: session, library: library, skills: skills))
        // The local model writes a summary as soon as a meeting ends. An agent never does
        // unasked: a transcript goes out only when the person says so, on the meeting's page.
        session.onSaved = { url in
            guard skills.writer == .local, let writer = skills.rewriter else { return }
            library.summarize(url, with: writer, template: skills.templates.every)
        }
    }

    var body: some Scene {
        Window("dotHear", id: "main") {
            MainView().modifier(AsksQuestions(questions: questions)).modifier(Shared(library: library, session: session, dictation: dictation, skills: skills, agenda: agenda, notes: notes, updates: updates, ask: ask))
                #if DEBUG
                    .modifier(
                        DebugOpening(
                            session: session, dictation: dictation, library: library, skills: skills,
                            ask: ask, notes: notes))
                #endif
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .appInfo) { AboutCommand() }
            CommandGroup(replacing: .appSettings) { SettingsCommand() }
            CommandGroup(replacing: .newItem) {
                MeetingCommands(library: library, session: session, questions: questions)
            }
            #if DEBUG
                CommandMenu("Debug") { ListeningCheckCommand() }
            #endif
        }

        MenuBarExtra {
            PanelView().modifier(Shared(library: library, session: session, dictation: dictation, skills: skills, agenda: agenda, notes: notes, updates: updates, ask: ask))
        } label: {
            // The lit sign and the running time, so listening shows from any app.
            if session.meeting != nil {
                Image("MenuBarListening\(session.levelFrame)")
                Text(session.clock).monospacedDigit()
            } else {
                Image("MenuBarIdle").accessibilityLabel("dotHear")
            }
        }
        .menuBarExtraStyle(.window)

        Window("About dotHear", id: "about") {
            AboutView().environment(updates)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)

        // A window of its own, not a Settings scene: that scene puts its title strip back
        // whenever the pane changes, and takes no window style.
        Window("Settings", id: SettingsPane.window) {
            SettingsView()
                .modifier(AsksQuestions(questions: settingsQuestions))
                .modifier(Shared(library: library, session: session, dictation: dictation, skills: skills, agenda: agenda, notes: notes, updates: updates, ask: ask))
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)

        #if DEBUG
            Window("Listening check", id: "listening-check") {
                ListeningCheckView()
                    .background(NotReopened())
            }
            // The panel in a window, so it can be looked at without the menu bar.
            Window("Panel check", id: "panel-check") {
                PanelView()
                    .background(NotReopened())
                    .modifier(Shared(library: library, session: session, dictation: dictation, skills: skills, agenda: agenda, notes: notes, updates: updates, ask: ask))
            }
            .windowResizability(.contentSize)
        #endif
    }
}

/// What every window needs: the one library, the one meeting session, and a second look
/// at the permissions whenever the person comes back from System Settings.
private struct Shared: ViewModifier {
    let library: Library
    let session: MeetingSession
    let dictation: DictationSession
    let skills: Skills
    let agenda: Agenda
    let notes: EventNotes
    let updates: Updates
    let ask: Ask

    func body(content: Content) -> some View {
        content
            .environment(ask)
            .environment(agenda)
            .environment(notes)
            .environment(updates)
            .environment(library)
            .environment(session)
            .environment(dictation)
            .environment(skills)
            .onReceive(
                NotificationCenter.default.publisher(
                    for: NSApplication.didBecomeActiveNotification)
            ) { _ in
                session.lookAgain()
                dictation.lookAgain()
                skills.reload()
                agenda.lookAgain()
                notes.look()
            }
    }
}

private struct MeetingCommands: View {
    let library: Library
    let session: MeetingSession
    let questions: Questions
    @Environment(\.openWindow) private var openWindow
    @AppStorage(FirstRunModel.doneKey) private var isSetUp = false

    var body: some View {
        if session.meeting == nil {
            Button("Start meeting") {
                session.start()
                openWindow(id: "main")
            }
            .keyboardShortcut("n")
            .disabled(!isSetUp || !session.canStart)
        } else {
            Button("Stop and save") { session.stop() }
                .keyboardShortcut(".")
                .disabled(!session.isListening)
        }
        Button("Mark moment") { session.markMoment() }
            .keyboardShortcut("k")
            .disabled(!session.isListening)
        Button("Show transcript") {
            library.showsLive = true
            openWindow(id: "main")
        }
        .keyboardShortcut("t")
        .disabled(session.meeting == nil)
        Divider()
        Button("Choose meetings folder…") { library.chooseFolder() }
            .disabled(session.meeting != nil)
        Button("Show meetings folder") { library.showFolder() }
        Button("Edit word list…") {
            // The question about the word model is asked in the main window.
            if library.needsWordModel { openWindow(id: "main") }
            library.editWords(asking: questions)
        }
    }
}

#if DEBUG
    private struct ListeningCheckCommand: View {
        @Environment(\.openWindow) private var openWindow

        var body: some View {
            Button("Listening check") { openWindow(id: "listening-check") }
            Button("Panel check") { openWindow(id: "panel-check") }
        }
    }

    /// Keeps a check window out of what macOS reopens at the next launch, so it shows
    /// only when a menu item or a launch flag asks for it.
    struct NotReopened: NSViewRepresentable {
        func makeNSView(context: Context) -> NSView { NSView() }

        func updateNSView(_ view: NSView, context: Context) {
            DispatchQueue.main.async { view.window?.isRestorable = false }
        }
    }

    /// `-show panel` opens the panel in a window at launch and `-show settings` the Settings
    /// window (`-settingsPane privacy` picks the pane); `-rehearse 40` runs a meeting;
    /// `-summarize YES` writes a summary of the open meeting; `-dark YES` draws dark mode.
    private struct DebugOpening: ViewModifier {
        let session: MeetingSession
        let dictation: DictationSession
        let library: Library
        let skills: Skills
        let ask: Ask
        let notes: EventNotes
        @Environment(\.openWindow) private var openWindow

        func body(content: Content) -> some View {
            content.task {
                if UserDefaults.standard.bool(forKey: "dark") {
                    NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
                }
                let shown = UserDefaults.standard.string(forKey: "show") ?? ""
                if shown.contains("panel") { openWindow(id: "panel-check") }
                if shown.contains("about") { openWindow(id: "about") }
                if shown.contains("settings") { openWindow(id: SettingsPane.window) }
                // `-show meeting` opens the newest meeting instead of the home page, and
                // `-show meetings` the list of every meeting.
                if shown == "meetings" {
                    library.showsAll = true
                } else if shown.contains("meeting") {
                    library.isReading = true
                }
                // `-find <words>` types them into the search of all meetings.
                if let words = UserDefaults.standard.string(forKey: "find") { library.query = words }
                if UserDefaults.standard.bool(forKey: "summarize") {
                    // The agents are looked for after launch; give that a moment.
                    for _ in 0..<20 where skills.rewriter == nil {
                        try? await Task.sleep(for: .milliseconds(250))
                    }
                    if let url = library.selection, let writer = skills.rewriter {
                        // `-template <file or id>` picks the template for this one summary.
                        let picked = UserDefaults.standard.string(forKey: "template")
                        library.summarize(
                            url, with: writer,
                            template: picked.map(skills.templates.template) ?? skills.templates.every)
                    }
                }
                // `-show ask` opens the Ask page; `-askOnly YES` looks in the newest meeting
                // alone; `-ask "<question>"` asks it, or with `-askTrouble <kind>` draws that
                // trouble instead.
                let question = UserDefaults.standard.string(forKey: "ask")
                if shown == "ask" || question != nil { ask.isShown = true }
                if UserDefaults.standard.bool(forKey: "askOnly") { ask.scope = library.selection }
                if let question {
                    if let kind = UserDefaults.standard.string(forKey: "askTrouble") {
                        ask.rehearse(question, trouble: kind)
                    } else {
                        for _ in 0..<20 where skills.writer != .none && skills.rewriter == nil {
                            try? await Task.sleep(for: .milliseconds(250))
                        }
                        ask.ask(question, in: library, with: skills)
                    }
                }
                library.rehearseSummaryTrouble()
                session.rehearseIfAsked()
                notes.rehearseIfAsked()
                dictation.rehearseIfAsked()
                // `-show home` stays on the home page while a rehearsed meeting runs.
                if shown.contains("home") { library.showsLive = false }
            }
        }
    }
#endif
