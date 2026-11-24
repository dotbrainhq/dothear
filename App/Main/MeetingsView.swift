import DotHearCore
import SwiftUI

/// Every saved meeting, newest first, or the ones the search let through.
struct MeetingsView: View {
    @Environment(Library.self) private var library

    private var isSearching: Bool {
        !library.query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        let shown = library.shown
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageHead(title: title(shown.count)) {
                    Button {
                        library.showFolder()
                    } label: {
                        Labeled("Show in Finder", icon: "folder")
                    }
                    .buttonStyle(QuietButtonStyle())
                    .padding(.trailing, -11)
                }
                PageRule()
                if shown.isEmpty {
                    Text(
                        isSearching
                            ? "No meeting has those words in its title or in what was said."
                            : "Nothing recorded yet. When you stop a meeting, it is saved as a Markdown file in \(library.store.folder.shortPath) and listed here."
                    )
                    .font(.system(size: 13))
                    .lineSpacing(3)
                    .foregroundStyle(Tokens.ink2)
                    .frame(maxWidth: 440, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)
                }
                ForEach(days(shown), id: \.day) { group in
                    ListHeading(Self.name(of: group.day), hasRule: false)
                    MeetingRows(meetings: group.meetings)
                }
                if !shown.isEmpty, !isSearching {
                    Text("Each one is a Markdown file in \(library.store.folder.shortPath)")
                        .font(Tokens.small)
                        .foregroundStyle(Tokens.ink2)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.top, 28)
                }
            }
            .padding(.horizontal, Tokens.pageSide)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func title(_ count: Int) -> String {
        guard isSearching else { return "Meetings" }
        return count == 0 ? "Nothing found" : "Found in \(count) \(count == 1 ? "meeting" : "meetings")"
    }

    /// Newest day first, and the newest meeting first inside a day.
    private func days(_ meetings: [MeetingStore.Saved]) -> [(day: Date, meetings: [MeetingStore.Saved])] {
        let calendar = Calendar.current
        let byDay = Dictionary(grouping: meetings) { calendar.startOfDay(for: $0.meeting.started) }
        return byDay.keys.sorted(by: >).map { day in
            (day: day, meetings: (byDay[day] ?? []).sorted { $0.meeting.started > $1.meeting.started })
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
}
