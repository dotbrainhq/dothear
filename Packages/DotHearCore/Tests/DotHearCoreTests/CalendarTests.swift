import Foundation
import Testing

@testable import DotHearCore

private let nine = Date(timeIntervalSince1970: 1_794_889_800)

private func event(
    _ id: String, at offset: TimeInterval = 0, minutes: Double = 30, guests: [String] = ["Dana Okafor"],
    call: Bool = false
) -> CalendarEvent {
    CalendarEvent(
        id: id, title: id, start: nine.addingTimeInterval(offset),
        end: nine.addingTimeInterval(offset + minutes * 60), guests: guests, hasCall: call)
}

struct GuestsTests {
    @Test func aNameFitsOneRow() {
        #expect(Guests.name(from: "  Okafor,  Dana\n") == "Okafor Dana")
        #expect(Guests.name(from: "dana@example.com") == nil)
        #expect(Guests.name(from: "  ") == nil)
        #expect(Guests.name(from: nil) == nil)
    }

    @Test func theRowReadsBackAsItWasWritten() {
        let names = ["Dana Okafor", "Priya Raman", "Luis Ortega"]
        #expect(Guests.row(names) == "Dana Okafor, Priya Raman, Luis Ortega")
        #expect(Guests.names(inRow: Guests.row(names)) == names)
        #expect(Guests.names(inRow: "Dana Okafor, , Dana Okafor") == ["Dana Okafor"])
    }

    @Test func upToThreeNamesAreWrittenOut() {
        #expect(Guests.folded(["Dana"]) == ("Dana", 0))
        #expect(Guests.folded(["Dana", "Priya"]) == ("Dana and Priya", 0))
        #expect(Guests.folded(["Dana", "Priya", "Luis"]) == ("Dana, Priya and Luis", 0))
    }

    @Test func moreThanThreeFoldToTwoAndACount() {
        let eight = ["Dana", "Priya", "Luis", "D", "E", "F", "G", "H"]
        #expect(Guests.folded(eight) == ("Dana, Priya", 6))
        #expect(Guests.all(eight).hasSuffix("G and H"))
    }

    @Test func anEventLineCountsGuestsItCannotName() {
        #expect(Guests.with([]) == nil)
        #expect(Guests.with(["Dana Okafor"]) == "with Dana Okafor")
        #expect(Guests.with(["Dana Okafor", "Priya Raman"]) == "with Dana Okafor and Priya Raman")
        #expect(Guests.with(["Dana Okafor"], unnamed: 1) == "with Dana Okafor and 1 other")
        #expect(Guests.with(["Dana Okafor", "Priya", "Luis"]) == "with Dana Okafor and 2 others")
        #expect(Guests.with([], unnamed: 1) == "with 1 guest")
        #expect(Guests.with([], unnamed: 3) == "with 3 guests")
    }

    @Test func anEventSaysWhereAndWithWhom() {
        var review = event("Order form review", guests: ["Dana Okafor", "Priya", "Luis"])
        review.place = "Zoom"
        #expect(review.about == "Zoom, with Dana Okafor and 2 others")
        #expect(event("Lunch", guests: []).about.isEmpty)
    }
}

struct EventStartTests {
    @Test func anEventAloneOnTheCalendarIsNoMeeting() {
        #expect(!event("Lunch", guests: []).isMeeting)
        #expect(event("Stand-up", guests: [], call: true).isMeeting)
        #expect(CalendarEvent(id: "a", title: "a", start: nine, end: nine, unnamedGuests: 1).isMeeting)
    }

    @Test func theNoteShowsAtTheStartTimeNotBefore() {
        let rule = EventStart()
        let events = [event("Review")]
        #expect(rule.note(events: events, now: nine.addingTimeInterval(-1), isListening: false) == nil)
        #expect(rule.note(events: events, now: nine, isListening: false) == .offer(events[0]))
    }

    @Test func theNoteLeavesAfterTenMinutesOrWhenTheEventEnds() {
        let rule = EventStart()
        let long = [event("Review")]
        #expect(rule.note(events: long, now: nine.addingTimeInterval(599), isListening: false) != nil)
        #expect(rule.note(events: long, now: nine.addingTimeInterval(600), isListening: false) == nil)
        let short = [event("Quick", minutes: 5)]
        #expect(rule.note(events: short, now: nine.addingTimeInterval(300), isListening: false) == nil)
    }

    @Test func noNoteForAnEventWithNobodyElseAndNoCall() {
        let rule = EventStart()
        #expect(rule.note(events: [event("Lunch", guests: [])], now: nine, isListening: false) == nil)
    }

