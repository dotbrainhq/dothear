import DotHearCore
import SwiftUI

/// Home: today, in the order it happens. What was recorded sits above the now line and
/// what the calendar holds sits below it. Earlier days are under Meetings.
struct HomeView: View {
    @Environment(Library.self) private var library
    @Environment(Agenda.self) private var agenda
    @Environment(Updates.self) private var updates
    @Environment(MeetingSession.self) private var session

    /// The side padding of the sheet. The now line reaches past it to both edges.
    private static let side = Tokens.pageSide

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let now = Date.now
            let quiet = isQuiet(now)
            HStack(spacing: 0) {
                GeometryReader { space in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            day(now)
                            if quiet {
                                Spacer(minLength: 28)
                                QuietDay().padding(.horizontal, -Self.side)
                            }
                        }
                        .padding(.horizontal, Self.side)
                        .padding(.bottom, quiet ? 0 : 28)
                        .frame(maxWidth: .infinity, minHeight: space.size.height, alignment: .topLeading)
                    }
                }
                Rectangle().fill(Tokens.line).frame(width: 1)
                HomeRail(now: now).frame(width: 284)
            }
        }
    }

    /// Nothing recorded today, nothing being heard, and nothing ahead on the calendar.
    private func isQuiet(_ now: Date) -> Bool {
        session.meeting == nil && !library.meetings.contains(where: \.meeting.isToday)
            && agenda.current(at: now) == nil && agenda.ahead(of: now).isEmpty
    }

    @ViewBuilder private func day(_ now: Date) -> some View {
        let recorded = library.meetings.filter(\.meeting.isToday)
            .sorted { $0.meeting.started < $1.meeting.started }
        PageHead(title: now.formatted(.dateTime.weekday(.wide).day().month(.wide))) {}
        if !recorded.isEmpty {
            PageRule()
            MeetingRows(meetings: recorded)
        }
        NowLine(now: now)
            .padding(.horizontal, -Self.side)
            .padding(.top, recorded.isEmpty ? 0 : 6)
            .padding(.bottom, 6)
        if agenda.isShown {
            let ahead = agenda.ahead(of: now)
            ForEach(Array(ahead.enumerated()), id: \.element.id) { index, event in
                if index > 0 { PageRule(soft: true) }
                EventRow(event: event)
            }
        } else if agenda.canOffer {
            HomeNote(
                title: "Your calendar can show here",
                text:
                    "What is coming up today, from the Calendar app on this Mac. Google and other accounts you added in macOS show too. dotHear only reads them. You can change this in Settings, under Privacy."
            ) {
                Button {
                    agenda.show(true)
                } label: {
                    Labeled("Show my calendar", icon: "calendar")
                }
                .buttonStyle(LineButtonStyle())
                Button("Not now") { agenda.show(false) }
                    .buttonStyle(QuietButtonStyle())
            }
        }
        if let version = updates.updatedTo {
            HStack(spacing: 4) {
                Text("Updated to \(version).").foregroundStyle(Tokens.ink2)
                Button("What is new") { updates.openWhatIsNew() }
                    .buttonStyle(.plain)
                    .fontWeight(.semibold)
                    .underline()
                    .foregroundStyle(Tokens.ink)
                    .modifier(KeyboardRing(radius: 4))
            }
            .font(.system(size: 13))
            .padding(.leading, HomeRow.gutter)
            .padding(.top, 14)
        }
        if let ready = updates.ready {
            HomeNote(
                title: "dotHear \(ready) is ready",
                text:
                    "You have \(updates.version). The update installs when you choose, and your meetings are not touched."
            ) {
                Button("What is new") { updates.openWhatIsNew() }
                    .buttonStyle(LineButtonStyle())
                Button("Install and reopen") { updates.install() }
                    .buttonStyle(InkButtonStyle(big: false))
            }
        } else if updates.asks {
            HomeNote(
                title: "Check for updates automatically?",
                text:
                    "Once a day dotHear would ask dothear.com for the newest version number. Nothing about you or your meetings is sent. You can change this in Settings, under General."
            ) {
                Button("Not now") { updates.choose(false) }
                    .buttonStyle(LineButtonStyle())
                Button("Check automatically") { updates.choose(true) }
                    .buttonStyle(InkButtonStyle(big: false))
            }
        }
        if library.meetings.isEmpty {
            HomeNote(
                title: "Nothing recorded yet",
                text:
                    "Press Start meeting, or ⌃⌥M from any app. When you stop, it is saved as a Markdown file in \(library.store.folder.shortPath) and listed here and under Meetings."
            ) {}
        }
    }
}

// MARK: The now line

/// The clock, and what this moment holds: the meeting being heard, or what the calendar
/// says is next. Starting and stopping live in the sidebar.
private struct NowLine: View {
    let now: Date
    @Environment(MeetingSession.self) private var session
    @Environment(Library.self) private var library
    @Environment(Agenda.self) private var agenda

