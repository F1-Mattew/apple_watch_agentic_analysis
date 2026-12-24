/// Counters used to check a recording has no holes.
public struct StreamStats: Codable, Equatable, Sendable {
    public var sampleCount = 0
    public var firstTime: Double?
    public var lastTime: Double?
    /// Longest pause between two samples, in seconds.
    public var maxGap: Double = 0
    /// Pauses longer than `gapThreshold`.
    public var gapCount = 0
    public var bytes = 0

    public init() {}

    /// Mean rate in Hz over the stream's lifetime.
    public var meanHz: Double {
        guard let first = firstTime, let last = lastTime, last > first else { return 0 }
        return Double(sampleCount - 1) / (last - first)
    }

    mutating func add(time: Double, gapThreshold: Double?, afterPause: Bool = false) {
        if let last = lastTime {
            let gap = time - last
            if !afterPause { maxGap = Swift.max(maxGap, gap) }
            if !afterPause, let gapThreshold, gap > gapThreshold { gapCount += 1 }
        } else {
            firstTime = time
        }
        lastTime = time
        sampleCount += 1
    }
}
