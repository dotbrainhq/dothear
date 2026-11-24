import DotHearCore
import SwiftUI

/// The panel under the menu bar item: start, stop, and the last few meetings.
struct PanelView: View {
    @Environment(MeetingSession.self) private var session
    @Environment(Library.self) private var library
    @Environment(DictationSession.self) private var dictation
    @Environment(Updates.self) private var updates
    @Environment(EventNotes.self) private var notes
    @Environment(\.openWindow) private var openWindow
    @AppStorage(FirstRunModel.doneKey) private var isSetUp = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Sign(state: session.sign)
                Spacer()
            }
            .padding(.horizontal, Tokens.pad)
            .padding(.top, 12)
            .padding(.bottom, 10)

            VStack(alignment: .leading, spacing: 10) {
                if !isSetUp {
                    setUpFirst
                } else if let meeting = session.meeting {
                    listening(meeting)
                } else {
                    notListening
                }
            }
            .padding(.horizontal, Tokens.pad)
            .padding(.bottom, 12)

            if isSetUp {
                Divider().overlay(Tokens.line)
                dictating
            }

            if isSetUp, session.meeting == nil {
                Divider().overlay(Tokens.line)
                recent
            }

            Divider().overlay(Tokens.line)
            HStack(spacing: 4) {
                Stay()
                Spacer()
                Button("Open library") { open("main") }
                    .buttonStyle(QuietButtonStyle())
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .buttonStyle(QuietButtonStyle())
                    .keyboardShortcut("q")
            }
            .padding(.leading, Tokens.pad)
            .padding(.trailing, 4)
            .padding(.vertical, 9)
            .background(Tokens.shell)
        }
        .frame(width: Tokens.panelWidth)
        .background(Tokens.ground)
        .focusEffectDisabled()
        .onAppear {
            session.lookAgain()
            notes.look()
        }
    }

    // MARK: States

    @ViewBuilder private var setUpFirst: some View {
        Text("Finish setting up dotHear, then meetings start from here.")
            .font(Tokens.small)
            .foregroundStyle(Tokens.ink2)
            .fixedSize(horizontal: false, vertical: true)
        Button("Finish setting up") { open("main") }
            .buttonStyle(InkButtonStyle(wide: true))
    }

    @ViewBuilder private var notListening: some View {
        if session.showsProblem { ProblemBlocks() }
        Button {
            session.start()
        } label: {
            Labeled("Start meeting", icon: "mic.fill")
        }
        .buttonStyle(InkButtonStyle(wide: true))
        .disabled(!session.canStart)

        HStack(spacing: 10) {
            Text(
                session.outcome == .nothingHeard
                    ? "Nothing was said, so nothing was saved"
                    : "Records your mic and the Mac's sound"
            )
            .font(Tokens.small)
            .foregroundStyle(Tokens.ink2)
            Spacer()
            Kbd("⌃⌥M")
        }

        if let event = notes.offered, session.canStart {
            // The event going on, or about to: one Start, and the meeting takes its name.
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Tokens.ink)
                    .accessibilityHidden(true)
                Text(notes.offeredLine)
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Start") { notes.start(event) }
                    .buttonStyle(LineButtonStyle())
                    .accessibilityLabel("Start meeting")
            }
            .padding(EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 8))
            .background(Tokens.accentSoft, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Tokens.line, lineWidth: 1))
        } else if let app = session.callApp, session.canStart {
            HStack(spacing: 8) {
                Image(systemName: "waveform")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Tokens.ink)
                    .accessibilityHidden(true)
                Text("\(app) is using the microphone")
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Start") { session.start() }
                    .buttonStyle(LineButtonStyle())
                    .accessibilityLabel("Start meeting")
            }
            .padding(EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 8))
            .background(Tokens.accentSoft, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Tokens.line, lineWidth: 1))
        }

        if let ready = updates.ready {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.to.line")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Tokens.ink)
                    .accessibilityHidden(true)
                Text("dotHear \(ready) is ready")
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Install") { updates.install() }
                    .buttonStyle(LineButtonStyle())
                    .accessibilityLabel("Install and reopen")
            }
            .padding(EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 8))
            .background(Tokens.accentSoft, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Tokens.line, lineWidth: 1))
        }
    }

    @ViewBuilder private func listening(_ meeting: Meeting) -> some View {
        Text(meeting.source.map { "\(meeting.title), from \($0)" } ?? meeting.title)
            .font(Tokens.small)
            .foregroundStyle(Tokens.ink2)
            .lineLimit(1)

        if session.showsProblem { ProblemBlocks() }

        let last = meeting.lines.suffix(2)
        if !last.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(last) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Who(line).frame(width: line.name == nil ? 38 : 96, alignment: .leading)
                        Text(line.text)
                            .font(.system(size: 12.5))
                            .foregroundStyle(line.isFinal ? Tokens.ink : Tokens.ink3)
                            .lineLimit(3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(10)
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Tokens.line, lineWidth: 1))
        }

        HStack(spacing: 8) {
            Button("Open transcript") {
                library.showsLive = true
                open("main")
            }
                .buttonStyle(LineButtonStyle(wide: true))
            Button {
                session.markMoment()
            } label: {
                Labeled("Mark moment", icon: "flag")
            }
            .buttonStyle(LineButtonStyle(wide: true))
            .disabled(meeting.lines.isEmpty || !session.isListening)
        }

        Button {
            session.stop()
        } label: {
            Labeled("Stop and save", icon: "stop.fill")
        }
        .buttonStyle(InkButtonStyle(wide: true))
        .disabled(!session.isListening)
        .padding(.top, 6)
    }

    private var dictating: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Dictation")
                .font(Tokens.sectionTitle)
                .foregroundStyle(Tokens.ink2)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 5) {
                Text("Hold")
                Kbd(DictationShortcut.shared.label)
                Text("in any app and speak")
                Spacer(minLength: 0)
            }
            .font(Tokens.small)
            .foregroundStyle(Tokens.ink2)
            HStack(spacing: 6) {
                Text("Written with").font(Tokens.small).foregroundStyle(Tokens.ink2)
                EverywhereSkillPicker()
                Spacer(minLength: 0)
            }
            if dictation.needsPasteAccess { PasteAccessBlock().padding(.top, 4) }
            if let last = dictation.last { LastDictationLine(last: last) }
        }
        .padding(.horizontal, Tokens.pad)
        .padding(.vertical, 10)
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Recent meetings")
                .font(Tokens.sectionTitle)
                .foregroundStyle(Tokens.ink2)
                .accessibilityAddTraits(.isHeader)
            if library.meetings.isEmpty {
                VStack(spacing: 3) {
                    Text("No meetings yet")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Tokens.ink)
                    Text("Start one here, or join a call and dotHear will offer to listen.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Tokens.ink2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
                .padding(.bottom, 2)
            } else {
                VStack(spacing: 0) {
                    ForEach(library.meetings.prefix(3)) { saved in
                        Button {
                            library.query = ""
                            library.open(saved.url)
                            open("main")
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(saved.meeting.listedTitle)
                                    .foregroundStyle(Tokens.ink)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text(saved.meeting.listed)
                                    .font(Tokens.small)
                                    .monospacedDigit()
                                    .foregroundStyle(Tokens.ink2)
                            }
                        }
                        .buttonStyle(RowButtonStyle())
                    }
                }
                .padding(.horizontal, -6)
            }
        }
        .padding(EdgeInsets(top: 10, leading: Tokens.pad, bottom: 12, trailing: Tokens.pad))
    }

    private func open(_ window: String) {
        openWindow(id: window)
        NSApplication.shared.activate()
    }
}

