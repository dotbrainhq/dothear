import DotHearCore
import SwiftUI

// MARK: General

struct GeneralPane: View {
    @Environment(Library.self) private var library
    @Environment(MeetingSession.self) private var session
    @Environment(Updates.self) private var updates

    var body: some View {
        SettingsGroup(
            title: "Meetings folder",
            about: "Each meeting is one plain Markdown file here. Any app can read them."
        ) {
            Text(library.store.folder.shortPath)
                .font(Tokens.body)
                .foregroundStyle(Tokens.ink)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
            HStack(spacing: 8) {
                Button("Choose another folder") { library.chooseFolder() }
                    .buttonStyle(LineButtonStyle())
                    .disabled(session.meeting != nil)
                Button {
                    library.showFolder()
                } label: {
                    Labeled("Show in Finder", icon: "folder")
                }
                .buttonStyle(LineButtonStyle())
            }
            if session.meeting != nil {
                SettingsNote("The folder can be changed once this meeting has ended.")
            }
        }
        AppearanceGroup()
        SettingsGroup(title: "Shortcuts", about: "These work from any app.") {
            VStack(spacing: 0) {
                SettingsLine(title: "Start a meeting") { Kbd("⌃⌥M") }
                SettingsLine(title: "Mark a moment", about: "While a meeting is being heard.") {
                    Kbd("⌃⌥K")
                }
                DictateLine()
                SettingsLine(
                    title: "Stop without pasting",
                    about: "While you dictate. The words are thrown away."
                ) { Kbd("Esc") }
            }
        }
        SpeakerNamesGroup()
        FillerSoundsGroup()
        if updates.isOffered { UpdatesGroup() }
    }
}

/// The switch that leaves uh and um out of what dotHear writes down.
private struct FillerSoundsGroup: View {
    @AppStorage(Fillers.key) private var isOn = false

    var body: some View {
        SettingsGroup(title: "Transcripts", about: "How your words read once they are written down.") {
            Toggle(isOn: $isOn) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Leave out filler sounds")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Tokens.ink)
                    Text(
                        "Sounds such as uh, um and ah are not written into meeting transcripts or dictation. Every word stays as it was said."
                    )
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink2)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .tint(Tokens.ink)
            .padding(12)
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Tokens.line, lineWidth: 1))
            if isOn {
                SettingsNote("Counts from the next meeting and the next dictation, so meetings already saved keep their text.")
            }
        }
    }
}

/// The beta switch for names in the transcript. With the switch on and no Accessibility
/// permission, it says so and offers the way to System Settings.
private struct SpeakerNamesGroup: View {
    @AppStorage(SpeakerNaming.key) private var isOn = false
    @State private var isAllowed = SpeakerNaming.isAllowed

