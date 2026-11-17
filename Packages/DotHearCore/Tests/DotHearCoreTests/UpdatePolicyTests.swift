import Foundation
import Testing

@testable import DotHearCore

@Suite struct UpdatePolicyTests {
    private func policy(
        isSetUp: Bool = true, wanted: Bool? = nil, isLocked: Bool = false, launches: Int = 2
    ) -> UpdatePolicy {
        UpdatePolicy(isSetUp: isSetUp, wanted: wanted, isLocked: isLocked, launches: launches)
    }

    @Test func nothingIsCheckedBeforeThePersonSaysYes() {
        #expect(!policy(wanted: nil).allows(.scheduled))
        #expect(!policy(wanted: false).allows(.scheduled))
        #expect(policy(wanted: true).allows(.scheduled))
    }

    @Test func aCheckByHandWorksWithAutomaticChecksOff() {
        #expect(policy(wanted: nil).allows(.byHand))
        #expect(policy(wanted: false).allows(.byHand))
    }

    @Test func theLockStopsEveryCheck() {
        let locked = policy(wanted: true, isLocked: true)
        #expect(!locked.allows(.scheduled))
        #expect(!locked.allows(.byHand))
        #expect(!locked.checksAutomatically)
    }

    @Test func theChoiceComesBackWhenTheLockIsOff() {
        var policy = policy(wanted: true, isLocked: true)
        #expect(policy.wanted == true)
        policy.isLocked = false
        #expect(policy.checksAutomatically)
    }

    @Test func theQuestionComesOnceFromTheSecondLaunch() {
        #expect(!policy(launches: 1).shouldAsk)
        #expect(policy(launches: 2).shouldAsk)
        #expect(policy(launches: 9).shouldAsk)
        #expect(!policy(wanted: false, launches: 2).shouldAsk)
        #expect(!policy(wanted: true, launches: 2).shouldAsk)
    }

    @Test func theQuestionWaitsWhileTheLockIsOn() {
        #expect(!policy(isLocked: true).shouldAsk)
    }

    @Test func aBuildThatIsNotSetUpNeverChecksOrAsks() {
        let bare = policy(isSetUp: false, wanted: true)
        #expect(!bare.allows(.scheduled))
        #expect(!bare.allows(.byHand))
        #expect(!policy(isSetUp: false).shouldAsk)
    }

    @Test func aBuildIsSetUpOnlyWithAFeedAndAKey() {
        #expect(UpdatePolicy.isSetUp(feed: "https://dothear.com/appcast.xml", key: "abc="))
        #expect(!UpdatePolicy.isSetUp(feed: "", key: "abc="))
        #expect(!UpdatePolicy.isSetUp(feed: "https://dothear.com/appcast.xml", key: ""))
        #expect(!UpdatePolicy.isSetUp(feed: "https://dothear.com/appcast.xml", key: "  "))
        #expect(!UpdatePolicy.isSetUp(feed: nil, key: nil))
        #expect(!UpdatePolicy.isSetUp(feed: "http://dothear.com/appcast.xml", key: "abc="))
        #expect(!UpdatePolicy.isSetUp(feed: "appcast.xml", key: "abc="))
    }

    @Test func eachCheckIsCountedInTheConnectionsList() throws {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "dothear-updates-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let log = ConnectionLog(file: file)
        log.noteUpdateCheck(at: Date(timeIntervalSince1970: 100))
        log.noteUpdateCheck(at: Date(timeIntervalSince1970: 200))
        let entry = try #require(log.entries().first)
        #expect(log.entries().count == 1)
        #expect(entry.through == "Update check")
        #expect(entry.to == "dothear.com")
        #expect(entry.times == 2)
        #expect(entry.last == Date(timeIntervalSince1970: 200))
    }
}