/// The last dictation in the panel: the start of the words, when they were said, and Copy.
private struct LastDictationLine: View {
    let last: LastDictation
    @Environment(DictationSession.self) private var dictation
    @State private var copied: Task<Void, Never>?

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(last.text)
                    .font(.system(size: 13))
                    .foregroundStyle(Tokens.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                TimelineView(.periodic(from: .now, by: 30)) { moment in
                    Text(last.caption(now: moment.date))
                        .font(Tokens.small)
                        .foregroundStyle(Tokens.ink2)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(copied == nil ? "Copy" : "Copied") { copy() }
                .buttonStyle(LineButtonStyle())
                .frame(minWidth: 64, alignment: .trailing)
                .disabled(copied != nil)
                .accessibilityLabel(copied == nil ? "Copy the last dictation" : "Copied")
        }
        .padding(.top, 10)
        .overlay(alignment: .top) { Rectangle().fill(Tokens.lineSoft).frame(height: 1) }
        .padding(.top, 4)
        // A new dictation gets its Copy button back at once.
        .onChange(of: last) { clear() }
        .onDisappear { clear() }
    }

    private func copy() {
        dictation.copyLast()
        copied = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copied = nil }
        }
    }

    private func clear() {
        copied?.cancel()
        copied = nil
    }
}
