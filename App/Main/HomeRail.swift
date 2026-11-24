import DotHearCore
import SwiftUI

/// What is still open across every meeting, and the days ahead.
struct HomeRail: View {
    let now: Date
    @Environment(Library.self) private var library
    @Environment(Agenda.self) private var agenda

    private struct OpenItem: Identifiable {
        let saved: MeetingStore.Saved
        let index: Int
        let item: ActionItem
        var id: String { "\(saved.url.path)#\(index)" }
    }

    private var openItems: [OpenItem] {
        library.meetings.flatMap { saved in
            (saved.meeting.summary?.actions ?? []).enumerated()
                .filter { !$0.element.isDone }
                .map { OpenItem(saved: saved, index: $0.offset, item: $0.element) }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    todo
                    later
                }
                .padding(EdgeInsets(top: 26, leading: 22, bottom: 20, trailing: 22))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if agenda.isShown {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Tokens.ok)
                        .accessibilityHidden(true)
                    Text("Events come from the Calendar app on this Mac. dotHear reads the title, time and guests, and sends nothing.")
                        .font(Tokens.small)
                        .lineSpacing(2)
                        .foregroundStyle(Tokens.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(EdgeInsets(top: 8, leading: 22, bottom: 16, trailing: 22))
            }
        }
    }

    private func heading(_ words: String, count: String? = nil) -> some View {
        VStack(spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(words)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Tokens.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if let count {
                    Text(count).font(Tokens.small).monospacedDigit().foregroundStyle(Tokens.ink2)
                }
            }
            .frame(height: 28)
            Rectangle().fill(Tokens.line).frame(height: 1)
        }
        .padding(.bottom, 12)
    }

    @ViewBuilder private var todo: some View {
        let items = openItems
        let most = 6
        VStack(alignment: .leading, spacing: 0) {
            heading("To do", count: items.isEmpty ? nil : "\(items.count) open")
            if items.isEmpty {
                Text("Nothing open. Action items from meeting summaries are listed here.")
                    .font(.system(size: 12.5))
                    .lineSpacing(2)
                    .foregroundStyle(Tokens.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 12) {
                ForEach(items.prefix(most)) { open in
                    VStack(alignment: .leading, spacing: 2) {
                        Button {
                            library.setDone(true, action: open.index, in: open.saved)
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Image(systemName: "square")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Tokens.ink)
                                    .frame(width: 14)
                                    .accessibilityHidden(true)
                                Text(open.item.text)
                                    .font(.system(size: 13.5))
                                    .lineSpacing(2)
                                    .foregroundStyle(Tokens.ink)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .modifier(KeyboardRing(radius: 5))
                        .accessibilityLabel(open.item.text)
                        .accessibilityValue("Not done")
                        .accessibilityHint("Marks it done in the meeting's file")
                        HStack(spacing: 0) {
                            if let owner = open.item.owner {
                                Text(open.item.who ?? owner.rawValue)
                                    .font(Tokens.label)
                                    .foregroundStyle(owner == .me ? Tokens.me : Tokens.ink2)
                                Text(", ").font(Tokens.small).foregroundStyle(Tokens.ink2)
                            }
                            Button(open.saved.meeting.listedTitle) { library.open(open.saved.url) }
                                .buttonStyle(.plain)
                                .font(Tokens.small)
                                .foregroundStyle(Tokens.ink2)
                                .lineLimit(1)
                                .modifier(KeyboardRing(radius: 4))
                                .help("Open \(open.saved.meeting.listedTitle)")
                        }
                        .padding(.leading, 22)
                    }
                }
            }
            if items.count > most {
                Text("\(items.count - most) more, in their meetings")
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink2)
                    .padding(.top, 12)
                    .padding(.leading, 22)
            }
        }
    }

    @ViewBuilder private var later: some View {
        let days = agenda.later(than: now)
        if !days.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                heading("Later this week")
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(days, id: \.day) { group in
                        HStack(alignment: .top, spacing: 8) {
                            Text(group.day.formatted(.dateTime.weekday(.abbreviated).day()))
                                .font(Tokens.label)
                                .monospacedDigit()
                                .foregroundStyle(Tokens.ink2)
                                .frame(width: 50, height: 20, alignment: .leading)
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(group.events) { event in
                                    HStack(spacing: 8) {
                                        Text(event.start.formatted(date: .omitted, time: .shortened))
                                            .monospacedDigit()
                                            .foregroundStyle(Tokens.ink2)
                                            .frame(width: 62, alignment: .leading)
                                        Text(event.title).foregroundStyle(Tokens.ink).lineLimit(1)
                                    }
                                    .font(.system(size: 13))
                                    .frame(height: 20)
                                    .accessibilityElement(children: .combine)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
