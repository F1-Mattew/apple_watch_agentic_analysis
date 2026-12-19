import Foundation
import Testing
@testable import Core

// Values from a real Series 8 session (watchOS 26.6.1).
private let start = Date(timeIntervalSinceReferenceDate: 819_395_726)
private let clock = SessionClock(startDate: start, uptimeAtStart: 586.67)

@Test func uptimeTimestampsAreRelativeToStart() {
    #expect(abs(clock.time(motionTimestamp: 596.67) - 10) < 1e-6)
}

@Test func referenceDateTimestampsAreRelativeToStart() {
    #expect(abs(clock.time(motionTimestamp: 819_395_736) - 10) < 1e-6)
}

@Test func readingsBeforeStartAreDropped() {
    #expect(clock.time(date: start.addingTimeInterval(-28)) == nil)
    #expect(clock.time(date: start.addingTimeInterval(5)) == 5)
}
