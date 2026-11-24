import DotHearCore
import SwiftUI

/// The left side of the main window. The same rows in the same order on every page:
/// the sign and the one button that starts or stops a meeting, the search, the
/// sections, the newest meetings, and where the words go.
struct Sidebar: View {
    @Environment(MeetingSession.self) private var session
    @Environment(Library.self) private var library
    @Environment(Skills.self) private var skills
    @Environment(Ask.self) private var ask
    @Environment(\.openWindow) private var openWindow

    private var nav: Navigator {
        Navigator(library: library, skills: skills, session: session, ask: ask)
    }

    var body: some View {
        @Bindable var library = library
        let page = nav.page
        VStack(alignment: .leading, spacing: 0) {
            // The window's three buttons sit here.
            Color.clear.frame(height: WindowButtons.barHeight)
            VStack(alignment: .leading, spacing: 16) {
                Booth()
                SearchField(prompt: "Search all meetings", text: $library.query)
                sections(page)
            }
            .padding(.horizontal, 10)
            ScrollView {
                recent(page)
                    .padding(EdgeInsets(top: 16, leading: 10, bottom: 10, trailing: 10))
            }
            .scrollIndicators(.never)
            PageRule()
            foot
        }
        .frame(width: Tokens.sidebarWidth)
        .frame(maxHeight: .infinity)
        .background(Tokens.shell)
        .onChange(of: library.query) { _, query in
            // Typing in the search shows what it found, from whatever page.
            if !query.trimmingCharacters(in: .whitespaces).isEmpty { nav.showMeetings() }
        }
    }

    // MARK: Sections

    private func sections(_ page: Navigator.Page) -> some View {
        VStack(spacing: 1) {
            Button {
                nav.showHome()
            } label: {
                SideLabel("Home", icon: "house")
            }
            .buttonStyle(SideRowStyle(selected: page.isHome))
            .keyboardShortcut("1", modifiers: .command)
            .help("Home (⌘1)")

            Button {
                nav.showMeetings()
            } label: {
                SideLabel(
                    "Meetings", icon: "waveform",
                    tail: library.meetings.isEmpty ? nil : "\(library.meetings.count)")
            }
            .buttonStyle(SideRowStyle(selected: page.isMeetings(outside: recentURLs)))
            .keyboardShortcut("2", modifiers: .command)
            .help("Every meeting (⌘2)")

            Button {
                nav.showAsk()
            } label: {
                SideLabel("Ask", icon: "bubble.left")
            }
            .buttonStyle(SideRowStyle(selected: page.isAsk))
            .keyboardShortcut("3", modifiers: .command)
            .help("Ask about your meetings (⌘3)")

            Button {
                nav.showSkills()
            } label: {
                SideLabel("Skills", icon: "pencil")
            }
            .buttonStyle(SideRowStyle(selected: page.isSkills))
            .keyboardShortcut("4", modifiers: .command)
            .help("Skills (⌘4)")

            Button {
                nav.showTemplates()
            } label: {
                SideLabel("Templates", icon: "doc.text")
            }
            .buttonStyle(SideRowStyle(selected: page.isTemplates))
            .keyboardShortcut("5", modifiers: .command)
            .help("Templates (⌘5)")
        }
    }

    // MARK: Recent

    private var newest: [MeetingStore.Saved] {
        Array(library.meetings.sorted { $0.meeting.started > $1.meeting.started }.prefix(5))
    }

    private var recentURLs: [URL] { newest.map(\.url) }

    @ViewBuilder private func recent(_ page: Navigator.Page) -> some View {
        let meetings = newest
        if !meetings.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                Text("Recent")
                    .font(Tokens.sectionTitle)
                    .foregroundStyle(Tokens.ink2)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 4)
                    .accessibilityAddTraits(.isHeader)
                ForEach(meetings) { saved in
                    Button {
                        nav.open(saved.url)
                    } label: {
                        SideLabel(saved.meeting.listedTitle, tail: Self.when(saved.meeting.started))
                    }
                    .buttonStyle(SideRowStyle(selected: page.isReading(saved.url), plain: true))
                    .accessibilityLabel("\(saved.meeting.listedTitle), \(saved.meeting.listed)")
                }
            }
        }
    }

    /// The time for today, the weekday for this week, the date before that.
    private static func when(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: .now)
        ).day ?? 0
        return days < 7
            ? date.formatted(.dateTime.weekday(.abbreviated))
            : date.formatted(.dateTime.day().month(.abbreviated))
    }

    // MARK: Foot

    private var foot: some View {
        VStack(alignment: .leading, spacing: 6) {
            WhereWordsGo().padding(.horizontal, 8)
            Button {
                openWindow(id: SettingsPane.window)
            } label: {
                SideLabel("Settings", icon: "slider.horizontal.3", tail: "⌘,")
            }
            .buttonStyle(SideRowStyle(selected: false))
        }
        .padding(10)
    }
}

