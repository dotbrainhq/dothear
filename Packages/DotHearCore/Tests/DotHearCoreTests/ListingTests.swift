import Foundation
import Testing

@testable import DotHearCore

struct ListingTests {
    private func meeting(title: String = "Slack call", source: String? = "Slack", _ said: [(String?, String)]) -> Meeting {
        let lines = said.enumerated().map { index, line in
            TranscriptLine(
                speaker: line.0 == "Me" ? .me : .them, name: line.0 == "Me" ? nil : line.0, text: line.1,
                start: Double(index), isFinal: true)
        }
        return Meeting(title: title, started: .now, duration: 60, source: source, lines: lines)
    }

    @Test func anUntitledCallIsListedByWhoWasOnIt() {
        let one = meeting([("Priya Nair", "Hello there."), ("Me", "Hi.")])
        #expect(one.listedTitle == "Priya Nair")
        let three = meeting([("Priya Nair", "One."), ("Tom Becker", "Two."), ("Ana Ruiz", "Three.")])
        #expect(three.listedTitle == "Priya, Tom and Ana")
    }

    @Test func whoeverSaidMostComesFirstAndTheRestAreCounted() {
        let call = meeting([
            ("Tom Becker", "One."), ("Priya Nair", "Two."), ("Priya Nair", "Three."), ("Ana Ruiz", "Four."),
            ("Luis Ortega", "Five."), ("Dana Okafor", "Six."),
        ])
        #expect(call.people.prefix(2) == ["Priya Nair", "Tom Becker"])
        #expect(call.listedTitle == "Priya, Tom and 3 more")
    }

    @Test func twoPeopleWithOneFirstNameKeepTheirWholeNames() {
        let call = meeting([("Priya Nair", "One."), ("Priya Raman", "Two.")])
        #expect(call.listedTitle == "Priya Nair and Priya Raman")
    }

    @Test func aTitleOfItsOwnIsKept() {
        let named = meeting(title: "Pickup slots", [("Priya Nair", "Hello there.")])
        #expect(named.listedTitle == "Pickup slots")
        let nobody = meeting([(nil, "Hello there."), ("Me", "Hi.")])
        #expect(nobody.listedTitle == "Slack call")
        let noApp = meeting(title: "Meeting", source: nil, [("Priya Nair", "Hello.")])
        #expect(noApp.listedTitle == "Priya Nair")
    }

    @Test func theOpeningIsTheFirstLineWithAFewWords() {
        let call = meeting([("Me", "Okay."), ("Priya Nair", "The form goes live Thursday."), ("Me", "Good to know then.")])
        #expect(call.opening == "The form goes live Thursday.")
        #expect(meeting([("Me", "Okay.")]).opening == nil)
    }

    @Test func theSamePeopleAlwaysGetTheSameColor() {
        let monday = meeting([("Priya Nair", "One."), ("Tom Becker", "Two."), ("Tom Becker", "Three.")])
        let tuesday = meeting(title: "Pickup slots", [("Tom Becker", "Hello."), ("Me", "Hi."), ("Priya Nair", "Yes.")])
        #expect(monday.tint(of: 4) == tuesday.tint(of: 4))
        #expect(monday.tint(of: 4).map { (0..<4).contains($0) } == true)
        #expect(meeting([(nil, "Hello there."), ("Me", "Hi.")]).tint(of: 4) == nil)
        #expect(tuesday.who == "Tom and Priya")
    }

    @Test func aSummarysTopicIsTheTitleUntilTheMeetingHasItsOwn() {
        var call = meeting([("Priya Nair", "The form goes live Thursday."), ("Me", "Good.")])
        #expect(call.wantsTopic)
        call.topic = "Holiday order form"
        #expect(!call.wantsTopic)
        #expect(call.listedTitle == "Holiday order form")
        #expect(call.who == "Priya Nair")
        call.title = "Weekly sync"
        #expect(call.listedTitle == "Weekly sync")
        #expect(MeetingFile.meeting(from: MeetingFile.markdown(for: call))?.topic == "Holiday order form")
    }

    @Test func aNamedCallGivesItsNameToCallsWithMostlyTheSamePeople() {
        let team = [("Priya Nair", "One."), ("Tom Becker", "Two."), ("Ana Ruiz", "Three.")]
        func at(_ day: Double, title: String = "Slack call", carries: Bool = false, _ said: [(String?, String)]) -> Meeting {
            var call = meeting(title: title, said)
            call.started = Date(timeIntervalSince1970: day * 86_400)
            call.carries = carries
            return call
        }
        let first = at(1, team)
        let named = at(8, title: "Weekly catch-up", carries: true, team)
        var fewer = at(15, Array(team.prefix(2)))
        let renamed = at(22, title: "Team sync", carries: true, team)
        let after = at(29, team)
        let oneToOne = at(9, [("Priya Nair", "Hello there."), ("Me", "Hi.")])
        let ownTitle = at(10, title: "Pickup slots", team)
        let quiet = at(11, title: "Planning", team)
        let all = [first, named, fewer, renamed, after, oneToOne, ownTitle, quiet]

        #expect(first.carriedName(from: all) == "Weekly catch-up")
        #expect(fewer.carriedName(from: all) == "Weekly catch-up")
        #expect(after.carriedName(from: all) == "Team sync")
        #expect(oneToOne.carriedName(from: all) == nil)
        #expect(ownTitle.carriedName(from: all) == nil)
        #expect(first.carriedName(from: [first, quiet]) == nil)
        #expect(!oneToOne.canCarry)

        fewer.topic = "Card payments"
        fewer.carried = fewer.carriedName(from: all)
        #expect(fewer.listedTitle == "Weekly catch-up")
        let read = MeetingFile.meeting(from: MeetingFile.markdown(for: named))
        #expect(read?.carries == true)
        #expect(MeetingFile.meeting(from: MeetingFile.markdown(for: fewer))?.carries == false)
    }

    @Test func aTopicIsAFewWordsAndNeverASentence() {
        #expect(Summarizer.topic(in: "Title: \"holiday order form.\"\n") == "Holiday order form")
        #expect(Summarizer.topic(in: "The meeting was about the order form and when it should go live.") == nil)
        #expect(Summarizer.topic(in: "none") == nil)
    }
}
