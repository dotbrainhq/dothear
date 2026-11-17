import DotHearCore
import SwiftUI

/// Home: the day in the order it happens. What was recorded sits above the now line,
/// what the calendar holds sits below it, and the now line is where a meeting starts.
struct HomeView: View {
    @Environment(MeetingSession.self) private var session
    @Environment(Library.self) private var library
    @Environment(Agenda.self) private var agenda

    /// The side padding of the sheet. The now line reaches past it to both edges.
    private static let side: CGFloat = 32

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let now = Date.now
            HStack(spacing: 0) {
                sheet(now)
                Rectangle().fill(Tokens.line).frame(width: 1)
                HomeRail(now: now).frame(width: 312)
            }
        }
    }

    private var isSearching: Bool {
        !library.query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func sheet(_ now: Date) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if isSearching { found } else { day(now) }
                }
                .padding(EdgeInsets(top: 24, leading: Self.side, bottom: 28, trailing: Self.side))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Rectangle().fill(Tokens.line).frame(height: 1)
            foot
        }
    }

    // MARK: The day

    @ViewBuilder private func day(_ now: Date) -> some View {
        let recorded = library.meetings.filter(\.meeting.isToday)
            .sorted { $0.meeting.started < $1.meeting.started }
        title(now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        if !recorded.isEmpty {
            rule
            rows(recorded)
        }
        NowLine(now: now)
            .padding(.horizontal, -Self.side)
            .padding(.top, recorded.isEmpty ? 0 : 6)
            .padding(.bottom, 6)
        switch agenda.access {
        case .allowed:
            let ahead = agenda.ahead(of: now)
            ForEach(Array(ahead.enumerated()), id: \.element.id) { index, event in
                if index > 0 { softRule }
                EventRow(event: event)
            }
        case .notAsked where !agenda.isAskDismissed:
            HomeNote(
                title: "Your calendar can show here",
                text:
                    "What is coming up today, from the Calendar app on this Mac. Google and other accounts you added in macOS show too. dotHear only reads them."
            ) {
                Button {
                    agenda.ask()
                } label: {
                    Labeled("Show my calendar", icon: "calendar")
                }
                .buttonStyle(LineButtonStyle())
                Button("Not now") { agenda.isAskDismissed = true }
                    .buttonStyle(QuietButtonStyle())
            }
        default: EmptyView()
        }
        if library.meetings.isEmpty {
            HomeNote(
                title: "Nothing recorded yet",
                text:
                    "Start a meeting here, or press ⌃⌥M from any app. When you stop, it is saved as a Markdown file in \(library.store.folder.shortPath) and listed on this page."
            ) {}
        }
        ForEach(days(library.meetings.filter { !$0.meeting.isToday }), id: \.day) { group in
            dayHeading(group.day)
            rows(group.meetings)
        }
    }

    // MARK: Search

    @ViewBuilder private var found: some View {
        let shown = library.shown
        title(shown.isEmpty ? "Nothing found" : "Found in \(shown.count) \(shown.count == 1 ? "meeting" : "meetings")")
        if shown.isEmpty {
            Text("No meeting has those words in its title or in what was said.")
                .font(.system(size: 13))
                .foregroundStyle(Tokens.ink2)
        }
        ForEach(days(shown), id: \.day) { group in
            dayHeading(group.day)
            rows(group.meetings)
        }
    }

    // MARK: Parts

    private func title(_ words: String) -> some View {
        Text(words)
            .font(.system(size: 20, weight: .semibold))
            .tracking(-0.2)
            .foregroundStyle(Tokens.ink)
            .accessibilityAddTraits(.isHeader)
            .padding(.bottom, 12)
    }

    private var rule: some View { Rectangle().fill(Tokens.line).frame(height: 1) }
    private var softRule: some View { Rectangle().fill(Tokens.lineSoft).frame(height: 1) }

    private func dayHeading(_ day: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Self.name(of: day))
                .font(Tokens.label)
                .foregroundStyle(Tokens.ink2)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 26)
                .padding(.bottom, 8)
            rule
        }
    }

    private func rows(_ meetings: [MeetingStore.Saved]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(meetings.enumerated()), id: \.element.id) { index, saved in
                if index > 0 { softRule }
                MeetingRow(saved: saved)
            }
        }
    }

    /// Newest day first; inside a day, in the order the meetings happened.
    private func days(_ meetings: [MeetingStore.Saved]) -> [(day: Date, meetings: [MeetingStore.Saved])] {
        let calendar = Calendar.current
        let byDay = Dictionary(grouping: meetings) { calendar.startOfDay(for: $0.meeting.started) }
        return byDay.keys.sorted(by: >).map { day in
            (day: day, meetings: (byDay[day] ?? []).sorted { $0.meeting.started < $1.meeting.started })
        }
    }

    private static func name(of day: Date) -> String {
        let calendar = Calendar.current
        let isThisYear = calendar.isDate(day, equalTo: .now, toGranularity: .year)
        let full = day.formatted(
            isThisYear
                ? .dateTime.weekday(.wide).day().month(.wide)
                : .dateTime.weekday(.wide).day().month(.wide).year())
        if calendar.isDateInToday(day) { return "Today, \(full)" }
        if calendar.isDateInYesterday(day) { return "Yesterday, \(full)" }
        return full
    }

    private var foot: some View {
        HStack(spacing: 16) {
            WhereWordsGo()
            Text("\(library.store.folder.shortPath), \(library.meetings.count) \(library.meetings.count == 1 ? "meeting" : "meetings")")
                .font(Tokens.small)
                .foregroundStyle(Tokens.ink2)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            Button {
                library.showFolder()
            } label: {
                Labeled("Show in Finder", icon: "folder")
            }
            .buttonStyle(QuietButtonStyle())
        }
        .padding(.leading, Self.side)
        .padding(.trailing, Self.side - 11)
        .padding(.vertical, 10)
    }
}

