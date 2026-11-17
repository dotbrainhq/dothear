import SwiftUI

/// Whatever is wrong right now, as plain gray blocks. Empty when nothing is.
/// The panel, the transcript window and the library all show the same ones.
struct ProblemBlocks: View {
    var roomy = false
    @Environment(MeetingSession.self) private var session
    @Environment(Library.self) private var library

    var body: some View {
        VStack(spacing: 8) { blocks }
    }

    @ViewBuilder private var blocks: some View {
        switch session.problem {
        case .microphoneOff:
            AlertBlock(
                icon: "mic", title: "The microphone is turned off for dotHear",
                text: "macOS is blocking it. Turn it on under Privacy and Security, Microphone.",
                roomy: roomy
            ) {
                Button("Open System Settings") { session.openMicrophoneSettings() }
                    .buttonStyle(LineButtonStyle())
            }
        case .modelMissing:
            AlertBlock(
                icon: "arrow.down.to.line", title: "The speech model is missing",
                text: "dotHear cannot write anything without it. Your meetings and skills are untouched.",
                roomy: roomy
            ) {
                Button("Download again, about \(FirstRunModel.totalMegabytes) MB") {
                    session.downloadModel()
                }
                .buttonStyle(InkButtonStyle(big: false))
            }
        case .modelDownloading(let reached):
            AlertBlock(
                icon: "arrow.down.to.line", title: "Downloading the speech model",
                text: "\(Int(reached * 100)) percent done. You can start a meeting when it finishes.",
                roomy: roomy
            ) {}
        case .couldNotStart:
            AlertBlock(
                icon: "mic", title: "dotHear could not start listening",
                text: "Nothing was recorded. Check that a microphone is connected, then start again.",
                roomy: roomy
            ) {}
        case .notSaved:
            AlertBlock(
                icon: "folder", title: "The meeting could not be saved",
                text:
                    "dotHear cannot write to \(library.store.folder.shortPath). The meeting is kept here until you quit, so pick a folder now.",
                roomy: roomy
            ) {
                Button("Choose another folder") { session.saveSomewhereElse() }
                    .buttonStyle(InkButtonStyle(big: false))
            }
        case nil:
            EmptyView()
        }
        if session.isListening, !session.hearsThem {
            AlertBlock(
                icon: "waveform", title: "Only hearing you",
                text: "System audio is not allowed, so the other people are not being written down.",
                roomy: roomy
            ) {
                Button("Allow system audio") { session.allowSystemAudio() }
                    .buttonStyle(LineButtonStyle())
            }
        }
    }
}

extension MeetingSession {
    var showsProblem: Bool {
        problem != nil || (isListening && !hearsThem)
    }

    /// False while something has to be fixed before a meeting can start.
    var canStart: Bool {
        guard phase == .idle else { return false }
        switch problem {
        case .microphoneOff, .modelMissing, .modelDownloading: return false
        case .couldNotStart, .notSaved, nil: return true
        }
    }
}
