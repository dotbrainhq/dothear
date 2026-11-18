import Foundation
import Testing

@testable import DotHearCore

struct PersonalDataTests {
    @Test func swapsContactDetailsAndPutsThemBack() {
        var data = PersonalData()
        let said = "Send the draft to priya.nair@example.com or call +31 6 1234 5678."
        let hidden = data.hide(said)
        #expect(hidden == "Send the draft to Email 1 or call Phone 1.")
        #expect(data.restore(hidden) == said)
    }

    @Test func swapsNamesTheTaggerFinds() {
        var data = PersonalData()
        let said = "Priya Nair will call Acme Foods in Rotterdam on Thursday about the pickup times."
        let hidden = data.hide(said)
        #expect(!hidden.contains("Priya"))
        #expect(!hidden.contains("Rotterdam"))
        #expect(hidden.contains("Person 1"))
        #expect(hidden.contains("Place 1"))
        #expect(data.restore(hidden) == said)
    }

    @Test func sameValueGetsTheSameStandIn() {
        var data = PersonalData()
        let first = data.hide("Write to a@example.com today.")
        let second = data.hide("Then b@example.com, and A@example.com again.")
        #expect(first == "Write to Email 1 today.")
        #expect(second == "Then Email 2, and Email 1 again.")
    }

    @Test func knownPeopleAreSwappedEvenInLowercase() {
        var data = PersonalData(people: ["Zofia"])
        #expect(data.hide("ask zofia about it") == "ask Person 1 about it")
    }

    @Test func onlyRealCardNumbersAreSwapped() {
        var data = PersonalData()
        #expect(data.hide("Card 4242 4242 4242 4242 was charged.") == "Card Card 1 was charged.")
        #expect(PersonalData.isCardNumber("4242 4242 4242 4242"))
        #expect(!PersonalData.isCardNumber("4242 4242 4242 4243"))
        #expect(!PersonalData.isCardNumber("1234"))
    }

    @Test func restoreKeepsTenApartFromOne() {
        var data = PersonalData()
        let addresses = (1...10).map { "p\($0)@example.com" }
        _ = data.hide(addresses.joined(separator: " "))
        #expect(data.restore("Email 10 and Email 1, email 2.") == "p10@example.com and p1@example.com, p2@example.com.")
    }

    @Test func privateWriterHidesTheTextNotTheRules() async throws {
        struct Echo: Writing {
            let name = "Echo"
            let sendsTo: String? = "Nowhere"
            let roomForText = 1000
            let isSmall = false
            func write(rules: String, text: String) async throws -> String { rules + "|" + text }
        }
        let answer = try await PrivateWriter(Echo()).write(
            rules: "Write to x@example.com style", text: "Mail y@example.com")
        // What came back was restored, so the test reads the middle through a second writer.
        #expect(answer == "Write to x@example.com style|Mail y@example.com")
        struct Seen: Writing {
            let name = "Seen"
            let sendsTo: String? = "Nowhere"
            let roomForText = 1000
            let isSmall = false
            func write(rules: String, text: String) async throws -> String {
                text.contains("@") ? "leaked" : "hidden"
            }
        }
        #expect(try await PrivateWriter(Seen()).write(rules: "", text: "Mail y@example.com") == "hidden")
    }

    @Test func jsonForAnAgentKeepsIdsAndHidesText() throws {
        let json = Data(#"{"id":"2026-11-18 a@example.com","lines":[{"text":"Mail a@example.com"}],"n":3}"#.utf8)
        let hidden = String(decoding: PersonalData.hidden(inJSON: json), as: UTF8.self)
        #expect(hidden == #"{"id":"2026-11-18 a@example.com","lines":[{"text":"Mail Email 1"}],"n":3}"#)
    }
}