extension Navigator.Page {
    fileprivate var isHome: Bool {
        if case .home = self { true } else { false }
    }

    fileprivate var isAsk: Bool {
        if case .ask = self { true } else { false }
    }

    fileprivate var isSkills: Bool {
        switch self {
        case .skills, .skill: true
        default: false
        }
    }

    fileprivate var isTemplates: Bool {
        switch self {
        case .templates, .template: true
        default: false
        }
    }

    /// The list of meetings, or a meeting too old to have its own row under Recent.
    fileprivate func isMeetings(outside recent: [URL]) -> Bool {
        switch self {
        case .meetings: true
        case .meeting(let saved): !recent.contains(saved.url)
        default: false
        }
    }

    fileprivate func isReading(_ url: URL) -> Bool {
        if case .meeting(let saved) = self { saved.url == url } else { false }
    }
}

// MARK: The sign and the button

/// Where a meeting starts and stops, from any page. The three lines keep their heights
/// whether dotHear is listening or not, so nothing under them moves.
private struct Booth: View {
    @Environment(MeetingSession.self) private var session
    @Environment(Library.self) private var library

    var body: some View {
        VStack(spacing: 8) {
            Sign(state: session.sign, wide: true)
            middle.frame(height: 22)
            if session.phase == .idle {
                Button("Start meeting") { session.start() }
                    .buttonStyle(InkButtonStyle(wide: true))
                    .disabled(!session.canStart)
            } else {
                Button {
                    session.stop()
                } label: {
                    Labeled("Stop and save", icon: "stop.fill")
                }
                .buttonStyle(LineButtonStyle(big: true, wide: true))
                .disabled(!session.isListening)
            }
        }
    }

    @ViewBuilder private var middle: some View {
        if let meeting = session.meeting {
            Button {
                library.showsLive = true
            } label: {
                HStack(spacing: 6) {
                    Text(meeting.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Tokens.ink)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Tokens.ink3)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 4)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .modifier(KeyboardRing(radius: 5))
            .help("Open the live transcript (⌘T)")
            .accessibilityLabel("Open the live transcript of \(meeting.title)")
        } else {
            HStack(spacing: 5) {
                Text("Or press")
                Kbd("⌃⌥M")
                Text("from any app")
                Spacer(minLength: 0)
            }
            .font(Tokens.small)
            .foregroundStyle(Tokens.ink2)
            .lineLimit(1)
            .padding(.horizontal, 4)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: Rows

/// What a sidebar row says: a small picture, the words, and a quiet note at the end.
private struct SideLabel: View {
    let words: String
    var icon: String?
    var tail: String?

    init(_ words: String, icon: String? = nil, tail: String? = nil) {
        self.words = words
        self.icon = icon
        self.tail = tail
    }

    var body: some View {
        HStack(spacing: 9) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 16)
                    .accessibilityHidden(true)
            }
            Text(words).lineLimit(1)
            Spacer(minLength: 4)
            if let tail {
                Text(tail)
                    .font(.system(size: 11.5))
                    .monospacedDigit()
                    .foregroundStyle(Tokens.ink3)
                    .fixedSize()
            }
        }
    }
}

/// A sidebar row. The page being shown has a soft fill; the one filled button in the
/// sidebar stays the button that starts a meeting.
private struct SideRowStyle: PrimitiveButtonStyle {
    let selected: Bool
    /// A meeting's name: ink at rest, where a section's name is quieter.
    var plain = false

    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(Face(selected: selected, plain: plain))
            .modifier(KeyboardRing(radius: 7))
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private struct Face: ButtonStyle {
        let selected: Bool
        let plain: Bool

        func makeBody(configuration: Configuration) -> some View {
            Row(configuration: configuration, selected: selected, plain: plain)
        }
    }

    private struct Row: View {
        let configuration: ButtonStyleConfiguration
        let selected: Bool
        let plain: Bool
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: selected ? .semibold : plain ? .regular : .medium))
                .foregroundStyle(selected || plain || hovering ? Tokens.ink : Tokens.ink2)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                .background(
                    selected
                        ? Tokens.accentSoft
                        : hovering || configuration.isPressed ? Tokens.lineSoft : .clear,
                    in: RoundedRectangle(cornerRadius: 7)
                )
                .contentShape(RoundedRectangle(cornerRadius: 7))
                .onHover { hovering = $0 }
        }
    }
}
