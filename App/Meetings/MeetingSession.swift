import AVFoundation
import AppKit
import Carbon.HIToolbox
import DotHearCore
import SwiftUI

/// The meeting being listened to: starts and stops the listening core, keeps the lines,
/// and saves the file. There is one for the whole app, so the panel, the transcript
/// window and the library all show the same state.
@Observable
final class MeetingSession {
    enum Phase: Equatable { case idle, starting, listening, saving }

    enum Problem: Equatable {
        case microphoneOff
        case modelMissing
        /// The model is being fetched again; 0 to 1.
        case modelDownloading(Double)
        case couldNotStart
        /// The meeting is still in memory. Nothing is lost until the app quits.
        case notSaved
    }

    enum Outcome: Equatable {
        case saved(URL)
        case nothingHeard
    }

    private(set) var phase = Phase.idle
    /// The calendar event going on when a meeting starts, if the calendar is shown.
    /// The meeting takes its name and its guests.
    var event: () -> CalendarEvent? = { nil }
    /// Told when listening has begun, with the event the meeting belongs to.
    var onStarted: ((CalendarEvent?) -> Void)?
    /// The event the person picked from a note, for the meeting about to start.
    private var chosen: CalendarEvent?
    /// The event to start a meeting for as soon as the one being saved is saved.
    private var next: CalendarEvent?
    private(set) var meeting: Meeting?
    /// Seconds since the meeting started.
    private(set) var elapsed: TimeInterval = 0
    /// Which of the three menu bar frames fits the sound right now, 1 to 3.
    private(set) var levelFrame = 2
    private(set) var problem: Problem?
    /// False when macOS does not let dotHear record what the Mac plays.
    private(set) var hearsThem = true
    /// The call app holding the microphone, when there is one and dotHear is not listening.
    private(set) var callApp: String?
    private(set) var outcome: Outcome?

    private let library: Library
    private var modelStore = ModelStore()
    /// Told each time a meeting is saved for the first time after it ends.
    var onSaved: ((URL) -> Void)?
    private var loaded: ModelStore.Loaded?
    private let mic = MicCapture()
    private let tap = SystemTap()
    private let meter = LevelMeter()
    private var themSink: AsyncStream<[Float]>.Continuation?
    private var isTapRunning = false
    /// Added to every Them time: the tap can join after the meeting started.
    private var themOffset: TimeInterval = 0
    private var savedURL: URL?
    private var lastAutosave = Date.distantPast
    private var unsaved: Meeting?
    /// Decides when the call a meeting was started for is over.
    private var callEnd = CallEnd()
    /// What the call's window showed, while speaker names are on.
    private var sightings: SpeakerSightings?

    init(library: Library) {
        self.library = library
        HotKeys.shared.on(key: kVK_ANSI_M, modifiers: controlKey | optionKey) { [weak self] in
            // Not before the first run has asked for the microphone in its own words.
            guard UserDefaults.standard.bool(forKey: FirstRunModel.doneKey) else { return }
            self?.start()
        }
        HotKeys.shared.on(key: kVK_ANSI_K, modifiers: controlKey | optionKey) { [weak self] in
            self?.markMoment()
        }
        #if DEBUG
            // `-problem microphoneOff` (or modelMissing, couldNotStart, notSaved) shows that block.
            switch UserDefaults.standard.string(forKey: "problem") {
            case "microphoneOff": problem = .microphoneOff
            case "modelMissing": problem = .modelMissing
            case "couldNotStart": problem = .couldNotStart
            case "notSaved": problem = .notSaved
            default: break
            }
        #endif
        Task { await watchForCalls() }
    }

    #if DEBUG
        /// `-rehearse 40` runs a real meeting with nobody at the keyboard: start, mark a
        /// moment halfway, stop and save after that many seconds.
        func rehearseIfAsked() {
            // `-demo <file>` shows a saved meeting as if it were being heard, with no audio on.
            if let path = UserDefaults.standard.string(forKey: "demo"),
                let text = try? String(contentsOfFile: path, encoding: .utf8),
                let shown = MeetingFile.meeting(from: text)
            {
                meeting = shown
                elapsed = (shown.lines.last?.start ?? 0) + 5
                phase = .listening
                library.showsLive = true
                return
            }
            let seconds = UserDefaults.standard.double(forKey: "rehearse")
            guard seconds > 0 else { return }
            Task {
                try? await Task.sleep(for: .seconds(2))
                start()
                try? await Task.sleep(for: .seconds(seconds / 2))
                markMoment()
                try? await Task.sleep(for: .seconds(seconds / 2))
                stop()
            }
        }
    #endif

    var isListening: Bool { phase == .listening }

    /// 03:12, or 1:02:09 past the hour.
    var clock: String {
        let total = Int(elapsed)
        let tail = String(format: "%02d:%02d", total % 3600 / 60, total % 60)
        return total >= 3600 ? "\(total / 3600):\(tail)" : tail
    }

    var sign: Sign.State {
        switch phase {
        case .listening: .listening(elapsed: clock)
        case .starting: .busy("Getting ready")
        case .saving: .busy("Saving")
        case .idle: problem == .microphoneOff ? .blocked : .notListening
        }
    }