    var body: some View {
        SettingsGroup(title: "Speaker names", about: "Who said what, read from your meeting app.") {
            Toggle(isOn: $isOn) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        Text("Name who is speaking")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Tokens.ink)
                        Text("Beta")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Tokens.ink2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Tokens.line, lineWidth: 1))
                    }
                    Text(
                        "Reads the names and the speaker your meeting app shows. A line dotHear is not sure about stays as Them."
                    )
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink2)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .tint(Tokens.ink)
            .padding(12)
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Tokens.line, lineWidth: 1))
            if isOn, !isAllowed {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("dotHear needs Accessibility to read the names")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Tokens.ink)
                        Text("Until then, lines stay as Them.")
                            .font(Tokens.small)
                            .foregroundStyle(Tokens.ink2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Open System Settings") { SpeakerNaming.askForAccess() }
                        .buttonStyle(LineButtonStyle())
                }
            } else if isOn {
                SettingsNote(
                    "Names are read while you are in the meeting and saved only in your transcript. Nobody in the meeting is told, and nothing is sent."
                )
            }
        }
        .task {
            // macOS does not say when the permission changes, so look while this is on screen.
            while !Task.isCancelled {
                isAllowed = SpeakerNaming.isAllowed
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

/// The switch for the daily check, and the version with a check by hand. Both are greyed
/// while "Keep everything on this Mac" is on; the person's choice is kept underneath.
private struct UpdatesGroup: View {
    @Environment(Updates.self) private var updates

    var body: some View {
        let isOff = updates.isLocked || !updates.isSetUp
        SettingsGroup(
            title: "Updates",
            about:
                "A check asks dothear.com for the newest version number. It sends nothing about you or your meetings."
        ) {
            VStack(spacing: 0) {
                Toggle(isOn: Binding(get: { updates.isOn }, set: { updates.choose($0) })) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: updates.isLocked ? "lock" : "arrow.down.to.line")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(isOff ? Tokens.ink3 : Tokens.ink)
                            .frame(width: 18, height: 17)
                            .accessibilityHidden(true)
                        words(
                            "Check for updates automatically",
                            updates.isLocked
                                ? "Off while “Keep everything on this Mac” is on. Turn that off in Privacy to check."
                                : "Once a day. dotHear asks before it installs anything.",
                            isOff: isOff)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch)
                .tint(Tokens.ink)
                .disabled(isOff)
                .padding(12)
                Rectangle().fill(Tokens.lineSoft).frame(height: 1)
                HStack(alignment: .center, spacing: 10) {
                    words(updates.title, updates.detail, isOff: isOff)
                        .monospacedDigit()
                        .padding(.leading, 28)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if updates.ready != nil {
                        Button("Install and reopen") { updates.install() }
                            .buttonStyle(InkButtonStyle(big: false))
                    } else {
                        Button("Check now") { updates.check() }
                            .buttonStyle(LineButtonStyle())
                            .disabled(!updates.canCheck)
                    }
                }
                .padding(12)
            }
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Tokens.line, lineWidth: 1))
            #if DEBUG
                if !updates.isSetUp { SettingsNote("Updates are not set up in this build.") }
            #endif
        }
    }

    private func words(_ title: String, _ about: String, isOff: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isOff ? Tokens.ink3 : Tokens.ink)
            Text(about)
                .font(Tokens.small)
                .foregroundStyle(isOff ? Tokens.ink3 : Tokens.ink2)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: Speech model

/// One download at a time, started only by the person.
@Observable
final class SpeechDownload {
    private(set) var running: SpeechModel?
    private(set) var fraction = 0.0
    /// True once the files are here and the Mac is getting the model ready.
    private(set) var isPreparing = false
    private(set) var failed: SpeechModel?

    func start(_ model: SpeechModel, then done: @escaping () -> Void) {
        guard running == nil else { return }
        running = model
        fraction = 0
        isPreparing = false
        failed = nil
        Task {
            do {
                try await ModelStore(model: model).download { progress in
                    Task { @MainActor in
                        self.fraction = max(self.fraction, progress.fraction)
                        self.isPreparing = progress.isPreparing
                    }
                }
                running = nil
                done()
            } catch {
                running = nil
                failed = model
            }
        }
    }
}

struct SpeechPane: View {
    @Environment(MeetingSession.self) private var session
    @AppStorage(SpeechModel.key) private var stored = ""
    @AppStorage(WhisperLanguage.key) private var language = ""
    @State private var download = SpeechDownload()
    /// Bumped after a download so the rows read the disk again.
    @State private var looked = 0
    /// The model a Remove could not take off the disk, so the row can say so.
    @State private var notRemoved: SpeechModel?
    @Environment(Questions.self) private var questions

    private var chosen: SpeechModel { SpeechModel(rawValue: stored) ?? .current() }

