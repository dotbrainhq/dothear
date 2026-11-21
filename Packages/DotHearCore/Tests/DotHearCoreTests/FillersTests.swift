import Foundation
import Testing

@testable import DotHearCore

@Suite struct FillersTests {
    @Test(arguments: [
        ("Um, so the, uh, the first shipment is ready, but the labels are, um, still at the printer.",
            "So the first shipment is ready, but the labels are still at the printer."),
        ("Friday, I think. Er, Friday morning, if the umbrella order ships with it.",
            "Friday, I think. Friday morning, if the umbrella order ships with it."),
        ("Ah, that works. Like, we only need them by Monday.", "That works. Like, we only need them by Monday."),
        ("Uh so this is a test. Uh text paste I'm pasting.", "So this is a test. Text paste I'm pasting."),
        ("We went to the, um. Then we left.", "We went to the. Then we left."),
        ("Okay. When do you expect them?", "Okay. When do you expect them?"),
        ("The hummus error is ahead of the umbrella.", "The hummus error is ahead of the umbrella."),
    ])
    func soundsAreLeftOutAndWordsStay(heard: String, kept: String) {
        #expect(Fillers.clean(heard) == kept)
    }

    @Test(arguments: [
        "He went to the ER last night.", "The gap is 5 mm wide.", "Nice day, eh?", "Hmm?",
        "Uh huh, that works.", "Uh oh, the build failed.", "Mm hmm.", "Uh uh, not that one.",
        "Ah ha, there it is.", "Uh-huh.", "Mm-hmm, go on.", "We met Um Kulthum fans there.",
        "I asked Ah Meng about it.", "She said \"um\" a lot.",
    ])
    func whatCouldBeAWordStays(heard: String) {
        #expect(Fillers.clean(heard) == heard)
    }

    @Test func onlySmallWordsSaidAgainAreWrittenOnce() {
        #expect(Fillers.clean("I, um, I think so.") == "I think so.")
        #expect(Fillers.clean("It is what it is, um, is that okay?") == "It is what it is is that okay?")
        #expect(Fillers.clean("So um uh the thing er works.") == "So the thing works.")
    }

    @Test func aLineOfOnlySoundsIsNothing() {
        #expect(Fillers.clean("Uh, hmm.") == nil)
        #expect(Fillers.clean("Um.") == nil)
    }

    @Test func aSoundThatAnswersAQuestionStays() {
        #expect(Fillers.clean("Mhm.", afterQuestion: true) == "Mhm.")
        #expect(Fillers.clean("Uh.", afterQuestion: true) == nil)
        #expect(Fillers.clean("Mhm.") == nil)
    }

    @Test func otherLanguagesAreLeftAsHeard() {
        #expect(!Fillers.isEnglish("Um zehn Uhr treffen wir uns am Bahnhof und fahren dann zusammen in die Stadt."))
        #expect(Fillers.isEnglish("So the first shipment is ready, but the labels are still at the printer."))
        #expect(Fillers.isEnglish("Um, okay.", short: true))
        #expect(!Fillers.isEnglish("Um zehn.", short: false))
        #expect(!Fillers.isEnglish("Um zehn.", short: true))
        #expect(!Fillers.isEnglish("Er ist da.", short: true))
        #expect(Fillers.isEnglish("Er, Friday morning.", short: true))
    }

    @Test func aMeetingLeavesThemOutOnlyWhenAsked() {
        var meeting = Meeting(title: "Call", started: .now)
        meeting.hear(TranscriptLine(speaker: .them, text: "Um, the first shipment is ready for the long road north today.", start: 1, isFinal: true))
        #expect(meeting.lines.map(\.text) == ["Um, the first shipment is ready for the long road north today."])

        meeting = Meeting(title: "Call", started: .now)
        meeting.leavesOutFillers = true
        meeting.hear(TranscriptLine(speaker: .them, text: "Um, the first shipment is ready for the long road north today.", start: 1, isFinal: true))
        #expect(meeting.lines.map(\.text) == ["The first shipment is ready for the long road north today."])
    }

    @Test func aMarkOnALineLeftOutMovesToTheNextLine() {
        var meeting = Meeting(title: "Call", started: .now)
        meeting.leavesOutFillers = true
        meeting.hear(TranscriptLine(speaker: .them, text: "The first shipment is ready for the long road north today.", start: 1, isFinal: true))
        let sound = TranscriptLine(speaker: .them, text: "Well", start: 5, isFinal: false)
        meeting.hear(sound)
        meeting.markLatest()
        meeting.hear(TranscriptLine(id: sound.id, speaker: .them, text: "Uh, hmm.", start: 5, isFinal: true))
        #expect(meeting.lines.count == 1)
        #expect(meeting.markedLines.isEmpty)
        meeting.hear(TranscriptLine(speaker: .them, text: "Friday morning, I think.", start: 8, isFinal: true))
        #expect(meeting.markedLines.map(\.text) == ["Friday morning, I think."])
    }
}
