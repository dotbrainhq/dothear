#if DEBUG
    import AVFoundation
    import DotHearCore
    import SwiftUI

    /// Debug builds only: runs the listening core and shows the lines it hears.
    @Observable
    final class ListeningCheck {
        private(set) var lines: [TranscriptLine] = []
        private(set) var status = "Not listening"
        private(set) var isListening = false
        var removeEcho = false

        private let mic = MicCapture()
        private let tap = SystemTap()
        private var task: Task<Void, Never>?

        func start() {
            guard task == nil else { return }
            isListening = true
            task = Task {
                do {
                    try await listen()
                } catch {
                    status = "Stopped: \(error)"
                }
                mic.stop()
                tap.stop()
                isListening = false
                task = nil
            }
        }

        func stop() {
            // Ending the two inputs lets the last line finish before the stream closes.
            mic.stop()
            tap.stop()
        }

        private func listen() async throws {
            guard await AVCaptureDevice.requestAccess(for: .audio) else {
                status = "Microphone refused. Allow it in System Settings, Privacy, Microphone."
                return
            }
            status = "Loading the speech model"
            let loaded = try await ModelStore().load { [weak self] progress in
                Task { @MainActor in
                    self?.status =
                        progress.isPreparing
                        ? "Preparing the speech model"
                        : "Downloading the speech model, \(Int(progress.fraction * 100))%"
                }
            }
            let listener = Listener(
                transcriber: loaded.transcriber, cutterSettings: loaded.cutterSettings
            ) { loaded.makeVoiceDetector() }
            let me = try mic.start(voiceProcessing: removeEcho)
            let them = try tap.start()
            status = "Listening"
            for await line in listener.lines(me: me, them: them) {
                if let index = lines.lastIndex(where: { $0.id == line.id }) {
                    lines[index] = line
                } else {
                    lines.append(line)
                }
            }
            status = "Not listening"
        }
    }

    struct ListeningCheckView: View {
        @State private var check = ListeningCheck()

        var body: some View {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Sign(state: check.isListening ? .listening(elapsed: "") : .notListening)
                    Text(check.status)
                        .font(Tokens.small)
                        .foregroundStyle(Tokens.ink2)
                        .lineLimit(1)
                    Spacer()
                    Toggle("Remove echo", isOn: $check.removeEcho)
                        .toggleStyle(.checkbox)
                        .disabled(check.isListening)
                    Button(check.isListening ? "Stop" : "Start") {
                        if check.isListening { check.stop() } else { check.start() }
                    }
                    .keyboardShortcut(.defaultAction)
                }
                .padding(Tokens.pad)

                Divider().overlay(Tokens.line)

                ScrollViewReader { proxy in
                    List(check.lines) { line in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(line.timestamp)
                                .font(Tokens.small.monospacedDigit())
                                .foregroundStyle(Tokens.ink3)
                                .frame(width: 44, alignment: .trailing)
                            Text(line.speaker.rawValue)
                                .font(Tokens.label)
                                .foregroundStyle(Tokens.ink)
                                .frame(width: 40, alignment: .leading)
                            Text(line.text)
                                .font(Tokens.body)
                                .foregroundStyle(line.isFinal ? Tokens.ink : Tokens.ink3)
                                .textSelection(.enabled)
                        }
                        .id(line.id)
                        .listRowSeparator(.hidden)
                    }
                    .listStyle(.plain)
                    .onChange(of: check.lines.last) { _, last in
                        if let last { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
            .frame(minWidth: 520, minHeight: 360)
            .background(Tokens.ground)
        }
    }
#endif