    // MARK: Start and stop

    /// - Parameter event: The calendar event the person picked. Without one, the meeting
    ///   belongs to whichever event is going on.
    func start(for event: CalendarEvent? = nil) {
        guard phase == .idle else { return }
        chosen = event
        outcome = nil
        phase = .starting
        library.showsLive = true
        Task {
            do {
                try await listen()
            } catch {
                mic.stop()
                tap.stop()
                meeting = nil
                chosen = nil
                problem = .couldNotStart
                phase = .idle
            }
        }
    }

    /// Saves the meeting being heard, then starts one for the event that just began.
    func stopAndStart(for event: CalendarEvent) {
        guard phase == .listening else { return }
        next = event
        stop()
    }

    func stop() {
        guard phase == .listening else { return }
        phase = .saving
        // Ending the inputs lets the last line finish before the stream closes.
        mic.stop()
        tap.stop()
        themSink?.finish()
    }

    func markMoment() {
        guard phase == .listening else { return }
        meeting?.markLatest()
    }

    func setMarked(_ isMarked: Bool, line: TranscriptLine.ID) {
        meeting?.setMarked(isMarked, line: line)
    }

    func setName(_ name: String?, line: TranscriptLine.ID, andUnnamed: Bool) {
        meeting?.setName(name, line: line, andUnnamed: andUnnamed)
    }