    var body: some View {
        HStack(spacing: 12) {
            Text(now.formatted(date: .omitted, time: .shortened))
                .font(.system(size: 19, weight: .bold))
                .monospacedDigit()
                .tracking(-0.2)
                .foregroundStyle(Tokens.ink)
                .fixedSize()
                .frame(minWidth: HomeRow.time, alignment: .leading)
            about
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tokens.pageSide)
        .padding(.vertical, 18)
        .background(Tokens.shell)
        .overlay(alignment: .top) { Rectangle().fill(Tokens.ink).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(Tokens.line).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Now")
    }

    @ViewBuilder private var about: some View {
        if let meeting = session.meeting {
            HStack(spacing: 4) {
                Text("Listening to").foregroundStyle(Tokens.ink2)
                Button(meeting.title) { library.showsLive = true }
                    .buttonStyle(.plain)
                    .fontWeight(.semibold)
                    .underline()
                    .foregroundStyle(Tokens.ink)
                    .modifier(KeyboardRing(radius: 4))
                    .help("Open the live transcript (⌘T)")
            }
            .font(.system(size: 13))
            .lineLimit(1)
        } else if let event = agenda.current(at: now) {
            words("On your calendar now: ", event.title, "")
        } else if let event = agenda.ahead(of: now).first {
            let minutes = Int((event.start.timeIntervalSince(now) / 60).rounded(.up))
            words(
                "Up next: ", event.title,
                minutes < 60
                    ? " in \(minutes) min"
                    : " at \(event.start.formatted(date: .omitted, time: .shortened))")
        } else if agenda.isShown {
            words("Nothing more on your calendar today", "", "")
        }
    }

    private func words(_ lead: String, _ name: String, _ tail: String) -> some View {
        (Text(lead) + Text(name).fontWeight(.semibold).foregroundStyle(Tokens.ink) + Text(tail))
            .font(.system(size: 13))
            .foregroundStyle(Tokens.ink2)
            .lineLimit(1)
    }
}

// MARK: Rows

enum HomeRow {
    /// The time column, and where every line of words starts.
    static let time: CGFloat = 64
    static let gap: CGFloat = 12
    static var gutter: CGFloat { time + gap }
    static let pad: CGFloat = 10
}

/// Saved meetings as rows, with a soft line between them.
struct MeetingRows: View {
    let meetings: [MeetingStore.Saved]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(meetings.enumerated()), id: \.element.id) { index, saved in
                if index > 0 { PageRule(soft: true) }
                MeetingRow(saved: saved)
            }
        }
    }
}

/// A saved meeting: when, what, how long, and how much of it is still to do.
private struct MeetingRow: View {
    let saved: MeetingStore.Saved
    @Environment(Library.self) private var library

    var body: some View {
        Button {
            library.open(saved.url)
        } label: {
            HStack(alignment: .top, spacing: HomeRow.gap) {
                Text(saved.meeting.started.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Tokens.ink)
                    .frame(width: HomeRow.time, height: 20, alignment: .leading)
                VStack(alignment: .leading, spacing: 1) {
                    Text(saved.meeting.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Tokens.ink)
                        .frame(height: 20)
                    Text(gist)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Tokens.ink2)
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(saved.meeting.length)
                        .font(Tokens.small)
                        .foregroundStyle(Tokens.ink2)
                        .frame(height: 20)
                    if open > 0 {
                        Text("\(open) to do")
                            .font(Tokens.label)
                            .foregroundStyle(Tokens.ink)
                    }
                }
                .monospacedDigit()
                .fixedSize()
            }
        }
        .buttonStyle(HomeRowStyle())
        .padding(.horizontal, -HomeRow.pad)
        .accessibilityLabel("\(saved.meeting.title), \(saved.meeting.listed)")
    }

    private var open: Int {
        saved.meeting.summary?.actions.filter { !$0.isDone }.count ?? 0
    }

    /// How the summary starts, or why there is none.
    private var gist: String {
        if library.beingSummarized.contains(saved.url) { return "Writing the summary" }
        guard let summary = saved.meeting.summary else { return "No summary yet" }
        return summary.gist ?? "No summary yet"
    }
}

/// Something on the calendar that has not happened: lighter than a meeting, and it
/// names the calendar it came from.
private struct EventRow: View {
    let event: Agenda.Event

    var body: some View {
        HStack(alignment: .top, spacing: HomeRow.gap) {
            Text(event.start.formatted(date: .omitted, time: .shortened))
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Tokens.ink2)
                .frame(width: HomeRow.time, height: 20, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Tokens.ink)
                    .frame(height: 20)
                if !event.about.isEmpty {
                    Text(event.about)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Tokens.ink2)
                }
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            if !event.calendar.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "calendar")
                        .font(.system(size: 11))
                        .foregroundStyle(Tokens.ink3)
                        .accessibilityHidden(true)
                    Text(event.calendar).font(Tokens.small).foregroundStyle(Tokens.ink2)
                }
                .frame(height: 20)
                .fixedSize()
            }
        }
        .padding(.vertical, HomeRow.pad)
        .accessibilityElement(children: .combine)
    }
}

struct HomeRowStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(Face())
            .modifier(KeyboardRing(radius: 8))
    }

    private struct Face: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            Row(configuration: configuration)
        }
    }

    private struct Row: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .padding(HomeRow.pad)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    configuration.isPressed ? Tokens.lineSoft : hovering ? Tokens.shell : .clear,
                    in: RoundedRectangle(cornerRadius: 8)
                )
                .contentShape(RoundedRectangle(cornerRadius: 8))
                .onHover { hovering = $0 }
        }
    }
}

/// Words in the place where rows would be: what goes here and how to get it.
private struct HomeNote<Actions: View>: View {
    let title: String
    let text: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Tokens.ink)
            Text(text)
                .font(.system(size: 13))
                .lineSpacing(3)
                .foregroundStyle(Tokens.ink2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) { actions }.padding(.top, 8)
        }
        .frame(maxWidth: 440, alignment: .leading)
        .padding(.leading, HomeRow.gutter)
        .padding(.top, 14)
    }
}
