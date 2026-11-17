import Testing

@testable import DotHearCore

@Suite struct FirstRunTests {
    @Test func allowingEverythingWalksAllFiveSteps() {
        var run = FirstRun()
        #expect(run.step == .welcome)
        run.begin()
        #expect(run.step == .microphone)
        run.answer(.allowed)
        #expect(run.step == .systemAudio)
        run.answer(.allowed)
        #expect(run.step == .speechModel)
        run.modelBecameReady()
        run.continueFromModel()
        #expect(run.step == .tryIt)
        #expect(run.canHearMe && run.canHearThem)
        run.finish()
        #expect(run.isFinished)
    }

    @Test func refusedStaysOnTheScreenUntilNotNow() {
        var run = FirstRun()
        run.begin()
        run.answer(.refused)
        #expect(run.step == .microphone)
        #expect(run.microphone == .refused)
        run.answer(.later)
        #expect(run.step == .systemAudio)
        #expect(!run.canHearMe)
    }

    @Test func refusedThenAllowedInSystemSettingsMovesOn() {
        var run = FirstRun()
        run.begin()
        run.answer(.allowed)
        run.answer(.refused)
        #expect(run.step == .systemAudio)
        run.answer(.allowed)
        #expect(run.step == .speechModel)
        #expect(run.canHearThem)
    }

    @Test func notNowMovesOnWithoutThePermission() {
        var run = FirstRun()
        run.begin()
        run.answer(.later)
        run.answer(.later)
        #expect(run.step == .speechModel)
        #expect(!run.canHearMe && !run.canHearThem)
    }

    @Test func permissionsAlreadyAllowedAreNotAskedAgain() {
        var run = FirstRun(microphone: .allowed, systemAudio: .allowed)
        run.begin()
        #expect(run.step == .speechModel)

        var micOnly = FirstRun(microphone: .allowed)
        micOnly.begin()
        #expect(micOnly.step == .systemAudio)
    }

    @Test func continueWaitsForTheModel() {
        var run = FirstRun(microphone: .allowed, systemAudio: .allowed)
        run.begin()
        run.continueFromModel()
        #expect(run.step == .speechModel)
        run.modelBecameReady()
        run.continueFromModel()
        #expect(run.step == .tryIt)
    }

    @Test func finishOnlyWorksOnTheLastStep() {
        var run = FirstRun()
        run.finish()
        #expect(!run.isFinished)
    }

    @Test func progressRowShowsDoneSkippedCurrentAndUpcoming() {
        var run = FirstRun()
        run.begin()
        #expect(run.mark(for: .microphone) == .current)
        #expect(run.mark(for: .systemAudio) == .upcoming)
        run.answer(.later)
        run.answer(.allowed)
        #expect(run.mark(for: .microphone) == .skipped)
        #expect(run.mark(for: .systemAudio) == .done)
        #expect(run.mark(for: .speechModel) == .current)
        #expect(run.mark(for: .tryIt) == .upcoming)
    }
}
