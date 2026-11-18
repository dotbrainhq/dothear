import DotHearCore
import SwiftUI

/// The note itself: what starts, and the two things to do about it. From
/// `mockups/calendar.html`.
struct EventNote: View {
    let shown: EventNotes.Shown
    let notes: EventNotes
    let session: MeetingSession

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch shown {
            case .offer(let event):
                what("\(event.title) starts now", event.about)
                ends {
                    Button("Not this one") { notes.putAwayShown() }
                        .buttonStyle(LineButtonStyle())
                    Button("Start meeting") { notes.start(event) }
                        .buttonStyle(InkButtonStyle(big: false))
                }
            case .choose(let events):
                what(
                    events.count == 2 ? "Two events start now" : "\(events.count) events start now",
                    "Pick the one you are in.")
                VStack(spacing: 6) {
                    ForEach(events) { event in pick(event) }
                }
                ends {
                    Button("Neither") { notes.putAwayShown() }
                        .buttonStyle(LineButtonStyle())
                }
            case .next(let event, let title):
                what("\(event.title) starts now", "dotHear is still listening to \(title).")
                ends {
                    Button("Keep going") { notes.putAwayShown() }
                        .buttonStyle(LineButtonStyle())
                    Button("Start new meeting") { notes.startNew(event) }
                        .buttonStyle(LineButtonStyle())
                }
            case .started(let event, let app):
                Sign(state: session.isListening ? session.sign : .listening(elapsed: ""))
                what(
                    event.title,
                    "Started because \(app) is using the microphone during this event.")
                ends {
                    Button("Stop") { notes.stop() }
                        .buttonStyle(LineButtonStyle())
                    Button("OK") { notes.dismiss() }
                        .buttonStyle(LineButtonStyle())
                }
            }
        }
        .padding(12)
        .frame(width: 316, alignment: .leading)
        .background(Tokens.ground, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Tokens.line, lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 10)
        .shadow(color: .black.opacity(0.1), radius: 3, y: 2)
        // Room for the shadow inside the window; the note sits 12 from the screen's edge.
        .padding(EdgeInsets(top: 8, leading: 28, bottom: 32, trailing: 12))
        .focusEffectDisabled()
    }

    private func what(_ title: String, _ about: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "calendar")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Tokens.ink)
                .frame(width: 16)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Tokens.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if !about.isEmpty {
                    Text(about)
                        .font(Tokens.small)
                        .foregroundStyle(Tokens.ink2)
                        .lineSpacing(2)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func ends(@ViewBuilder _ buttons: () -> some View) -> some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            buttons()
        }
    }

    private func pick(_ event: CalendarEvent) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Tokens.ink)
                    .lineLimit(1)
                if !event.about.isEmpty {
                    Text(event.about)
                        .font(Tokens.small)
                        .foregroundStyle(Tokens.ink2)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Start") { notes.start(event) }
                .buttonStyle(LineButtonStyle())
                .accessibilityLabel("Start meeting for \(event.title)")
        }
        .padding(EdgeInsets(top: 7, leading: 10, bottom: 7, trailing: 8))
        .background(Tokens.raised, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Tokens.line, lineWidth: 1))
    }
}

/// "With Dana Okafor, Priya Raman and 6 others" under a meeting's title: who the calendar
/// said was invited. More than three fold to two names and a count that opens.
struct GuestLine: View {
    let names: [String]
    @State private var showsAll = false

    var body: some View {
        if !names.isEmpty {
            let folded = Guests.folded(names)
            HStack(alignment: .lastTextBaseline, spacing: 0) {
                if folded.others == 0 {
                    words("With ", Guests.all(names))
                } else if showsAll {
                    words("With ", Guests.all(names))
                    fold("Show fewer", says: "Show fewer guests").padding(.leading, 8)
                } else {
                    words("With ", folded.shown + " and ")
                    fold("\(folded.others) others", says: "\(folded.others) others, show everyone")
                }
                Spacer(minLength: 0)
            }
            .font(.system(size: 12.5))
        }
    }

    private func words(_ lead: String, _ names: String) -> some View {
        (Text(lead).foregroundStyle(Tokens.ink2) + Text(names).foregroundStyle(Tokens.ink))
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func fold(_ words: String, says: String) -> some View {
        Button {
            showsAll.toggle()
        } label: {
            Text(words).underline().foregroundStyle(Tokens.ink)
        }
        .buttonStyle(.plain)
        .modifier(KeyboardRing(radius: 3))
        .accessibilityLabel(says)
    }
}
