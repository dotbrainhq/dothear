import AVFoundation
import AppKit
import Carbon.HIToolbox
import DotHearCore
import SwiftUI

/// Dictation from any app: hold the shortcut and speak, let go, and the words are pasted
/// where the caret is. A short press keeps it listening until the next press, and Esc
/// stops it with nothing pasted.
@Observable
final class DictationSession {
    enum Phase: Equatable {
        case idle
        /// `locked` after a short press: listening goes on with the keys up.
        case listening(locked: Bool)
        case writing
        case pasted
        /// dotHear may not paste yet, so the words wait on the clipboard.
        case copied
        case nothingHeard
        /// Stopped with Esc: the words were thrown away.
        case stopped
        case cannotListen(String)
    }

    static let barCount = 6
    /// A press shorter than this is a tap, which locks listening on.
    private static let tap: Duration = .milliseconds(350)
    /// Longest dictation, so a forgotten lock does not listen all day.
    private static let longest: Duration = .seconds(300)

    private(set) var phase = Phase.idle
    /// The last few loudness readings, 0 to 1, oldest first.
    private(set) var levels = [Float](repeating: 0, count: DictationSession.barCount)
    /// True once words had to be copied because macOS does not let dotHear paste.
    private(set) var needsPasteAccess = false

    /// The skill this dictation is written with, picked from the app being typed in.
    private(set) var skill = Skill.plain
    /// The agent the words are with, while they are away being rewritten.
    private(set) var sentTo: String?
    /// Why the exact words were pasted although the skill rewrites.
    private(set) var plainBecause: String?
    /// The last dictation that was pasted or copied, for copying it again. Kept here in
    /// memory and nowhere else, so it is gone when dotHear quits.
    private(set) var last: LastDictation?

    private let meetings: MeetingSession
    private let library: Library
    private let skills: Skills
    /// True while the Skills screen is trying a skill: nothing is pasted then.
    private var isTest = false
    private let overlay = DictationOverlay()
    private var mic: MicCapture?
    private var samples: [Float] = []
    private var hearing: Task<Void, Never>?
    private var limit: Task<Void, Never>?
    private var leaving: Task<Void, Never>?
    private var pressedAt = ContinuousClock.now
    /// Esc is dotHear's only while a dictation is being heard.
    private var escape: HotKeys.Hold?
    private var transcriber: (words: [String], made: any Transcriber)?
    /// The speech model being set up while the person is still talking.
    private var warming: Task<Void, Never>?
    #if DEBUG
        private var writesTo: URL?
        /// `-dictateOnShortcut YES`: the audio file stands in for the microphone, and the
        /// real shortcut starts and ends the dictation.
        private var fed: [Float]?
    #endif

    init(meetings: MeetingSession, library: Library, skills: Skills) {
        self.meetings = meetings
        self.library = library
        self.skills = skills
        let shortcut = DictationShortcut.shared
        shortcut.pressed = { [weak self] in self?.pressed() }
        shortcut.released = { [weak self] in self?.released() }
        shortcut.abandoned = { [weak self] in self?.abandon() }
        shortcut.install()
    }

    /// The keys that start a dictation right now, as drawn on a key.
    var keys: String { DictationShortcut.shared.label }

    var canPaste: Bool { Paster.canPaste }

    // MARK: The shortcut

    private func pressed() {
        guard !isTest else { return }
        switch phase {
        case .listening(locked: true): finish()
        case .listening, .writing: break
        default: begin()
        }
    }

    private func released() {
        guard phase == .listening(locked: false) else { return }
        if ContinuousClock.now - pressedAt < Self.tap {
            phase = .listening(locked: true)
        } else {
            finish()
        }
    }

    /// A single key was joined by another, so the press was for typing.
    private func abandon() {
        guard phase == .listening(locked: false), !isTest else { return }
        discard()
        phase = .idle
        overlay.hide()
    }

    /// Esc: stops listening and pastes nothing.
    private func stop() {
        guard case .listening = phase, !isTest else { return }
        discard()
        show(.stopped, for: .seconds(2))
    }

    private func discard() {
        limit?.cancel()
        escape?.drop()
        escape = nil
        mic?.stop()
        mic = nil
        samples = []
    }

    // MARK: Listening

