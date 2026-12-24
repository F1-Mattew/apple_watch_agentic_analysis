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
    /// Snow: going up, sensors can rest.
    case liftStarted
    /// Snow: going down, record everything.
    case descentStarted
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
    // Snow only.
    public var phase: SnowPhase = .waiting
    /// Every run so far, the current one included.
    public var runs: [SnowRun] = []

    public init() {}

    /// Meters down over all runs.
    public var drop: Double { runs.reduce(0) { $0 + $1.drop } }
    /// Longest jump in seconds.
    public var bestAir: Double { runs.map(\.bestAir).max() ?? 0 }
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
    private var snow: SnowTracker?
    private var lastFix: (time: Double, speed: Double)?
    private var heartRateAlerted = false

    public init(heartRateLimit: Double? = nil, snow: Bool = false) {
        self.heartRateLimit = heartRateLimit
        if snow {
            self.snow = SnowTracker()
            flight = SnowTracker.airDetector()
        }
    }

    public mutating func feed(_ kind: SensorKind, _ samples: [Sample]) -> [LiveEvent] {
        switch kind {
        case .heartRate: return samples.compactMap { heartRate($0.values[0]) }
        case .location: return samples.compactMap { location($0) }
        case .deviceMotion: return samples.compactMap { motion($0) }
        case .altitude where snow != nil: return samples.compactMap { altitude($0) }
        default: return []
        }
    }

    public mutating func setMarks(_ count: Int) {
        metrics.marks = count
    }

    /// Pause or resume by hand (snow).
    public mutating func setPaused(_ paused: Bool) {
        if paused { snow?.pause() } else { snow?.resume() }
        updateSnow()
    }

    public mutating func finish() {
        snow?.finish()
        updateSnow()
    }

    private mutating func altitude(_ s: Sample) -> LiveEvent? {
        let event = snow?.altitude(time: s.time, s.values[0])
        updateSnow()
        switch event {
        case .liftStarted: return .liftStarted
        case .descentStarted: return .descentStarted
        case nil: return nil
        }
    }

    private mutating func updateSnow() {
        guard let snow else { return }
        metrics.phase = snow.phase
        metrics.runs = snow.allRuns
        metrics.topSpeed = metrics.runs.map(\.topSpeed).max() ?? 0
        // GPS is off outside of runs: do not show an old speed.
        if snow.phase == .lift || snow.phase == .paused { metrics.speed = nil }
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
        if snow == nil { metrics.topSpeed = max(metrics.topSpeed, v) }
        if let last = lastFix, s.time > last.time, s.time - last.time < 10 {
            metrics.distance += (v + last.speed) / 2 * (s.time - last.time)
        }
        lastFix = (s.time, v)
        if snow != nil {
            snow?.location(time: s.time, s.values)
            updateSnow()
            return nil
        }
        if sprint.feed(time: s.time, value: v) != nil {
            metrics.sprints += 1
            return .sprint
        }
        return nil
    }

    private mutating func motion(_ s: Sample) -> LiveEvent? {
        guard s.values.count >= 13 else { return nil }
        guard let t = flight.feed(time: s.time, value: -Self.totalG(s.values)) else { return nil }
        if let snow, snow.current == nil { return nil }
        snow?.jump(air: t)
        let height = 9.81 * t * t / 8
        metrics.jumps += 1
        metrics.bestJump = max(metrics.bestJump, height)
        return .jump(height: height)
    }

    /// Total acceleration = gravity + user acceleration, in g.
    static func totalG(_ v: [Double]) -> Double {
        let x = v[7] + v[10], y = v[8] + v[11], z = v[9] + v[12]
        return (x * x + y * y + z * z).squareRoot()
    }
}

/// Thread-safe wrapper: sensors feed it from their queues, the UI reads `metrics`.
public final class LiveTracker: @unchecked Sendable {
    private var calculator: LiveCalculator
    private let lock = NSLock()
    private let onEvent: @Sendable (LiveEvent) -> Void

    public init(heartRateLimit: Double?, snow: Bool = false, onEvent: @escaping @Sendable (LiveEvent) -> Void) {
        calculator = LiveCalculator(heartRateLimit: heartRateLimit, snow: snow)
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

    /// Pause or resume by hand (snow).
    public func setPaused(_ paused: Bool) {
        lock.lock()
        calculator.setPaused(paused)
        lock.unlock()
    }

    /// Closes the last run and returns the final values.
    public func finish() -> LiveMetrics {
        lock.lock()
        defer { lock.unlock() }
        calculator.finish()
        return calculator.metrics
    }

    public func setMarks(_ count: Int) {
        lock.lock()
        calculator.setMarks(count)
        lock.unlock()
    }
}
