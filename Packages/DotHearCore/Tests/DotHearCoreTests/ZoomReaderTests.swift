import Testing

@testable import DotHearCore

/// Windows written down from a real Zoom call (7.x, 2026-11-18): two people, gallery and
/// speaker view, the page before joining, and a meeting with nobody else in it.
@Suite struct ZoomReaderTests {
    private typealias Part = ZoomReader.Part

    private func tile(_ name: String, _ state: String = "Computer audio unmuted, Video on") -> Part {
        Part(role: "AXTabGroup", description: "\(name), \(state)", parts: [
            Part(role: "AXImage"), Part(role: "AXButton", description: name),
        ])
    }

    private func window(_ parts: [Part]) -> Part {
        Part(role: "AXWindow", identifier: ZoomReader.meetingWindow, parts: parts + [
            Part(role: "AXButton", description: "Mute my audio", identifier: "audio"),
            Part(role: "AXButton", description: "End", identifier: "leave"),
        ])
    }

    private func gallery(_ tiles: [Part]) -> Part {
        Part(role: "AXTabGroup", description: "Gallery view", parts: tiles)
    }

    private func list(_ rows: [String]) -> Part {
        Part(role: "AXScrollArea", parts: [
            Part(role: "AXOutline", description: "Participants list", parts: rows.map { row in
                Part(role: "AXRow", parts: [Part(role: "AXCell", parts: [Part(role: "AXStaticText", value: row)])])
            })
        ])
    }

    @Test func inGalleryViewTheLastTileIsWhoSpoke() {
        let look = ZoomReader.look(at: window([gallery([tile("Alex"), tile("Priya Nair")])]))
        #expect(look == SpeakerLook(app: "Zoom", speaking: ["Priya Nair"], tiles: 1))
    }

    private func profileTile(_ name: String, apostrophe: String = "'") -> Part {
        Part(role: "AXTabGroup", description: "\(name), Computer audio unmuted, Video on", parts: [
            Part(role: "AXImage"), Part(role: "AXButton", description: "View \(name)\(apostrophe)s profile"),
        ])
    }

    /// Seen on a seven-person call on 2026-12-01: for someone with a Zoom profile the
    /// button on the tile reads "View Hana Reed's profile".
    @Test func aProfileButtonGivesTheNameAlone() {
        let look = ZoomReader.look(at: window([gallery([tile("Priya Nair"), profileTile("Hana Reed")])]))
        #expect(look?.speaking == ["Hana Reed"])
    }

    @Test func aProfileButtonOnATileThatSaysNothingGivesTheNameAlone() {
        let bare = Part(role: "AXTabGroup", parts: [
            Part(role: "AXImage"), Part(role: "AXButton", description: "View Leo Marsh's profile"),
        ])
        let look = ZoomReader.look(at: window([gallery([tile("Priya Nair"), bare])]))
        #expect(look?.speaking == ["Leo Marsh"])
    }

    @Test func yourOwnProfileButtonStillNamesNobody() {
        let look = ZoomReader.look(at: window([
            gallery([tile("Priya Nair"), profileTile("Alex", apostrophe: "\u{2019}")]),
            list(["Alex (Host, me)", "Priya Nair"]),
        ]))
        #expect(look == SpeakerLook(app: "Zoom", speaking: [], tiles: 1))
    }

    @Test func theTilesChangePlacesWhenSomeoneElseSpeaks() {
        let look = ZoomReader.look(at: window([gallery([tile("Priya Nair"), tile("Tom Becker")])]))
        #expect(look?.speaking == ["Tom Becker"])
    }

    @Test func aMutedLastTileNamesNobody() {
        let muted = tile("Priya Nair", "Computer audio muted, Video on")
        let look = ZoomReader.look(at: window([gallery([tile("Alex"), muted])]))
        #expect(look == SpeakerLook(app: "Zoom", speaking: [], tiles: 1))
    }

    @Test func yourOwnTileNamesNobodyWhenTheListShowsWhoYouAre() {
        let look = ZoomReader.look(at: window([
            gallery([tile("Priya Nair"), tile("Alex")]),
            list(["Alex (Host, me)", "Priya Nair"]),
        ]))
        #expect(look == SpeakerLook(app: "Zoom", speaking: [], tiles: 1))
    }

    @Test func inSpeakerViewTheLargeTileIsWhoSpoke() {
        let strip = Part(role: "AXTabGroup", description: "video thumbnail", parts: [tile("Alex"), tile("Tom Becker")])
        let look = ZoomReader.look(at: window([tile("Priya Nair"), strip]))
        #expect(look == SpeakerLook(app: "Zoom", speaking: ["Priya Nair"], tiles: 2))
    }

    @Test func aloneInTheMeetingIsNoCall() {
        #expect(ZoomReader.look(at: window([tile("Alex")])) == nil)
    }

    @Test func thePageBeforeJoiningIsNoCall() {
        let preview = Part(role: "AXTabGroup", parts: [
            Part(role: "AXButton", description: "Video, turn off, currently on", identifier: "Video"),
            Part(role: "AXButton", description: "Audio, turn off, currently unmuted", identifier: "Audio"),
            Part(role: "AXButton", description: "Backgrounds"),
        ])
        #expect(ZoomReader.look(at: window([preview, Part(role: "AXButton", description: "Start")])) == nil)
    }
}
