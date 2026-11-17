import DotHearCore
import SwiftUI

/// The first run window: the drawing on a dark stage, one step at a time beside it.
struct FirstRunView: View {
    let model: FirstRunModel

    var body: some View {
        HStack(spacing: 0) {
            SignalPicture(look: .init(model.run, isListening: model.isListening))
                .padding(18)
                .frame(width: 372)
                .frame(maxHeight: .infinity)
                .background(Tokens.stage)

            VStack(alignment: .leading, spacing: 0) {
                header
                Spacer(minLength: 26)
                content
                Spacer(minLength: 26)
                footer
            }
            .padding(EdgeInsets(top: 26, leading: 36, bottom: 24, trailing: 36))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Tokens.ground)
        }
        // The window adds its 32 pt title bar on top; the panes run under it.
        .ignoresSafeArea()
        .frame(width: 900, height: 528)
        .onDisappear { model.stopEverything() }
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in model.lookAgain() }
    }

    // MARK: Top

    @ViewBuilder private var header: some View {
        if model.run.step == .welcome {
            HStack(spacing: 7) {
                Mark().fill(Tokens.ink).frame(width: 16, height: 16).accessibilityHidden(true)
                Text("dotHear").font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(Tokens.ink)
        } else {
            HStack(alignment: .top, spacing: 6) {
                stepLabel("Microphone", .microphone)
                stepLabel("System audio", .systemAudio)
                stepLabel("Speech model", .speechModel)
                stepLabel("Try it", .tryIt)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Setup steps")
        }
    }

    private func stepLabel(_ name: String, _ step: FirstRun.Step) -> some View {
        let mark = model.run.mark(for: step)
        let said: String =
            switch mark {
            case .done: "done"
            case .skipped: "skipped"
            case .current: "current step"
            case .upcoming: "not started"
            }
        return VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(mark == .upcoming ? Tokens.line : Tokens.ink).frame(height: 3)
            HStack(spacing: 4) {
                if mark == .done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Tokens.ok)
                }
                Text(name)
                    .font(.system(size: 11.5, weight: mark == .current ? .semibold : .medium))
                    .foregroundStyle(
                        mark == .current ? Tokens.ink : mark == .upcoming ? Tokens.ink3 : Tokens.ink2
                    )
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(said)")
    }

    // MARK: Middle

    @ViewBuilder private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch model.run.step {
            case .welcome: welcome
            case .microphone:
                permission(
                    title: "Let dotHear hear you",
                    lede: "This is how it writes down what you say. Your voice is turned into text on this Mac.",
                    question: "\u{201C}dotHear\u{201D} would like to access the microphone.",
                    reason: usageText("NSMicrophoneUsageDescription"),
                    access: model.run.microphone,
                    place: "Microphone")
            case .systemAudio:
                permission(
                    title: "Let dotHear hear the call",
                    lede: "This is how it writes down what other people say. It works with any app, and there is no driver to install.",
                    question: "\u{201C}dotHear\u{201D} would like to record this Mac\u{2019}s audio.",
                    reason: usageText("NSAudioCaptureUsageDescription"),
                    access: model.run.systemAudio,
                    place: "Screen & System Audio Recording")
            case .speechModel: speechModel
            case .tryIt: tryIt
            }
        }
    }

    private var welcome: some View {
        Group {
            heading("It hears the meeting. It writes it down. It stays here.")
            lede("dotHear turns what you say and what you hear into text, on this Mac. You also get dictation in any app.")
            VStack(alignment: .leading, spacing: 7) {
                fact("No account and no sign in")
                fact("Works with Zoom, Meet, Slack and anything else that plays sound")
                fact("Nothing is uploaded. Works with the internet off.")
            }
            .padding(.top, 20)
        }
    }

    private func fact(_ words: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Tokens.ok)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(words).font(.system(size: 13.5)).foregroundStyle(Tokens.ink)
        }
    }

    @ViewBuilder
    private func permission(
        title: String, lede words: String, question: String, reason: String,
        access: FirstRun.Access, place: String
    ) -> some View {
        heading(title)
        lede(words)
        if access == .refused {
            VStack(alignment: .leading, spacing: 5) {
                Text("macOS has this turned off for dotHear")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Tokens.ink)
                Text("Turn dotHear on in System Settings, under Privacy & Security, \(place). dotHear carries on when you come back.")
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: 360, alignment: .leading)
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Tokens.line, lineWidth: 1))
            .padding(.top, 20)
        } else {
            // A drawing of the question macOS asks, so nobody is surprised by it.
            VStack(spacing: 0) {
                Text(question)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Tokens.ink)
                Text(reason)
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink2)
                    .padding(.top, 5)
                HStack(spacing: 8) {
                    Text("Don\u{2019}t Allow")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Tokens.ink)
                        .frame(maxWidth: .infinity, minHeight: 26)
                        .background(Tokens.shell, in: RoundedRectangle(cornerRadius: 7))
                    Text("Allow")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Tokens.ground)
                        .frame(maxWidth: .infinity, minHeight: 26)
                        .background(Tokens.ink, in: RoundedRectangle(cornerRadius: 7))
                }
                .padding(.top, 12)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(EdgeInsets(top: 16, leading: 16, bottom: 14, trailing: 16))
            .frame(width: 268)
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Tokens.line, lineWidth: 1))
            .shadow(color: .black.opacity(0.12), radius: 10, y: 8)
            .padding(.top, 20)
            .accessibilityHidden(true)
            caption("macOS asks this once. Choose Allow.")
        }
    }

    private var speechModel: some View {
        Group {
            heading("Getting the part that turns sound into text")
            lede("It downloads once and lives on this Mac. After this, dotHear never needs the internet.")
            VStack(spacing: 9) {
                HStack {
                    Text("Speech model")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Tokens.ink)
                    Spacer()
                    Text(downloadWords)
                        .font(.system(size: 12.5).monospacedDigit())
                        .foregroundStyle(Tokens.ink2)
                }
                GeometryReader { bar in
                    Capsule().fill(Tokens.lineSoft)
                    Capsule().fill(Tokens.ink).frame(width: bar.size.width * downloadFraction)
                }
                .frame(height: 6)
                .accessibilityElement()
                .accessibilityLabel("Download progress")
                .accessibilityValue(downloadWords)
                HStack {
                    Text("English and 24 other European languages")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Tokens.ink2)
                    Spacer()
                    switch model.download {
                    case .downloading:
                        Button("Pause") { model.pauseDownload() }.buttonStyle(LineButtonStyle())
                    case .paused:
                        Button("Resume") { model.startDownload() }.buttonStyle(LineButtonStyle())
                    case .failed:
                        Button("Try again") { model.startDownload() }.buttonStyle(LineButtonStyle())
                    default:
                        Color.clear.frame(width: 1, height: Tokens.controlHeight)
                    }
                }
            }
            .padding(14)
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Tokens.line, lineWidth: 1))
            .padding(.top, 20)
            caption(
                model.download == .failed
                    ? "The download stopped. Check the internet connection, then try again. It carries on from where it stopped."
                    : "dotHear downloads nothing else unless you ask it to. You can see it later in Settings, under connections."
            )
        }
    }

    private var downloadWords: String {
        let total = FirstRunModel.totalMegabytes
        return switch model.download {
        case .idle: "About \(total) MB"
        case .downloading: "\(model.downloadedMegabytes) of \(total) MB"
        case .paused: "Paused at \(model.downloadedMegabytes) of \(total) MB"
        case .preparing: "Getting it ready on this Mac"
        case .ready: "Ready"
        case .failed: "Stopped"
        }
    }

    private var downloadFraction: Double {
        Double(model.downloadedMegabytes) / Double(FirstRunModel.totalMegabytes)
    }

    private var tryIt: some View {
        Group {
            heading("Say something")
            lede(tryWords)
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Sign(state: model.isListening ? .listening(elapsed: model.elapsed) : .notListening)
                    if model.run.canHearThem {
                        Button {
                            model.playSample()
                        } label: {
                            Label("Play sample voice", systemImage: "waveform")
                        }
                        .buttonStyle(LineButtonStyle())
                        .disabled(model.isSamplePlaying)
                    }
                    Spacer()
                    HStack(spacing: 6) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Tokens.ok)
                        Text("On this Mac only").font(Tokens.label).foregroundStyle(Tokens.ink)
                    }
                    .accessibilityElement(children: .combine)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                Divider().overlay(Tokens.lineSoft)
                VStack(alignment: .leading, spacing: 10) {
                    if model.lines.isEmpty {
                        Text(model.isListening ? "Your first words show up here." : "dotHear is not listening.")
                            .font(.system(size: 15))
                            .foregroundStyle(Tokens.ink3)
                    }
                    ForEach(model.lines.suffix(3)) { line in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(line.speaker.rawValue)
                                .font(Tokens.label)
                                .foregroundStyle(line.speaker == .me ? Tokens.me : Tokens.ink)
                                .frame(width: 44, alignment: .leading)
                            Text(line.text)
                                .font(.system(size: 15))
                                .foregroundStyle(line.isFinal ? Tokens.ink : Tokens.ink3)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
            }
            .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Tokens.line, lineWidth: 1))
            .padding(.top, 20)
        }
    }

    private var tryWords: String {
        switch (model.run.canHearMe, model.run.canHearThem) {
        case (true, true): "Anything at all. Your words show up as Me. Play the sample voice to see Them."
        case (true, false): "Anything at all. Your words show up as Me."
        case (false, true): "Play the sample voice. It shows up as Them."
        case (false, false):
            "dotHear cannot hear anything yet. Turn on the microphone or system audio for dotHear in System Settings, under Privacy & Security."
        }
    }

    // MARK: Bottom

    @ViewBuilder private var footer: some View {
        HStack(spacing: 14) {
            switch model.run.step {
            case .welcome:
                Button("Set up dotHear") { model.begin() }
                    .buttonStyle(InkButtonStyle())
                    .keyboardShortcut(.defaultAction)
                note("Four steps. One download of about \(FirstRunModel.totalMegabytes) MB.")
            case .microphone:
                permissionButtons(
                    allow: "Allow microphone", access: model.run.microphone,
                    without: "Without it, dotHear only hears the other side.")
            case .systemAudio:
                permissionButtons(
                    allow: "Allow system audio", access: model.run.systemAudio,
                    without: "Without it, dotHear only hears you.")
            case .speechModel:
                if model.download == .ready {
                    Button("Continue") { model.continueFromModel() }
                        .buttonStyle(InkButtonStyle())
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Continue") {}
                        .buttonStyle(LineButtonStyle(big: true))
                        .disabled(true)
                    note("Continue turns on when the download is done.")
                }
            case .tryIt:
                Button("Start using dotHear") { model.finish() }
                    .buttonStyle(InkButtonStyle())
                    .keyboardShortcut(.defaultAction)
                note("Your library opens next. dotHear stays in the menu bar too.")
            }
        }
    }

    @ViewBuilder
    private func permissionButtons(allow: String, access: FirstRun.Access, without: String) -> some View {
        if access == .refused {
            Button("Open System Settings") { model.openSystemSettings() }
                .buttonStyle(InkButtonStyle())
                .keyboardShortcut(.defaultAction)
        } else {
            Button(allow) { model.allow() }
                .buttonStyle(InkButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(model.isAsking)
        }
        Button("Not now") { model.notNow() }
            .buttonStyle(QuietButtonStyle())
            .disabled(model.isAsking)
        note(without)
    }

    // MARK: Type

    private func heading(_ words: String) -> some View {
        Text(words)
            .font(.system(size: 30, weight: .bold))
            .tracking(-0.66)
            .foregroundStyle(Tokens.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 450, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    private func lede(_ words: String) -> some View {
        Text(words)
            .font(.system(size: 15))
            .lineSpacing(3)
            .foregroundStyle(Tokens.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 380, alignment: .leading)
            .padding(.top, 12)
    }

    private func caption(_ words: String) -> some View {
        Text(words)
            .font(Tokens.small)
            .foregroundStyle(Tokens.ink2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
    }

    private func note(_ words: String) -> some View {
        Text(words).font(Tokens.small).foregroundStyle(Tokens.ink2)
    }

    private func usageText(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
    }
}
