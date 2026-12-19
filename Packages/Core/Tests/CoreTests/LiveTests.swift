import Foundation
import Testing
@testable import Core

/// Device motion sample with gravity on z and no user acceleration, scaled to `g`.
private func motion(_ t: Double, g: Double) -> Sample {
    Sample(time: t, values: [0, 0, 0, 1, 0, 0, 0, 0, 0, -g, 0, 0, 0])
}

private func fix(_ t: Double, speed: Double) -> Sample {
    Sample(time: t, values: [48.85, 2.35, 35, 5, 5, speed, 90, 0.5])
}

@Test func thresholdDetector() {
    var d = ThresholdDetector(threshold: 1, minDuration: 2)
    #expect(d.feed(time: 0, value: 2) == nil)
    #expect(d.feed(time: 1, value: 2) == nil)
    #expect(d.feed(time: 3, value: 0) == 3)
    // Too short.
    #expect(d.feed(time: 4, value: 2) == nil)
    #expect(d.feed(time: 5, value: 0) == nil)
}

@Test func liveSprintsAndDistance() {
    var c = LiveCalculator()
    // 10 s at 3 m/s, 3 s at 7 m/s, 5 s at 3 m/s: one sprint.
    let speeds = [Double](repeating: 3, count: 10) + [7, 7, 7] + [Double](repeating: 3, count: 5)
    var events: [LiveEvent] = []
    for (t, v) in speeds.enumerated() { events += c.feed(.location, [fix(Double(t), speed: v)]) }
    #expect(events == [.sprint])
    #expect(c.metrics.sprints == 1)
    #expect(c.metrics.topSpeed == 7)
    #expect(abs(c.metrics.distance - 63) < 0.01)
}

@Test func liveJumps() {
    var c = LiveCalculator()
    var events: [LiveEvent] = []
    // 100 Hz, 1 g with a 0.5 s flight near 0 g.
    for i in 0..<300 {
        let t = Double(i) / 100
        events += c.feed(.deviceMotion, [motion(t, g: (1.0..<1.5).contains(t) ? 0.05 : 1)])
    }
    #expect(c.metrics.jumps == 1)
    guard case .jump(let h) = events.first else { Issue.record("no jump"); return }
    #expect(abs(h - 0.31) < 0.02)
}

@Test func liveHeartRateAlertOnce() {
    var c = LiveCalculator(heartRateLimit: 170)
    let bpm: [Double] = [150, 172, 175, 168, 171, 160, 172]
    let events = bpm.enumerated().flatMap { c.feed(.heartRate, [Sample(time: Double($0), values: [$1])]) }
    // Buzzes at 172, again only after dropping below 165.
    #expect(events == [.heartRateHigh(bpm: 172), .heartRateHigh(bpm: 172)])
    #expect(c.metrics.heartRate == 172)
}

@Test func liveFieldFormat() {
    var m = LiveMetrics()
    m.distance = 3210
    m.bestJump = 0.42
    #expect(LiveField.elapsed.format(m, elapsed: 724) == "12:04")
    #expect(LiveField.elapsed.format(m, elapsed: 3725) == "1:02:05")
    #expect(LiveField.distance.format(m, elapsed: 0) == "3.21 km")
    #expect(LiveField.bestJump.format(m, elapsed: 0) == "42 cm")
    #expect(LiveField.heartRate.format(m, elapsed: 0) == "-- bpm")
    #expect(!LiveField.available(for: .basketball).contains(.sprints))
}
