import AVFoundation
import AppKit
import DotHearCore
import SwiftUI

/// Drives the first run: asks macOS for the two permissions, fetches the model, and runs the
/// listening core for "Say something".
@Observable
final class FirstRunModel {
    enum Download: Equatable {
        case idle
        case downloading(fraction: Double)
        case paused(fraction: Double)
        /// The files are here and the Mac is getting them ready. No steady pace, so no number.
        case preparing
        case ready
        case failed
    }

    static let doneKey = "firstRunDone"

    private(set) var run: FirstRun
    private(set) var download = Download.idle
    private(set) var lines: [TranscriptLine] = []
    private(set) var isListening = false
    private(set) var listenedSeconds = 0
    private(set) var isSamplePlaying = false
    private(set) var isAsking = false

    private let store = ModelStore()
    private var loaded: ModelStore.Loaded?
    private var downloadTask: Task<Void, Never>?
    private var listenTask: Task<Void, Never>?
    private let mic = MicCapture()
    private let tap = SystemTap()
    private let voice = AVSpeechSynthesizer()
    private var isPreview = false

    init() {
        run = FirstRun(microphone: Self.microphoneAccess, systemAudio: Self.systemAudioAccess)
    }

    #if DEBUG
        /// Debug builds: shows one screen as it looks part way, without asking macOS for
        /// anything, downloading or listening. A Mac that already allowed both permissions
        /// never reaches those screens otherwise.
        init(showing step: FirstRun.Step, refused: Bool) {
            var run = FirstRun()
            if step != .welcome { run.begin() }
            if step.rawValue > FirstRun.Step.microphone.rawValue { run.answer(.allowed) }
            if step.rawValue > FirstRun.Step.systemAudio.rawValue { run.answer(.allowed) }
            if step == .tryIt {
                run.modelBecameReady()
                run.continueFromModel()
            }
            if refused { run.answer(.refused) }
            self.run = run
            isPreview = true
            if step == .speechModel { download = .downloading(fraction: 0.43) }
        }
    #endif

    // MARK: Steps

    func begin() {
        run.begin()
        stepChanged()
    }

    /// Shows the macOS question for the permission on screen.
    func allow() {
        guard !isAsking else { return }
        guard !isPreview else { return run.answer(.allowed) }
        isAsking = true
        Task {
            switch run.step {
            case .microphone:
                let allowed = await AVCaptureDevice.requestAccess(for: .audio)
                run.answer(allowed ? .allowed : .refused)
            case .systemAudio:
                // With no way to ask ahead of time, macOS asks when listening starts.
                let allowed = await SystemAudioAccess.request() ?? true
                run.answer(allowed ? .allowed : .refused)
            default: break
            }
            isAsking = false
            NSApplication.shared.activate()
            stepChanged()
        }
    }

    func notNow() {
        run.answer(.later)
        stepChanged()
    }

    func openSystemSettings() {
        let pane = run.step == .microphone ? "Privacy_Microphone" : "Privacy_AudioCapture"
        let address = "x-apple.systempreferences:com.apple.preference.security?\(pane)"
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }

    /// Called when the person comes back to dotHear, in case they changed a refused
    /// permission in System Settings.
    func lookAgain() {
        guard !isPreview else { return }
        switch run.step {
        case .microphone where run.microphone == .refused && Self.microphoneAccess == .allowed,
            .systemAudio where run.systemAudio == .refused && Self.systemAudioAccess == .allowed:
            run.answer(.allowed)
            stepChanged()
        default: break
        }
    }

    func continueFromModel() {
        run.continueFromModel()
        stepChanged()
    }

    func finish() {
        stopEverything()
        run.finish()
        if !isPreview { UserDefaults.standard.set(true, forKey: Self.doneKey) }
    }

    /// The window was closed part way. Setup comes back when it opens again.
    func stopEverything() {
        downloadTask?.cancel()
        voice.stopSpeaking(at: .immediate)
        mic.stop()
        tap.stop()
    }