    @Test func notThisOnePutsItAwayForThatEventOnly() {
        var rule = EventStart()
        let events = [event("Review"), event("Hiring chat", at: 1800)]
        rule.putAway([events[0]])
        #expect(rule.note(events: events, now: nine, isListening: false) == nil)
        #expect(
            rule.note(events: events, now: nine.addingTimeInterval(1800), isListening: false)
                == .offer(events[1]))
    }

    @Test func twoEventsAtOneTimeAskWhich() {
        let events = [event("Review"), event("Design crit")]
        #expect(EventStart().note(events: events, now: nine, isListening: false) == .choose(events))
    }

    @Test func theNextEventWhileListeningAsksAndNeverCuts() {
        let events = [event("Review", at: -1800), event("Hiring chat")]
        #expect(EventStart().note(events: events, now: nine, isListening: true) == .next(events[1]))
    }

    @Test func doNothingShowsNoNoteAndNoPanelLine() {
        let rule = EventStart(choice: .nothing)
        let events = [event("Review")]
        #expect(rule.note(events: events, now: nine, isListening: false) == nil)
        #expect(rule.panelEvent(events: events, now: nine) == nil)
        #expect(
            rule.startsByItself(events: events, now: nine, isListening: false, callApp: "Zoom") == nil)
    }

    @Test func startingByItselfNeedsACallAppOnTheMicrophone() {
        let rule = EventStart(choice: .byItself)
        let events = [event("Review")]
        #expect(rule.startsByItself(events: events, now: nine, isListening: false, callApp: nil) == nil)
        #expect(
            rule.startsByItself(events: events, now: nine, isListening: false, callApp: "Zoom")
                == events[0])
    }

    @Test func startingByItselfCoversFiveMinutesEarlyUntilTheEnd() {
        let rule = EventStart(choice: .byItself)
        let events = [event("Review")]
        func starts(_ offset: TimeInterval) -> Bool {
            rule.startsByItself(
                events: events, now: nine.addingTimeInterval(offset), isListening: false, callApp: "Zoom")
                != nil
        }
        #expect(!starts(-301))
        #expect(starts(-300))
        #expect(starts(1799))
        #expect(!starts(1800))
    }

    @Test func askingNeverStartsByItself() {
        let events = [event("Review")]
        #expect(
            EventStart(choice: .ask)
                .startsByItself(events: events, now: nine, isListening: false, callApp: "Zoom") == nil)
    }

    @Test func nothingStartsByItselfWhileListeningOrOnATie() {
        let rule = EventStart(choice: .byItself)
        let one = [event("Review")]
        #expect(rule.startsByItself(events: one, now: nine, isListening: true, callApp: "Zoom") == nil)
        let two = [event("Review"), event("Design crit")]
        #expect(rule.startsByItself(events: two, now: nine, isListening: false, callApp: "Zoom") == nil)
    }

    @Test func aStoppedMeetingDoesNotStartAgainByItself() {
        var rule = EventStart(choice: .byItself)
        let events = [event("Review")]
        rule.meetingStarted(events: events, now: nine)
        #expect(
            rule.startsByItself(
                events: events, now: nine.addingTimeInterval(600), isListening: false, callApp: "Zoom")
                == nil)
        #expect(rule.note(events: events, now: nine, isListening: false) == nil)
    }

    @Test func aMeetingStartedEarlyStillAsksAboutTheNextEvent() {
        var rule = EventStart()
        let events = [event("Review", at: -1800), event("Hiring chat", at: 180)]
        rule.meetingStarted(for: events[0], events: events, now: nine)
        #expect(
            rule.note(events: events, now: nine.addingTimeInterval(180), isListening: true)
                == .next(events[1]))
        rule.meetingStarted(for: events[1], events: events, now: nine)
        #expect(rule.note(events: events, now: nine.addingTimeInterval(180), isListening: true) == nil)
    }

    @Test func thePanelOffersFromFiveMinutesBeforeUntilTheEnd() {
        var rule = EventStart()
        let events = [event("Review")]
        #expect(rule.panelEvent(events: events, now: nine.addingTimeInterval(-301)) == nil)
        #expect(rule.panelEvent(events: events, now: nine.addingTimeInterval(-240)) == events[0])
        rule.putAway(events)
        #expect(rule.panelEvent(events: events, now: nine.addingTimeInterval(900)) == events[0])
        #expect(rule.panelEvent(events: events, now: nine.addingTimeInterval(1800)) == nil)
    }

    @Test func thePanelLineSaysWhen() {
        let review = event("Order form review")
        #expect(EventStart.panelLine(review, now: nine) == "Order form review is on now")
        #expect(
            EventStart.panelLine(review, now: nine.addingTimeInterval(-240))
                == "Order form review starts in 4 min")
        #expect(
            EventStart.panelLine(review, now: nine.addingTimeInterval(-20))
                == "Order form review starts in 1 min")
    }
}

struct AttendeesTests {
    private func meeting() -> Meeting {
        var meeting = Meeting(title: "Order form review", started: nine, duration: 60, source: "Zoom")
        meeting.attendees = ["Dana Okafor", "Priya Raman"]
        meeting.hear(TranscriptLine(speaker: .them, text: "Thursday works.", start: 2, isFinal: true))
        return meeting
    }

    @Test func theFileKeepsWhoWasInvited() {
        let text = MeetingFile.markdown(for: meeting())
        #expect(text.contains("source: \"Zoom\"\nattendees: \"Dana Okafor, Priya Raman\"\n"))
        #expect(MeetingFile.meeting(from: text)?.attendees == ["Dana Okafor", "Priya Raman"])
    }

    @Test func aMeetingWithNoEventHasNoRow() {
        var plain = meeting()
        plain.attendees = []
        let text = MeetingFile.markdown(for: plain)
        #expect(!text.contains("attendees"))
        #expect(MeetingFile.meeting(from: text)?.attendees == [])
    }

    @Test func invitedNamesAreOfferedUntilTheyAreOnALine() {
        var meeting = meeting()
        #expect(meeting.invitedUnheard == ["Dana Okafor", "Priya Raman"])
        meeting.setName("Dana Okafor", line: meeting.lines[0].id)
        #expect(meeting.invitedUnheard == ["Priya Raman"])
    }

    @Test func theSummaryWriterIsToldWhoWasInvited() {
        let meeting = meeting()
        let asked = Summarizer.request(
            for: meeting.lines, marked: [], invited: meeting.attendees)
        #expect(asked.hasPrefix("Invited, besides Me: Dana Okafor and Priya Raman."))
        #expect(!Summarizer.request(for: meeting.lines, marked: []).contains("Invited"))
    }
}