    var body: some View {
        SettingsGroup(
            title: "The model that turns speech into text",
            about:
                "All run on this Mac only. Speech never leaves this Mac with any of them."
        ) {
            ForEach(SpeechModel.allCases) { model in
                let store = ModelStore(model: model)
                let isHere = store.isDownloaded
                Choice(
                    title: model == .ultra ? "\(model.name), recommended" : model.name,
                    about: model.about,
                    note: state(of: model, isHere: isHere),
                    isOn: model == chosen
                ) {
                    stored = model.rawValue
                    session.speechModelChanged()
                } extra: {
                    if !isHere, download.running == nil {
                        Button {
                            download.start(model) {
                                looked += 1
                                session.speechModelChanged()
                            }
                        } label: {
                            Labeled(
                                download.failed == model ? "Try again" : "Download",
                                icon: "arrow.down.to.line")
                        }
                        .buttonStyle(LineButtonStyle())
                        .padding(.top, 6)
                    } else if download.running == model {
                        // Preparing has no steady pace, so the bar only shows it is busy.
                        ProgressView(value: download.isPreparing ? nil : download.fraction)
                            .progressViewStyle(.linear)
                            .tint(Tokens.ink)
                            .frame(maxWidth: 260)
                            .padding(.top, 6)
                            .accessibilityLabel(
                                download.isPreparing
                                    ? "Preparing \(model.name)" : "Downloading \(model.name)")
                    } else if isHere, model != chosen {
                        // A running meeting may still be reading this model.
                        Button { askToRemove(model) } label: {
                            Labeled("Remove from this Mac", icon: "trash")
                        }
                        .buttonStyle(LineButtonStyle())
                        .disabled(session.meeting != nil)
                        .padding(.top, 6)
                    }
                    if notRemoved == model, isHere {
                        SettingsNote("\(model.name) could not be removed. It is still on this Mac.")
                    }
                    if model == .whisper, isHere { whisperLanguage }
                }
                .id("\(model.rawValue) \(looked)")
            }
            SettingsNote(
                "A change counts from the next meeting or dictation. One that is running keeps the model it started with."
            )
        }
        #if DEBUG
            .onAppear {
                // `-removeModel standard` opens the question at launch.
                UserDefaults.standard.string(forKey: "removeModel")
                    .flatMap(SpeechModel.init).map(askToRemove)
            }
        #endif
    }

    private var whisperLanguage: some View {
        VStack(alignment: .leading, spacing: 6) {
            Rectangle().fill(Tokens.line).frame(height: 1)
            HStack(spacing: 10) {
                Text("Language spoken")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Tokens.ink)
                Picker("Language spoken", selection: $language) {
                    Text("Work it out for each sentence").tag("")
                    Divider()
                    ForEach(WhisperLanguage.all) { language in
                        Text(language.name).tag(language.code)
                    }
                }
                .labelsHidden()
                .fixedSize()
                .onChange(of: language) { session.speechModelChanged() }
            }
            SettingsNote(
                "Choose one when your meetings are in a single language. Whisper then stops guessing, which helps most with Hindi."
            )
        }
        .padding(.top, 8)
    }

    private func askToRemove(_ model: SpeechModel) {
        questions.ask(
            "Remove \(model.name)?",
            message:
                "This frees \(model.approximateBytes / 1_000_000) MB. You can download it again at any time.",
            action: "Remove"
        ) {
            do {
                try ModelStore(model: model).delete()
                if notRemoved == model { notRemoved = nil }
            } catch {
                notRemoved = model
            }
            looked += 1
            session.speechModelChanged()
        }
    }

    private func state(of model: SpeechModel, isHere: Bool) -> String {
        let megabytes = model.approximateBytes / 1_000_000
        if download.running == model, download.isPreparing {
            return "Preparing, once. This takes a few minutes."
        }
        if download.running == model {
            return "Downloading, \(Int(download.fraction * 100)) percent of about \(megabytes) MB"
        }
        if download.failed == model {
            return "The download stopped. Check the internet connection."
        }
        return isHere
            ? "Downloaded, \(megabytes) MB on this Mac"
            : "Not downloaded yet. About \(megabytes) MB, fetched once."
    }
}

// MARK: Word list

struct WordsPane: View {
    @Environment(Library.self) private var library
    @Environment(MeetingSession.self) private var session
    @Environment(Questions.self) private var questions
    @State private var text = ""
    @State private var saved = ""
    @State private var hasWordModel = ModelStore().isWordModelDownloaded
    @State private var wordModelNotRemoved = false

    private var count: Int { WordList.words(in: text).count }