    private func begin() {
        leaving?.cancel()
        if !isFed, let reason = capture() {
            return show(.cannotListen(reason), for: .seconds(4))
        }
        // The pill never becomes the front app, so this is the app being typed in.
        let front = NSWorkspace.shared.frontmostApplication
        skill = skills.skill(appName: front?.localizedName, bundleID: front?.bundleIdentifier)
        plainBecause = nil
        pressedAt = .now
        phase = .listening(locked: false)
        // Setting the model up takes about half a second the first time. Doing it now
        // keeps that out of the wait after the key is let go, and costs nothing at rest.
        warming = Task { _ = await voice() }
        overlay.show(self)
        escape = HotKeys.shared.hold(key: kVK_Escape, modifiers: 0) { [weak self] in
            self?.stop()
        }
        limit = Task {
            try? await Task.sleep(for: Self.longest)
            if !Task.isCancelled { finish() }
        }
    }

    /// Starts the microphone.
    /// - Returns: Why it could not, in words for the person.
    private func capture() -> String? {
        if let reason = reasonNotToListen { return reason }
        let mic = MicCapture()
        guard let stream = try? mic.start() else { return "No microphone is connected" }
        self.mic = mic
        samples = []
        levels = [Float](repeating: 0, count: Self.barCount)
        hearing = Task {
            for await chunk in stream {
                samples.append(contentsOf: chunk)
                levels = Array(levels.dropFirst()) + [Dictation.level(of: chunk)]
            }
        }
        return nil
    }

    private var reasonNotToListen: String? {
        if !UserDefaults.standard.bool(forKey: FirstRunModel.doneKey) {
            return "Finish setting up dotHear first"
        }
        if AVCaptureDevice.authorizationStatus(for: .audio) != .authorized {
            return "The microphone is turned off for dotHear"
        }
        return meetings.hasModel ? nil : "The speech model is missing"
    }

    private func finish() {
        guard case .listening = phase else { return }
        limit?.cancel()
        escape?.drop()
        escape = nil
        phase = .writing
        mic?.stop()
        mic = nil
        Task {
            #if DEBUG
                if let fed { return await write(fed) }
            #endif
            // The stream ends once the microphone stops, so every sample is in.
            await hearing?.value
            await write(samples)
            samples = []
        }
    }

    private var isFed: Bool {
        #if DEBUG
            fed != nil
        #else
            false
        #endif
    }

    private func write(_ samples: [Float]) async {
        #if DEBUG
            let started = ContinuousClock.now
            defer {
                // How long the words took after the key was let go, beside the text file.
                if let writesTo {
                    let took = (ContinuousClock.now - started) / .milliseconds(1)
                    try? "\(Int(took)) ms for \(samples.count / 16_000) s of audio\n".write(
                        to: writesTo.appendingPathExtension("timing"), atomically: true,
                        encoding: .utf8)
                }
            }
        #endif
        guard let heard = await words(in: samples) else {
            return show(.cannotListen("The speech model is missing"), for: .seconds(4))
        }
        let said = Self.withoutFillers(heard)
        guard !said.isEmpty else { return show(.nothingHeard, for: .seconds(3)) }
        let text = await shaped(said)
        last = LastDictation(
            text: text, skill: skill.rewrites && plainBecause == nil ? skill.name : nil)
        #if DEBUG
            if let writesTo {
                try? text.write(to: writesTo, atomically: true, encoding: .utf8)
                return show(Paster.canPaste ? .pasted : .copied, for: .seconds(6))
            }
        #endif
        if Paster.deliver(text) {
            show(.pasted, for: plainBecause == nil ? .seconds(2) : .seconds(5))
        } else {
            needsPasteAccess = true
            show(.copied, for: .seconds(4))
        }
    }

    /// - Returns: What was said, or nil when the speech model is not there.
    private func words(in samples: [Float]) async -> String? {
        await warming?.value
        guard let voice = await voice() else { return nil }
        return await Dictation.text(
            from: samples, transcriber: voice.made, detector: voice.loaded.makeVoiceDetector())
    }

    /// The speech model and its transcriber, made once and again when the word list changes.
    private func voice() async -> (loaded: ModelStore.Loaded, made: any Transcriber)? {
        guard let loaded = try? await meetings.loadedModel() else { return nil }
        let words = library.words
        if transcriber?.words != words {
            transcriber = (words, await loaded.transcriber(knowing: words))
        }
        guard let made = transcriber?.made else { return nil }
        return (loaded, made)
    }

    /// The words the way the skill wants them. When the agent cannot be reached the exact
    /// words are kept: a dictation is never lost to a rewrite.
    /// What was said without uh and um, when Settings asks for that and the words are English.
    private static func withoutFillers(_ said: String) -> String {
        guard UserDefaults.standard.bool(forKey: Fillers.key), Fillers.isEnglish(said) else { return said }
        return Fillers.clean(said) ?? ""
    }