    private func listen() async throws {
        let event = chosen ?? self.event()
        chosen = nil
        guard await microphoneAllowed() else {
            problem = .microphoneOff
            phase = .idle
            return
        }
        guard loaded != nil || modelStore.isDownloaded else {
            problem = .modelMissing
            phase = .idle
            return
        }
        problem = nil
        let loaded = try await loadedModel()
        // Read at every start, so a word added between meetings counts in the next one.
        let transcriber = await loaded.transcriber(knowing: library.words)
        let names = SpeakerNaming.isOn ? SpeakerSightings() : nil
        let listener = Listener(
            transcriber: transcriber, cutterSettings: loaded.cutterSettings, names: names
        ) { loaded.makeVoiceDetector() }
        let reading = names.map { names in
            let log = SpeakerNaming.log
            return Task.detached(priority: .utility) {
                log?.started()
                var note: (@Sendable (SpeakerLook?, Duration) -> Void)?
                if let log { note = { look, took in log.saw(look, took: took) } }
                await SpeakerWatch().follow(into: names, note: note)
                log?.ended()
            }
        }
        sightings = names
        defer {
            reading?.cancel()
            sightings = nil
        }

        let voice = try mic.start()
        let (me, meSink) = AsyncStream<[Float]>.makeStream()
        Task { await Self.pump(voice, into: meSink, meter: meter, thenEnds: true) }
        let (them, sink) = AsyncStream<[Float]>.makeStream()
        themSink = sink
        let started = Date.now
        meeting = Meeting(
            title: event?.title ?? Meeting.defaultTitle(source: callApp), started: started,
            source: callApp)
        // Written once, here. The calendar is not read again for this meeting.
        meeting?.attendees = event?.guests ?? []
        meeting?.leavesOutFillers = UserDefaults.standard.bool(forKey: Fillers.key)
        elapsed = 0
        savedURL = nil
        callEnd = CallEnd()
        connectSystemAudio()
        phase = .listening
        onStarted?(event)

        let ticking = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                elapsed = Date.now.timeIntervalSince(started)
                showLevel()
                if Int(elapsed * 4) % 8 == 0 { noteSystemAudioAccess() }
            }
        }
        for await line in listener.lines(me: me, them: them) { hear(line) }
        ticking.cancel()
        finish()
    }

    /// Steps the menu bar image with the sound. It holds still under Reduce Motion.
    private func showLevel() {
        let level = meter.take()
        let frame =
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? 2 : LevelMeter.frame(for: level)
        if frame != levelFrame { levelFrame = frame }
    }

    private func hear(_ line: TranscriptLine) {
        var line = line
        if line.speaker == .them { line.start += themOffset }
        let earlier = meeting?.lines.suffix(13).filter { $0.id != line.id }.map(\.text) ?? []
        meeting?.hear(
            line,
            isUnknownSpeech: UnknownSpeech.isAll(line.text, confidence: line.confidence, after: earlier))
        // A crash or a dead battery should not cost the whole meeting.
        guard line.isFinal, Date.now.timeIntervalSince(lastAutosave) > 15, var copy = meeting
        else { return }
        copy.duration = elapsed
        do {
            savedURL = try library.store.save(copy, replacing: savedURL)
            if problem == .notSaved { problem = nil }
        } catch {
            // Said now, while the folder can still be changed. The file written so far keeps
            // its place, so the next save that works goes over it and not beside it.
            problem = .notSaved
        }
        lastAutosave = .now
    }

    private func finish() {
        isTapRunning = false
        themSink = nil
        hearsThem = true
        levelFrame = 2
        themOffset = 0
        lastAutosave = .distantPast
        guard var done = meeting else {
            next = nil
            return phase = .idle
        }
        meeting = nil
        done.duration = elapsed
        done.settle()
        if done.lines.isEmpty {
            outcome = .nothingHeard
        } else {
            save(done)
        }
        phase = .idle
        startNext()
    }

    private func startNext() {
        guard let event = next else { return }
        next = nil
        start(for: event)
    }

    private func save(_ meeting: Meeting) {
        do {
            let url = try library.store.save(meeting, replacing: savedURL)
            savedURL = nil
            unsaved = nil
            if problem == .notSaved { problem = nil }
            library.reload(select: url)
            outcome = .saved(url)
            onSaved?(url)
        } catch {
            unsaved = meeting
            problem = .notSaved
        }
    }

    // MARK: Fixing a problem

    /// The folder was full, gone or locked. Pick another one and write the meeting there.
    func saveSomewhereElse() {
        library.chooseFolder()
        savedURL = nil
        // A meeting still being heard is written to the new folder with its next line.
        lastAutosave = .distantPast
        if let unsaved { save(unsaved) }
    }

    func openMicrophoneSettings() {
        openPrivacyPane("Privacy_Microphone")
    }

    func allowSystemAudio() {
        guard SystemAudioAccess.status == .notAsked else {
            return openPrivacyPane("Privacy_AudioCapture")
        }
        Task {
            _ = await SystemAudioAccess.request()
            NSApplication.shared.activate()
            noteSystemAudioAccess()
        }
    }

    func downloadModel() {
        guard problem == .modelMissing || problem == .couldNotStart else { return }
        problem = .modelDownloading(0)
        Task {
            do {
                loaded = try await modelStore.load { progress in
                    Task { @MainActor in
                        guard case .modelDownloading(let reached) = self.problem else { return }
                        self.problem = .modelDownloading(max(reached, progress.fraction))
                    }
                }
                problem = nil
            } catch {
                problem = .modelMissing
            }
        }
    }

    /// Called when the person comes back to dotHear, in case they changed something
    /// in System Settings.
    func lookAgain() {
        #if DEBUG
            // A problem asked for at launch stays up so it can be looked at.
            if UserDefaults.standard.string(forKey: "problem") != nil { return }
        #endif
        if problem == .microphoneOff,
            AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        {
            problem = nil
        }
        noteSystemAudioAccess()
    }

    private func openPrivacyPane(_ pane: String) {
        let address = "x-apple.systempreferences:com.apple.preference.security?\(pane)"
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }

    // MARK: The two inputs

    private func microphoneAllowed() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .audio)
        default: false
        }
    }

    /// Dictation uses the same loaded model, so it is only ever in memory once.
    var hasModel: Bool { loaded != nil || modelStore.isDownloaded }

    /// The person picked another speech model in Settings. It is loaded at the next
    /// meeting or dictation; one already running keeps the model it started with.
    func speechModelChanged() {
        modelStore = ModelStore()
        if meeting == nil { loaded = nil }
    }

    func loadedModel() async throws -> ModelStore.Loaded {
        if let loaded { return loaded }
        let fresh = try await modelStore.load()
        loaded = fresh
        return fresh
    }

    private func connectSystemAudio() {
        guard let themSink, !isTapRunning else { return }
        guard SystemAudioAccess.status != .refused, let stream = try? tap.start() else {
            hearsThem = false
            return
        }
        hearsThem = true
        isTapRunning = true
        themOffset = elapsed
        Task { await Self.pump(stream, into: themSink, meter: meter, thenEnds: false) }
    }

    /// A refused tap still runs, it just delivers silence. So the permission is the only
    /// way to know whether Them is being heard.
    private func noteSystemAudioAccess() {
        guard phase == .listening else { return }
        switch SystemAudioAccess.status {
        case .refused: hearsThem = false
        case .allowed where !hearsThem:
            if isTapRunning {
                hearsThem = true
            } else {
                connectSystemAudio()
            }
        default: break
        }
    }

    @concurrent
    nonisolated private static func pump(
        _ source: AsyncStream<[Float]>, into sink: AsyncStream<[Float]>.Continuation,
        meter: LevelMeter, thenEnds: Bool
    ) async {
        for await chunk in source {
            meter.heard(chunk)
            sink.yield(chunk)
        }
        if thenEnds { sink.finish() }
    }

    // MARK: The offer

    private func watchForCalls() async {
        #if DEBUG
            // `-callApp Zoom` shows the offer without a call.
            let pretend = UserDefaults.standard.string(forKey: "callApp")
        #else
            let pretend: String? = nil
        #endif
        while !Task.isCancelled {
            if phase == .idle {
                callApp = pretend ?? MicUsers.callApp(among: MicUsers.bundleIDs())
            } else if phase == .listening {
                let held = (pretend ?? MicUsers.callApp(among: MicUsers.bundleIDs())) != nil
                // The watcher looks every 4 seconds while it sees no call.
                let shows = sightings?.sawCall(since: .now.addingTimeInterval(-6)) ?? false
                if callEnd.isOver(micHeld: held, callShows: shows) { stop() }
            }
            try? await Task.sleep(for: .seconds(2))
        }
    }
}
