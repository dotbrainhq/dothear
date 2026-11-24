import Testing

@testable import DotHearCore

/// Huddles written down from a real Slack call (2026-11-23): six people in the grid, with
/// the huddle in its own window.
@Suite struct SlackReaderTests {
    private typealias Part = SlackReader.Part

    private func tile(_ name: String, id: String, speaking: Bool = false) -> Part {
        let mark = speaking ? ["p-huddle_peer_tile__overlay--active_speaker"] : []
        return Part(role: "AXCell", identifier: "huddle-grid-gridcell-\(id)", classes: ["p-huddle_peer_tile"], parts: [
            Part(parts: [Part(classes: ["p-calls_video", "p-huddle_peer_tile__video"])]),
            Part(classes: ["p-huddle_peer_tile__mic_overlay"] + mark),
            Part(classes: ["p-huddle_peer_tile__name_overlay", "p-huddle_peer_tile__name_overlay--unmuted"] + mark, parts: [
                Part(classes: ["micIcon__XE9Cj"]), Part(role: "AXStaticText", value: name),
            ]),
        ])
    }

    /// Your own tile carries a button with no name written on it.
    private var own: Part {
        Part(role: "AXCell", identifier: "huddle-grid-gridcell-self_U01AB2CD3EF", classes: ["p-huddle_peer_tile"], parts: [
            Part(classes: ["p-huddle_peer_tile__mic_overlay"]),
            Part(role: "AXButton", classes: ["p-huddle_peer_tile__name_overlay"]),
        ])
    }

    private func grid(_ rows: [[Part]]) -> Part {
        Part(role: "AXTable", classes: ["p-huddle_grid_component"], parts: [
            Part(classes: ["p-huddle_grid_component__grid"], parts: rows.map {
                Part(role: "AXRow", classes: ["p-bp__grid_row"], parts: $0)
            })
        ])
    }

    @Test func theMarkedTileIsWhoIsSpeaking() {
        let look = SlackReader.look(at: grid([
            [own, tile("Priya Nair", id: "5e07_U030", speaking: true), tile("Tom Becker", id: "cf7b_U1J7")],
            [tile("Ana Ruiz", id: "2280_UD7T")],
        ]))
        #expect(look == SpeakerLook(app: "Slack", speaking: ["Priya Nair"], tiles: 3))
    }

    @Test func nobodyMarkedNamesNobody() {
        let look = SlackReader.look(at: grid([[own, tile("Priya Nair", id: "5e07_U030")]]))
        #expect(look == SpeakerLook(app: "Slack", speaking: [], tiles: 1))
    }

    @Test func twoPeopleTalkingAreBothRead() {
        let look = SlackReader.look(at: grid([[
            tile("Priya Nair", id: "5e07_U030", speaking: true), tile("Tom Becker", id: "cf7b_U1J7", speaking: true),
        ]]))
        #expect(look?.speaking == ["Priya Nair", "Tom Becker"])
    }

    @Test func yourOwnTileIsNeverNamedOrCounted() {
        var mine = tile("Alex", id: "self_U01AB2CD3EF", speaking: true)
        mine.parts.append(Part(role: "AXStaticText", value: "Alex"))
        let look = SlackReader.look(at: grid([[mine, tile("Priya Nair", id: "5e07_U030")]]))
        #expect(look == SpeakerLook(app: "Slack", speaking: [], tiles: 1))
    }

    @Test func aloneInTheHuddleThereIsNoCall() {
        #expect(SlackReader.look(at: grid([[own]])) == nil)
    }

    @Test func theSamePersonShownTwiceCountsOnce() {
        let priya = tile("Priya Nair", id: "5e07_U030", speaking: true)
        let look = SlackReader.look(at: Part(parts: [grid([[own, priya]]), grid([[priya]])]))
        #expect(look == SpeakerLook(app: "Slack", speaking: ["Priya Nair"], tiles: 1))
    }
}
