import Foundation

/// Converts sensor timestamps to seconds since session start.
public struct SessionClock: Sendable {
    public let startDate: Date
    /// Device uptime when the session started.
    public let uptimeAtStart: TimeInterval

    public init(startDate: Date, uptimeAtStart: TimeInterval) {
        self.startDate = startDate
        self.uptimeAtStart = uptimeAtStart
    }

    /// Core Motion timestamps are device uptime, but the barometer on watchOS 26
    /// returns seconds since 2001. Use the clock closest to the session start.
    public func time(motionTimestamp t: TimeInterval) -> Double {
        let fromUptime = t - uptimeAtStart
        let fromDate = t - startDate.timeIntervalSinceReferenceDate
        return abs(fromUptime) <= abs(fromDate) ? fromUptime : fromDate
    }

    /// `nil` when the reading is older than the session (e.g. a cached GPS fix).
    public func time(date: Date) -> Double? {
        let t = date.timeIntervalSince(startDate)
        return t >= 0 ? t : nil
    }
}