    var body: some View {
        SettingsGroup(
            title: "Words dotHear should spell your way",
            about:
                "Names, products and terms it keeps getting wrong. One per line, three letters or more, up to \(WordList.limit)."
        ) {
            TextEditor(text: $text)
                .font(.system(size: 13))
                .foregroundStyle(Tokens.ink)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 220)
                .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Tokens.line, lineWidth: 1))
                .accessibilityLabel("Word list")
            HStack(spacing: 10) {
                Button("Save") {
                    if library.saveWords(text) { saved = text }
                }
                .buttonStyle(InkButtonStyle(big: false))
                .disabled(text == saved)
                Text(
                    count == WordList.limit
                        ? "\(count) words, the most the list holds"
                        : "\(count) of \(WordList.limit) words"
                )
                .font(Tokens.small)
                .monospacedDigit()
                .foregroundStyle(Tokens.ink2)
                Spacer(minLength: 0)
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([library.wordsFile])
                } label: {
                    Labeled("Show file", icon: "folder")
                }
                .buttonStyle(LineButtonStyle())
                .disabled(!FileManager.default.fileExists(atPath: library.wordsFile.path))
            }
            SettingsNote(
                "Saved as \(WordList.fileName) in your meetings folder. A change counts from the next meeting or dictation."
            )
        }
        SettingsGroup(
            title: "The word model",
            about:
                "A second, smaller model checks each sentence against your list. It runs on this Mac only."
        ) {
            if library.wordModel == .downloading {
                SettingsNote("Downloading. Your list counts from the first meeting after it finishes.")
            } else if hasWordModel || ModelStore().isWordModelDownloaded {
                SettingsNote(
                    "Downloaded, about \(ModelStore.approximateWordModelBytes / 1_000_000) MB on this Mac.")
                // A running meeting may still be reading this model.
                Button {
                    questions.ask(
                        "Remove the word model?",
                        message:
                            "This frees \(ModelStore.approximateWordModelBytes / 1_000_000) MB. Your word list stays, but it is not used until you download the model again.",
                        action: "Remove"
                    ) {
                        do {
                            try ModelStore().deleteWordModel()
                            wordModelNotRemoved = false
                        } catch {
                            wordModelNotRemoved = true
                        }
                        hasWordModel = ModelStore().isWordModelDownloaded
                    }
                } label: {
                    Labeled("Remove from this Mac", icon: "trash")
                }
                .buttonStyle(LineButtonStyle())
                .disabled(session.meeting != nil)
                if wordModelNotRemoved {
                    SettingsNote("The word model could not be removed. It is still on this Mac.")
                }
            } else {
                SettingsNote(
                    library.wordModel == .failed
                        ? "The download stopped. Check the internet connection. Until it is here, your list is not used."
                        : "Not downloaded yet, so your list is not used. About \(ModelStore.approximateWordModelBytes / 1_000_000) MB, fetched once."
                )
                Button {
                    library.downloadWordModel()
                } label: {
                    Labeled(
                        library.wordModel == .failed ? "Try again" : "Download",
                        icon: "arrow.down.to.line")
                }
                .buttonStyle(LineButtonStyle())
            }
        }
        .onChange(of: library.wordModel) { hasWordModel = ModelStore().isWordModelDownloaded }
        .onAppear {
            let onDisk = (try? String(contentsOf: library.wordsFile, encoding: .utf8)) ?? ""
            text = onDisk
            saved = onDisk
        }
    }
}

// MARK: Summaries

struct SummariesPane: View {
    @Environment(Skills.self) private var skills
    @State private var commandLinked = CommandLineTool.isLinked
    /// Why the command could not be added, in macOS's words.
    @State private var commandTrouble: String?