    private func stepChanged() {
        guard !isPreview else { return }
        if run.step == .speechModel, download == .idle { startDownload() }
        if run.step == .tryIt { startListening() }
    }

    // MARK: The one download

    var downloadedMegabytes: Int {
        switch download {
        case .downloading(let fraction), .paused(let fraction):
            Int(fraction * Double(Self.totalMegabytes))
        case .preparing, .ready: Self.totalMegabytes
        case .idle, .failed: 0
        }
    }

    static var totalMegabytes: Int { ModelStore.approximateDownloadBytes / 1_000_000 }

    func pauseDownload() {
        guard case .downloading(let fraction) = download else { return }
        download = .paused(fraction: fraction)
        downloadTask?.cancel()
    }

    func startDownload() {
        let fraction: Double =
            if case .paused(let reached) = download { reached } else { 0 }
        let earlier = downloadTask
        download = store.isDownloaded ? .preparing : .downloading(fraction: fraction)
        downloadTask = Task {
            // A paused download may still be letting go of its files.
            await earlier?.value
            do {
                if !store.isDownloaded {
                    try await store.download { progress in
                        Task { @MainActor in self.note(progress) }
                    }
                }
                try Task.checkCancellation()
                download = .preparing
                loaded = try await store.load()
                download = .ready
                run.modelBecameReady()
            } catch {
                if case .paused = download { return }
                download = .failed
            }
        }
    }

    private func note(_ progress: ModelStore.Progress) {
        guard case .downloading(let reached) = download, !progress.isPreparing else { return }
        download = .downloading(fraction: max(reached, progress.fraction))
    }

    // MARK: Say something

    var elapsed: String {
        "\(listenedSeconds / 60):" + String(format: "%02d", listenedSeconds % 60)
    }

    func playSample() {
        guard !isSamplePlaying else { return }
        isSamplePlaying = true
        voice.speak(AVSpeechUtterance(string: "Hello. This is the sample voice."))
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            while voice.isSpeaking { try? await Task.sleep(for: .milliseconds(200)) }
            // The room is still ringing for a moment after the voice stops.
            try? await Task.sleep(for: .milliseconds(400))
            isSamplePlaying = false
        }
    }

    private func startListening() {
        guard listenTask == nil, let loaded, run.canHearMe || run.canHearThem else { return }
        listenTask = Task {
            let listener = Listener(
                transcriber: loaded.transcriber, cutterSettings: loaded.cutterSettings
            ) { loaded.makeVoiceDetector() }
            do {
                let me = run.canHearMe ? withoutSampleVoice(try mic.start()) : Self.silence
                let them = run.canHearThem ? try tap.start() : Self.silence
                isListening = true
                let clock = Task {
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(1))
                        listenedSeconds += 1
                    }
                }
                for await line in listener.lines(me: me, them: them) {
                    if let index = lines.lastIndex(where: { $0.id == line.id }) {
                        lines[index] = line
                    } else {
                        lines.append(line)
                    }
                }
                clock.cancel()
            } catch {
                mic.stop()
                tap.stop()
            }
            isListening = false
            listenTask = nil
        }
    }

    /// On speakers the microphone hears the sample voice too, which would repeat it as a
    /// Me line. The microphone is left out while the sample plays.
    private func withoutSampleVoice(_ source: AsyncStream<[Float]>) -> AsyncStream<[Float]> {
        let (stream, sink) = AsyncStream<[Float]>.makeStream()
        Task {
            for await chunk in source where !isSamplePlaying { sink.yield(chunk) }
            sink.finish()
        }
        return stream
    }

    private static var silence: AsyncStream<[Float]> { AsyncStream { $0.finish() } }

    // MARK: What macOS says now

    private static var microphoneAccess: FirstRun.Access {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: .allowed
        case .denied, .restricted: .refused
        default: .notAsked
        }
    }

    private static var systemAudioAccess: FirstRun.Access {
        switch SystemAudioAccess.status {
        case .allowed: .allowed
        case .refused: .refused
        case .notAsked, .unknown: .notAsked
        }
    }
}
