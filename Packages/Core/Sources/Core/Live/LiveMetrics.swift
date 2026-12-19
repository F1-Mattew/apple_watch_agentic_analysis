import Foundation

/// Streaming version of `threshold_events`: reports an event when the value
/// drops back below the threshold after staying above long enough.
public struct ThresholdDetector: Sendable {
    public var threshold: Double
    public var minDuration: Double
    public var maxDuration: Double
    private var start: Double?

    public init(threshold: Double, minDuration: Double, maxDuration: Double = .infinity) {
        self.threshold = threshold
        self.minDuration = minDuration
        self.maxDuration = maxDuration
    }

    /// Returns the event's duration when one just ended.
    public mutating func feed(time: Double, value: Double) -> Double? {
        if value > threshold {
            if start == nil { start = time }
            return nil
        }
        guard let s = start else { return nil }
        start = nil
        let d = time - s
        return d >= minDuration && d <= maxDuration ? d : nil
    }
}

/// Something worth a haptic during the session.
public enum LiveEvent: Equatable, Sendable {
    case sprint
    case jump(height: Double)
    case heartRateHigh(bpm: Double)
}

/// Values computed while recording. Same thresholds as the default cards.
public struct LiveMetrics: Equatable, Sendable {
    public var heartRate: Double?
    public var speed: Double?
    public var topSpeed: Double = 0
    public var distance: Double = 0
    public var sprints = 0
    public var jumps = 0
    public var bestJump: Double = 0
    public var marks = 0

    public init() {}
}

/// Feeds samples into `LiveMetrics`. Not thread-safe: see `LiveTracker`.
public struct LiveCalculator: Sendable {
    public private(set) var metrics = LiveMetrics()
    /// Buzz above this heart rate. nil = off.
    public var heartRateLimit: Double?

    // football-sprints: above 5.5 m/s for 1 s.
    private var sprint = ThresholdDetector(threshold: 5.5, minDuration: 1)
    // free_fall: below 0.35 g for 0.12 to 1.2 s. Fed with -g so "above" works.
    private var flight = ThresholdDetector(threshold: -0.35, minDuration: 0.12, maxDuration: 1.2)
    private var lastFix: (time: Double, speed: Double)?
    private var heartRateAlerted = false

    public init(heartRateLimit: Double? = nil) {
        self.heartRateLimit = heartRateLimit
    }

    public mutating func feed(_ kind: SensorKind, _ samples: [Sample]) -> [LiveEvent] {
        switch kind {
        case .heartRate: return samples.compactMap { heartRate($0.values[0]) }
        case .location: return samples.compactMap { location($0) }
        case .deviceMotion: return samples.compactMap { motion($0) }
        default: return []
        }
    }

    public mutating func setMarks(_ count: Int) {
        metrics.marks = count
    }

    private mutating func heartRate(_ bpm: Double) -> LiveEvent? {
        metrics.heartRate = bpm
        guard let limit = heartRateLimit else { return nil }
        // 5 bpm margin so it does not buzz on every beat around the limit.
        if bpm > limit, !heartRateAlerted {
            heartRateAlerted = true
            return .heartRateHigh(bpm: bpm)
        }
        if bpm < limit - 5 { heartRateAlerted = false }
        return nil
    }

    private mutating func location(_ s: Sample) -> LiveEvent? {
        // values: lat, lon, alt, hAcc, vAcc, speed, course, speedAcc. Speed < 0 = unknown.
        let v = s.values[5]
        guard v >= 0, s.values[3] >= 0, s.values[3] < 50 else { return nil }
        metrics.speed = v
        metrics.topSpeed = max(metrics.topSpeed, v)
        if let last = lastFix, s.time > last.time, s.time - last.time < 10 {
            metrics.distance += (v + last.speed) / 2 * (s.time - last.time)
        }
        lastFix = (s.time, v)
        if sprint.feed(time: s.time, value: v) != nil {
            metrics.sprints += 1
            return .sprint
        }
        return nil
    }

    private mutating func motion(_ s: Sample) -> LiveEvent? {
        // Total acceleration = gravity + user acceleration, in g.
        let v = s.values
        guard v.count >= 13 else { return nil }
        let g = ((v[7] + v[10]) * (v[7] + v[10]) + (v[8] + v[11]) * (v[8] + v[11]) + (v[9] + v[12]) * (v[9] + v[12])).squareRoot()
        guard let t = flight.feed(time: s.time, value: -g) else { return nil }
        let height = 9.81 * t * t / 8
        metrics.jumps += 1
        metrics.bestJump = max(metrics.bestJump, height)
        return .jump(height: height)
    }
}

/// Thread-safe wrapper: sensors feed it from their queues, the UI reads `metrics`.
public final class LiveTracker: @unchecked Sendable {
    private var calculator: LiveCalculator
    private let lock = NSLock()
    private let onEvent: @Sendable (LiveEvent) -> Void

    public init(heartRateLimit: Double?, onEvent: @escaping @Sendable (LiveEvent) -> Void) {
        calculator = LiveCalculator(heartRateLimit: heartRateLimit)
        self.onEvent = onEvent
    }

    public func feed(_ kind: SensorKind, _ samples: [Sample]) {
        lock.lock()
        let events = calculator.feed(kind, samples)
        lock.unlock()
        events.forEach(onEvent)
    }

    public var metrics: LiveMetrics {
        lock.lock()
        defer { lock.unlock() }
        return calculator.metrics
    }

    public func setMarks(_ count: Int) {
        lock.lock()
        calculator.setMarks(count)
        lock.unlock()
    }
}