    var body: some View {
        SettingsGroup(
            title: "Who writes summaries and polished dictation",
            about: "One writer for the whole app. Until you pick one, nothing is rewritten and nothing leaves this Mac."
        ) {
            Choice(
                title: "The local model",
                about: "Apple's on-device model. Runs on this Mac and works offline.",
                note: localNote,
                isOn: skills.writer == .local,
                isOff: skills.localModel == .notOnThisMac && skills.writer != .local
            ) { skills.writer = .local }

            ForEach(AgentCLI.Kind.allCases, id: \.self) { kind in
                let isFound = skills.agents.contains { $0.kind == kind }
                if isFound || skills.writer == .agent(kind) {
                    Choice(
                        title: kind.displayName,
                        about: "Your own agent, already signed in on this Mac.",
                        note: agentNote(kind, isFound: isFound),
                        isOn: skills.writer == .agent(kind),
                        isOff: (skills.keepsOnThisMac || !isFound) && skills.writer != .agent(kind)
                    ) { skills.writer = .agent(kind) }
                }
            }
            if skills.agents.isEmpty {
                SettingsNote(
                    "dotHear also looks for Claude Code, Codex, GitHub Copilot, Droid, Qwen Code and Pi. None of them is on this Mac."
                )
            }

            Choice(
                title: "No one",
                about: "Transcripts only. Dictation pastes your exact words.",
                isOn: skills.writer == .none
            ) { skills.writer = .none }
        }
        SettingsGroup(title: "When a summary is written") {
            SettingsNote(
                "With the local model, a summary is written as soon as a meeting ends. With your own agent, dotHear waits until you ask on the meeting's page, so a transcript is sent only when you say so."
            )
        }
        SettingsGroup(
            title: "Let agents read your meetings",
            about: "An agent can ask dotHear for a meeting when you tell it to. dotHear never sends anything by itself."
        ) {
            Toggle(
                isOn: Binding(
                    get: { skills.letsAgentsRead && !skills.keepsOnThisMac },
                    set: { skills.letsAgentsRead = $0 })
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("MCP server")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(skills.keepsOnThisMac ? Tokens.ink3 : Tokens.ink)
                    (Text("Add this command to your agent: ")
                        + Text("dothear mcp").font(.system(size: 11.5, design: .monospaced)))
                        .font(Tokens.small)
                        .foregroundStyle(skills.keepsOnThisMac ? Tokens.ink3 : Tokens.ink2)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .tint(Tokens.ink)
            .disabled(skills.keepsOnThisMac)
            .padding(12)
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Tokens.line, lineWidth: 1))
            if skills.keepsOnThisMac {
                SettingsNote("Off while everything is kept on this Mac. Change that under Privacy.")
            }
            if commandLinked {
                SettingsNote("dothear is in Terminal.")
            } else {
                Button {
                    commandTrouble = CommandLineTool.add()
                    commandLinked = CommandLineTool.isLinked
                } label: {
                    Labeled("Add dothear to Terminal", icon: "terminal")
                }
                .buttonStyle(LineButtonStyle())
                SettingsNote("macOS asks for your password, because /usr/local/bin belongs to the system.")
                if let commandTrouble {
                    Text(commandTrouble)
                        .font(Tokens.small)
                        .foregroundStyle(Tokens.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var localNote: String {
        switch skills.localModel {
        case .ready: "Ready. Nothing is sent anywhere."
        case .notOnThisMac: "Not available: it needs macOS 26 or later on a Mac with Apple Intelligence."
        case .turnedOff: "Turn on Apple Intelligence in System Settings to use it."
        case .gettingReady: "macOS is still getting the model ready. It will work once that finishes."
        }
    }

    private func agentNote(_ kind: AgentCLI.Kind, isFound: Bool) -> String {
        if !isFound { return "No longer found on this Mac." }
        if skills.keepsOnThisMac {
            return "Off while everything is kept on this Mac. Change that under Privacy."
        }
        if kind.canReadFiles {
            return
                "Sends the text to \(kind.provider). It can open files on this Mac while it writes, and can't change one or run a command."
        }
        return "Sends the text to \(kind.provider)."
    }
}

// MARK: Privacy

struct PrivacyPane: View {
    @Environment(Skills.self) private var skills
    @Environment(Agenda.self) private var agenda
    @Environment(EventNotes.self) private var notes
    @State private var sent: [ConnectionLog.Entry] = []

    var body: some View {
        @Bindable var skills = skills
        SettingsGroup(title: "Sending text out") {
            Toggle(isOn: $skills.keepsOnThisMac) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Keep everything on this Mac")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Tokens.ink)
                    Text(
                        "No text is handed to an agent. Listening, your word list and the local model keep working, because they never leave this Mac."
                    )
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink2)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .tint(Tokens.ok)
            .padding(12)
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Tokens.line, lineWidth: 1))
            if skills.keepsOnThisMac {
                SettingsNote(
                    lockedOut.map { "Off while this is on: \($0), your chosen writer, and the MCP server." }
                        ?? "Off while this is on: your own agents, MCP server.")
            }
        }
        PersonalDataGroup()
        SettingsGroup(title: "Audio") {
            SettingsNote(
                "Audio is never saved. dotHear turns speech into text as it hears it and keeps only the text, in your meetings folder."
            )
        }
        SettingsGroup(title: "Calendar") {
            VStack(spacing: 0) {
            Toggle(isOn: Binding(get: { agenda.isShown }, set: { agenda.show($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Show my calendar on Home")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(agenda.access == .refused ? Tokens.ink3 : Tokens.ink)
                    Text(
                        "Today's events, what is up next and later this week, from the Calendar app on this Mac. A meeting started during an event takes its name. dotHear only reads, and sends nothing."
                    )
                    .font(Tokens.small)
                    .foregroundStyle(agenda.access == .refused ? Tokens.ink3 : Tokens.ink2)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .tint(Tokens.ink)
            .disabled(agenda.access == .refused)
            .padding(12)
            Rectangle().fill(Tokens.line).frame(height: 1)
            whenAnEventStarts.padding(12)
            }
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Tokens.line, lineWidth: 1))
            switch agenda.access {
            case .notAsked:
                SettingsNote("macOS has not been asked yet. Turning this on brings up its question once.")
            case .allowed:
                SettingsNote(
                    agenda.isShown
                        ? "Turning this off stops dotHear reading your events. The macOS permission itself can only be removed in System Settings."
                        : "dotHear reads no events while this is off. The macOS permission itself can only be removed in System Settings."
                )
                calendarSettings
            case .refused:
                Text(
                    "macOS is not letting dotHear read your calendar. Only you can change that: in System Settings, open Privacy & Security, then Calendars, and give dotHear full access."
                )
                .font(Tokens.small)
                .foregroundStyle(Tokens.ink)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                calendarSettings
            }
        }
        SettingsGroup(
            title: "Connections dotHear has made",
            about: "Everything that has gone out from, or come in to, this Mac because of dotHear."
        ) {
            VStack(spacing: 0) {
                ForEach(downloads, id: \.title) { item in
                    SettingsLine(title: item.title, about: item.about) { when(item.date) }
                }
                ForEach(sent) { entry in
                    let times = entry.times == 1 ? "once" : "\(entry.times) times"
                    if entry.through == ConnectionLog.updateCheck {
                        SettingsLine(
                            title: "\(entry.through), \(entry.to)",
                            about: entry.times == 1 ? "Once." : "\(entry.times) times."
                        ) { when(entry.last) }
                    } else if entry.through == MeetingTools.logName {
                        SettingsLine(
                            title: "Meetings read by \(entry.to)",
                            about: "Over MCP, \(times). Counted since this list was added."
                        ) { when(entry.last) }
                    } else {
                        SettingsLine(
                            title: "Text sent to \(entry.to)",
                            about: "Through \(entry.through), \(times). Counted since this list was added."
                        ) { when(entry.last) }
                    }
                }
                if !sent.contains(where: { $0.through != ConnectionLog.updateCheck }) {
                    SettingsLine(
                        title: "No text has been sent to an agent",
                        about: "Counted since this list was added."
                    ) { EmptyView() }
                }
            }
        }
        .onAppear { sent = skills.connections.entries() }
    }

    /// What the row under the switch says for each choice. "Needs the calendar." when
    /// no event is read.
    private var whenAnEventStarts: some View {
        @Bindable var notes = notes
        let words =
            if !agenda.isShown {
                "Needs the calendar."
            } else {
                switch notes.choice {
                case .ask:
                    "A note offers to start the meeting. Nothing is heard until you press Start meeting."
                case .byItself:
                    "dotHear starts listening when a call app uses the microphone during the event. It never starts from the clock alone."
                case .nothing:
                    "No note. A meeting you start yourself still takes the event's name and guests."
                }
            }
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("When an event starts")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(agenda.isShown ? Tokens.ink : Tokens.ink3)
                Text(words)
                    .font(Tokens.small)
                    .foregroundStyle(agenda.isShown ? Tokens.ink2 : Tokens.ink3)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Picker("When an event starts", selection: $notes.choice) {
                Text("Ask me").tag(EventStartChoice.ask)
                Text("Start by itself").tag(EventStartChoice.byItself)
                Text("Do nothing").tag(EventStartChoice.nothing)
            }
            .labelsHidden()
            .fixedSize()
            .disabled(!agenda.isShown)
        }
    }

    private var calendarSettings: some View {
        Button {
            agenda.openSystemSettings()
        } label: {
            Labeled("Open System Settings", icon: "arrow.up.forward.app")
        }
        .buttonStyle(LineButtonStyle())
    }

    private var lockedOut: String? {
        if case .agent(let kind) = skills.writer { return kind.displayName }
        return nil
    }

    private struct Download {
        let title: String
        let about: String
        let date: Date
    }

    private var downloads: [Download] {
        var found: [Download] = []
        for model in SpeechModel.allCases {
            if let date = ModelStore(model: model).downloaded {
                found.append(
                    Download(
                        title: "\(model.name) downloaded",
                        about: "From huggingface.co, once. Nothing was sent.", date: date))
            }
        }
        if let date = ModelStore().wordModelDownloaded {
            found.append(
                Download(
                    title: "Word model downloaded",
                    about: "From huggingface.co, once. Nothing was sent.", date: date))
        }
        return found.sorted { $0.date > $1.date }
    }

    private func when(_ date: Date) -> some View {
        Text(date.formatted(date: .abbreviated, time: .omitted))
            .font(Tokens.small)
            .monospacedDigit()
            .foregroundStyle(Tokens.ink2)
    }
}

/// The switch that swaps names and contact details for stand-ins before text goes to an
/// agent. Locked while nothing is sent at all.
private struct PersonalDataGroup: View {
    @Environment(Skills.self) private var skills

    private static let kinds: [(String, String)] = [
        ("People", "Person 1, Person 2"), ("Companies", "Company 1"), ("Places", "Place 1"),
        ("Email addresses", "Email 1"), ("Phone numbers", "Phone 1"), ("Card numbers", "Card 1"),
    ]

    var body: some View {
        @Bindable var skills = skills
        let isLocked = skills.keepsOnThisMac
        let isOn = skills.removesPersonalData && !isLocked
        SettingsGroup(
            title: "Personal data", about: "Only for text that goes to an agent you chose."
        ) {
            VStack(alignment: .leading, spacing: 0) {
                Toggle(
                    isOn: Binding(get: { isOn }, set: { skills.removesPersonalData = $0 })
                ) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Remove personal data first")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(isLocked ? Tokens.ink3 : Tokens.ink)
                        Text(
                            isLocked
                                ? "Not needed while \u{201C}Keep everything on this Mac\u{201D} is on. Nothing is sent."
                                : "Names, email addresses, phone numbers and card numbers are swapped for stand-ins like Person 1 before text goes to your agent."
                        )
                        .font(Tokens.small)
                        .foregroundStyle(Tokens.ink2)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch)
                .tint(Tokens.ok)
                .disabled(isLocked)
                .padding(12)
                if isOn {
                    row("What is swapped") {
                        VStack(spacing: 0) {
                            ForEach(Self.kinds, id: \.0) { kind, standIn in
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Text(kind)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(Tokens.ink)
                                        .frame(width: 130, alignment: .leading)
                                    Text(standIn).font(Tokens.small).foregroundStyle(Tokens.ink2)
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, 5)
                                .overlay(alignment: .top) {
                                    Rectangle().fill(Tokens.lineSoft).frame(height: 1)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                        .padding(.top, 6)
                    }
                    row("It can miss things") {
                        Text(
                            "A name dotHear does not recognise goes out as it was said. Read a transcript first if it must not leave this Mac at all, or turn on \u{201C}Keep everything on this Mac\u{201D}."
                        )
                        .font(Tokens.small)
                        .foregroundStyle(Tokens.ink2)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                    }
                }
            }
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Tokens.line, lineWidth: 1))
        }
    }

    private func row(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Tokens.ink)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .overlay(alignment: .top) { Rectangle().fill(Tokens.line).frame(height: 1) }
    }
}