// MARK: The now line

/// The clock, the sign and the one filled button on the page. While a meeting is being
/// heard the sign is lit and the button stops it.
private struct NowLine: View {
    let now: Date
    @Environment(MeetingSession.self) private var session
    @Environment(Library.self) private var library
    @Environment(Agenda.self) private var agenda

    var body: some View {
        // In a narrow window the calendar's line drops under the sign, and then the
        // shortcut hint goes, before the line is cut to a few letters.
        ViewThatFits(in: .horizontal) {
            line(stacked: false, hint: true)
            line(stacked: true, hint: true)
            line(stacked: true, hint: false)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 18)
        .background(Tokens.shell)
        .overlay(alignment: .top) { Rectangle().fill(Tokens.ink).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(Tokens.line).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Now")
    }

    private func line(stacked: Bool, hint: Bool) -> some View {
        HStack(spacing: 12) {
            Text(now.formatted(date: .omitted, time: .shortened))
                .font(.system(size: 19, weight: .bold))
                .monospacedDigit()
                .tracking(-0.2)
                .foregroundStyle(Tokens.ink)
                .fixedSize()
                .frame(minWidth: HomeRow.gutter, alignment: .leading)
            if stacked {
                VStack(alignment: .leading, spacing: 6) {
                    sign
                    if hint { about.fixedSize() } else { about }
                }
            } else {
                sign
                about.fixedSize()
            }
            Spacer(minLength: 0)
            if session.meeting != nil {
                Button("Open live transcript") { library.showsLive = true }
                    .buttonStyle(LineButtonStyle())
                Button {
                    session.stop()
                } label: {
                    Labeled("Stop", icon: "stop.fill")
                }
                .buttonStyle(LineButtonStyle(big: true))
                .disabled(!session.isListening)
            } else {
                if hint { Kbd("⌃⌥M") }
                Button("Start meeting") { session.start() }
                    .buttonStyle(InkButtonStyle())
                    .disabled(!session.canStart)
            }
        }
    }

    private var sign: some View {
        Sign(state: session.sign)
            .background(Tokens.ground, in: RoundedRectangle(cornerRadius: 6))
    }

    /// The meeting being heard, or what the calendar says about this moment.
    @ViewBuilder private var about: some View {
        if let meeting = session.meeting {
            Text(meeting.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Tokens.ink)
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

private enum HomeRow {
    /// The time column, and where every line of words starts.
    static let time: CGFloat = 64
    static let gap: CGFloat = 12
    static var gutter: CGFloat { time + gap }
    static let pad: CGFloat = 10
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
        return summary.text.split(whereSeparator: \.isNewline).first.map(String.init) ?? "No summary yet"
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

private struct HomeRowStyle: PrimitiveButtonStyle {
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
