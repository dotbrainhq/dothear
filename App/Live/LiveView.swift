import DotHearCore
import SwiftUI

/// The meeting as it is being said, shown on the right of the main window.
struct LiveView: View {
    @Environment(MeetingSession.self) private var session
    @State private var query = ""
    @State private var nextMatch = 0

    var body: some View {
        VStack(spacing: 0) {
            bar
            Divider().overlay(Tokens.line)
            if let meeting = session.meeting {
                if meeting.lines.isEmpty {
                    resting(
                        "Listening",
                        "Words appear here as they are said. Your microphone is Me. Everything the Mac plays is Them."
                    ) {}
                } else {
                    TranscriptScroll(
                        lines: meeting.lines, marked: meeting.marked, query: query,
                        nextMatch: nextMatch, follows: true
                    ) { session.setMarked($0, line: $1) }
                }
                Divider().overlay(Tokens.line)
                foot(meeting)
            } else {
                idle
            }
        }
        .background(Tokens.ground)
        .focusEffectDisabled()
    }

    private var bar: some View {
        HStack(spacing: 10) {
            Sign(state: session.sign)
            Text(session.meeting?.title ?? "Transcript")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Tokens.ink)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let meeting = session.meeting, !meeting.lines.isEmpty {
                SearchField(
                    prompt: "Search this transcript", text: $query,
                    count: query.trimmingCharacters(in: .whitespaces).isEmpty
                        ? nil : "\(meeting.lines(matching: query).count) found"
                ) { nextMatch += 1 }
                .frame(width: 230)
                CopyButton(words: "Copy all") { Meeting.plainText(meeting.lines) }
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 14)
        .frame(height: 50)
    }

    private func foot(_ meeting: Meeting) -> some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            Button {
                session.markMoment()
            } label: {
                HStack(spacing: 8) {
                    Labeled("Mark moment", icon: "flag")
                    Kbd("⌃⌥K")
                }
            }
            .buttonStyle(LineButtonStyle())
            .disabled(meeting.lines.isEmpty || !session.isListening)
            CopyButton(words: "Copy last 2 minutes", icon: nil) {
                Meeting.plainText(meeting.lines(inLast: 120, before: session.elapsed))
            }
            .disabled(meeting.lines.isEmpty)
            Button {
                session.stop()
            } label: {
                Labeled("Stop and save", icon: "stop.fill")
            }
            .buttonStyle(InkButtonStyle(big: false))
            .disabled(!session.isListening)
            .padding(.leading, 10)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Tokens.shell)
    }

    @ViewBuilder private var idle: some View {
        switch session.outcome {
        case .nothingHeard:
            resting("Nothing was said", "So there was nothing to save.") { startButton(ink: true) }
        case .saved, nil:
            if session.phase == .starting {
                // No button here: the meeting is already on its way.
                resting("Getting ready", "Listening starts in a moment.") {}
            } else {
                resting(
                    "Not listening", "Start a meeting and the words appear here as they are said."
                ) { startButton(ink: true) }
            }
        }
    }

    @ViewBuilder private func startButton(ink: Bool) -> some View {
        let button = Button {
            session.start()
        } label: {
            Labeled("Start meeting", icon: "mic.fill")
        }
        .disabled(!session.canStart)
        if ink {
            button.buttonStyle(InkButtonStyle())
        } else {
            button.buttonStyle(LineButtonStyle(big: true))
        }
    }

    private func resting<Actions: View>(
        _ title: String, _ text: String, @ViewBuilder actions: () -> Actions
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 24, weight: .bold))
                .tracking(-0.4)
                .foregroundStyle(Tokens.ink)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(.system(size: 15))
                .lineSpacing(3)
                .foregroundStyle(Tokens.ink2)
                .frame(maxWidth: 440, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) { actions() }.padding(.top, 8)
        }
        .padding(36)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