    private func shaped(_ said: String) async -> String {
        guard skill.rewrites else { return said }
        guard let rewriter = skills.rewriter else {
            plainBecause = skills.writerTrouble ?? "No writer is chosen for \(skill.name)"
            return said
        }
        let agent = rewriter.name
        // The pill says "On this Mac" unless the words really leave.
        sentTo = rewriter.sendsTo == nil ? nil : agent
        defer { sentTo = nil }
        do {
            return try await rewriter.rewrite(said, with: skill)
        } catch {
            plainBecause =
                switch (error as? Rewriter.Failed)?.reason {
                case .notSignedIn: "Not signed in to \(agent)"
                case .limitReached: "Usage limit reached on \(agent)"
                case .tookTooLong: "No answer from \(agent) in time"
                default: "\(agent) did not answer"
                }
            return said
        }
    }

    // MARK: Trying a skill

    /// Starts listening for the Skills screen. No pill, and nothing is pasted.
    /// - Returns: Why it could not, in words for the person.
    func startTest() -> String? {
        guard phase == .idle else { return "Finish the dictation first" }
        if let reason = capture() { return reason }
        isTest = true
        phase = .listening(locked: true)
        return nil
    }

    /// - Returns: What was said during the test.
    func endTest() async -> String? {
        guard isTest else { return nil }
        mic?.stop()
        mic = nil
        await hearing?.value
        let said = await words(in: samples).map(Self.withoutFillers)
        samples = []
        isTest = false
        phase = .idle
        return said
    }

    /// Leaves a result on the mark long enough to read, then takes the mark away.
    private func show(_ result: Phase, for time: Duration) {
        phase = result
        overlay.show(self)
        leaving?.cancel()
        leaving = Task {
            try? await Task.sleep(for: time)
            guard !Task.isCancelled else { return }
            phase = .idle
            overlay.hide()
        }
    }

    // MARK: Pasting

    /// Puts the last dictation on the clipboard and leaves it there.
    func copyLast() {
        guard let last else { return }
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(last.text, forType: .string)
    }

    func askToPaste() {
        Paster.askToPaste()
    }

    /// Called when the person comes back to dotHear, in case they allowed pasting.
    func lookAgain() {
        #if DEBUG
            // A block asked for at launch stays up so it can be looked at.
            if UserDefaults.standard.bool(forKey: "dictateNeedsAccess") { return }
        #endif
        if Paster.canPaste { needsPasteAccess = false }
        DictationShortcut.shared.lookAgain()
    }

    #if DEBUG
        /// `-dictate <audio file> -dictateOut <text file>` runs one dictation with nobody at
        /// the keyboard: the mark listens for a few seconds, then the file's words are
        /// written to the text file instead of being pasted into whatever app is in front.
        func rehearseIfAsked() {
            let defaults = UserDefaults.standard
            // `-dictateShow writing` holds the lamp in one state so it can be looked at:
            // listening, locked, writing, pasted, plain, copied, nothing, stopped or blocked.
            if let state = defaults.string(forKey: "dictateShow") {
                skill = skills.skill(appName: defaults.string(forKey: "dictateApp"), bundleID: nil)
                levels = [0.2, 0.55, 0.8, 0.4, 0.65, 0.25]
                switch state {
                case "listening": phase = .listening(locked: false)
                case "locked": phase = .listening(locked: true)
                case "writing": phase = .writing
                case "plain":
                    plainBecause = "No writer is chosen for Polish"
                    phase = .pasted
                case "copied": phase = .copied
                case "nothing": phase = .nothingHeard
                case "stopped": phase = .stopped
                case "blocked": phase = .cannotListen("The microphone is off for dotHear")
                default: phase = .pasted
                }
                overlay.show(self)
                return
            }
            guard let audio = defaults.string(forKey: "dictate"),
                let out = defaults.string(forKey: "dictateOut"),
                let heard = try? SpeechAudio.samples(fromFile: URL(fileURLWithPath: audio))
            else { return }
            writesTo = URL(fileURLWithPath: out)
            if defaults.bool(forKey: "dictateNeedsAccess") { needsPasteAccess = true }
            // `-dictateApp Slack` pretends that app is being typed in.
            skill = skills.skill(appName: defaults.string(forKey: "dictateApp"), bundleID: nil)
            if defaults.bool(forKey: "dictateOnShortcut") {
                fed = heard
                return
            }
            Task {
                try? await Task.sleep(for: .seconds(2))
                phase = .listening(locked: defaults.bool(forKey: "dictateLocked"))
                levels = [0.2, 0.55, 0.8, 0.4, 0.65, 0.25]
                overlay.show(self)
                try? await Task.sleep(for: .seconds(5))
                phase = .writing
                await write(heard)
            }
        }
    #endif
}
