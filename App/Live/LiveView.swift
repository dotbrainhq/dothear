import DotHearCore
import SwiftUI

/// The meeting as it is being said: a page of the main window.
struct LiveView: View {
    @Environment(MeetingSession.self) private var session
    @State private var query = ""
    @State private var nextMatch = 0

    var body: some View {
        VStack(spacing: 0) {
            if let meeting = session.meeting {
                head(meeting)
                PageRule()
                if meeting.lines.isEmpty {
                    resting(
                        "Listening",
                        "Words appear here as they are said. Your microphone is Me. Everything the Mac plays is Them."
                    )
                } else {
                    TranscriptScroll(
                        lines: meeting.lines, marked: meeting.marked, query: query,
                        nextMatch: nextMatch, follows: true, invited: meeting.invitedUnheard,
                        setMarked: { session.setMarked($0, line: $1) },
                        setName: { session.setName($0, line: $1, andUnnamed: $2) }
                    )
                }
            } else {
                idle
            }
        }
        .background(Tokens.ground)
        .focusEffectDisabled()
    }

    /// The same shape as a saved meeting's page: the title, when and where from, then
    /// what can be done with the words. Stopping is in the sidebar.
    private func head(_ meeting: Meeting) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(meeting.title)
                .font(.system(size: 22, weight: .semibold))
                .tracking(-0.3)
                .foregroundStyle(Tokens.ink)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 6) {
                Text("Started \(meeting.started.formatted(date: .omitted, time: .shortened))")
                if let source = meeting.source {
                    Text("·").accessibilityHidden(true)
                    Text("From \(source)")
                }
            }
            .font(Tokens.small)
            .monospacedDigit()
            .foregroundStyle(Tokens.ink2)
            .padding(.top, 3)
            GuestLine(names: meeting.attendees).padding(.top, 4)
            HStack(spacing: 8) {
                SearchField(
                    prompt: "Search this transcript", text: $query,
                    count: query.trimmingCharacters(in: .whitespaces).isEmpty
                        ? nil : "\(meeting.lines(matching: query).count) found"
                ) { nextMatch += 1 }
                .frame(minWidth: 150, maxWidth: 240)
                .disabled(meeting.lines.isEmpty)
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
                CopyButton(words: "Copy all") { Meeting.plainText(meeting.lines) }
                    .disabled(meeting.lines.isEmpty)
            }
            .padding(.top, 16)
        }
        .padding(EdgeInsets(top: 26, leading: Tokens.pageSide, bottom: 14, trailing: Tokens.pageSide))
    }

    @ViewBuilder private var idle: some View {
        switch session.outcome {
        case .nothingHeard:
            resting("Nothing was said", "So there was nothing to save.")
        case .saved, nil:
            if session.phase == .starting {
                resting("Getting ready", "Listening starts in a moment.")
            } else {
                resting("Not listening", "Start a meeting and the words appear here as they are said.")
            }
        }
    }

    private func resting(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .tracking(-0.2)
                .foregroundStyle(Tokens.ink)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(.system(size: 13))
                .lineSpacing(3)
                .foregroundStyle(Tokens.ink2)
                .frame(maxWidth: 440, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(EdgeInsets(top: 26, leading: Tokens.pageSide, bottom: 28, trailing: Tokens.pageSide))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
