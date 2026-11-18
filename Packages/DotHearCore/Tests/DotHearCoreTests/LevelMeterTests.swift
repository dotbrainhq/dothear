import Testing

@testable import DotHearCore

@Suite struct LevelMeterTests {
    @Test func silenceIsTheFirstFrame() {
        #expect(LevelMeter.frame(for: 0) == 1)
        #expect(LevelMeter.frame(for: 0.25) == 2)
        #expect(LevelMeter.frame(for: 0.8) == 3)
    }

    @Test func keepsTheLoudestMomentUntilLookedAt() {
        let meter = LevelMeter()
        meter.heard([Float](repeating: 0.1, count: 160))
        meter.heard([Float](repeating: 0.001, count: 160))
        #expect(meter.take() > 0.4)
        #expect(meter.take() == 0)
    }
}
