/// One ride down, from the top to the next lift or pause.
public struct SnowRun: Equatable, Sendable {
    /// Seconds since session start.
    public var start: Double
    public var end: Double
    /// Meters down, from the barometer.
    public var drop: Double = 0
    /// m/s
    public var topSpeed: Double = 0
    /// Meters, from GPS speed.
    public var distance: Double = 0
    public var jumps = 0
    /// Longest time in the air, seconds.
    public var bestAir: Double = 0

    public init(start: Double, end: Double) {
        self.start = start
        self.end = end
    }

    public var duration: Double { end - start }
}

public enum SnowPhase: Equatable, Sendable {
    /// Not moving down or up yet.
    case waiting
    case riding
    case lift
    /// Paused by hand.
    case paused
}

/// Finds runs and lifts from the barometer. Used live on the watch and for the report,
/// so both show the same runs.
public struct SnowTracker: Sendable {
    public enum Event: Equatable, Sendable {
        case liftStarted
        case descentStarted
    }

    /// Climbing this much within `window` means a lift. A bump taken at speed gives less.
    static let liftClimb = 20.0
    /// Going down this much within `window` means riding. Low, so little of the run is missed.
    static let rideDrop = 8.0
    static let window = 90.0
    /// Smaller descents are not counted as runs.
    static let minRunDrop = 30.0

    public private(set) var phase: SnowPhase = .waiting
    /// Finished runs.
    public private(set) var runs: [SnowRun] = []
    public private(set) var current: SnowRun?

    private var recent: [(time: Double, altitude: Double)] = []
    private var startAltitude = 0.0
    private var lastFix: (time: Double, speed: Double)?
    /// State at the lowest point. What comes after belongs to the lift.
    private var distanceAtLowest = 0.0

    public init() {}

    /// Time in the air: below 0.4 g for 0.3 to 3 s. Fed with -g.
    static func airDetector() -> ThresholdDetector {
        ThresholdDetector(threshold: -0.4, minDuration: 0.3, maxDuration: 3)
    }

    /// Finished runs, plus the current one once it is long enough.
    public var allRuns: [SnowRun] {
        guard let current, current.drop >= Self.minRunDrop else { return runs }
        return runs + [current]
    }

    public mutating func altitude(time: Double, _ altitude: Double) -> Event? {
        guard altitude.isFinite else { return nil }
        recent.append((time, altitude))
        recent.removeAll { $0.time < time - Self.window }

        if var run = current, startAltitude - altitude > run.drop {
            run.drop = startAltitude - altitude
            run.end = time
            distanceAtLowest = run.distance
            current = run
        }

        // `<=` and `>=` keep the latest point when several are equal.
        let low = recent.reduce(recent[0]) { $1.altitude <= $0.altitude ? $1 : $0 }
        let high = recent.reduce(recent[0]) { $1.altitude >= $0.altitude ? $1 : $0 }

        if phase != .lift, altitude - low.altitude >= Self.liftClimb {
            closeRun()
            phase = .lift
            recent = [(time, altitude)]
            return .liftStarted
        }
        if phase != .riding, high.altitude - altitude >= Self.rideDrop {
            phase = .riding
            startAltitude = high.altitude
            var run = SnowRun(start: high.time, end: time)
            run.drop = high.altitude - altitude
            current = run
            distanceAtLowest = 0
            lastFix = nil
            recent = [(time, altitude)]
            return .descentStarted
        }
        return nil
    }

    /// GPS fix values, in `SensorKind.location` order.
    public mutating func location(time: Double, _ v: [Double]) {
        guard var run = current, v.count >= 8, v[5] >= 0, v[3] >= 0, v[3] < 50 else { return }
        let speed = v[5]
        if let last = lastFix, time > last.time, time - last.time < 10 {
            run.distance += (speed + last.speed) / 2 * (time - last.time)
            // Two fixes in a row must agree, so one GPS spike is not a record.
            if v[7] >= 0, v[7] < 3 {
                run.topSpeed = max(run.topSpeed, min(speed, last.speed))
            }
        }
        current = run
        lastFix = (time, speed)
    }

    /// A jump just landed.
    public mutating func jump(air: Double) {
        guard var run = current else { return }
        run.jumps += 1
        run.bestAir = max(run.bestAir, air)
        current = run
    }

    /// Pause by hand: ends the current run.
    public mutating func pause() {
        closeRun()
        phase = .paused
        recent = []
    }

    /// Resume by hand: waits for the next descent.
    public mutating func resume() {
        phase = .waiting
        recent = []
    }

    public mutating func finish() {
        closeRun()
        phase = .waiting
    }

    private mutating func closeRun() {
        guard var run = current else { return }
        run.distance = distanceAtLowest
        if run.drop >= Self.minRunDrop { runs.append(run) }
        current = nil
        lastFix = nil
    }
}

public extension SnowTracker {
    /// Runs of a recorded session, found the same way as live.
    static func runs(in data: SessionData, withJumps: Bool = true) throws -> [SnowRun] {
        enum Input {
            case altitude(Double)
            case location([Double])
            case air(Double)
            case pause
            case resume
        }
        guard let altitudes = data.streams[.altitude], !altitudes.isEmpty else {
            throw SessionData.SignalError.missing("baro.alt")
        }
        var inputs: [(time: Double, input: Input)] = altitudes.map { ($0.time, .altitude($0.values[0])) }
        inputs += (data.streams[.location] ?? []).map { ($0.time, .location($0.values)) }
        for p in data.manifest.pauses ?? [] {
            if !p.automatic { inputs.append((p.start, .pause)) }
            if p.resumedByUser, let end = p.end { inputs.append((end, .resume)) }
        }
        if withJumps {
            var air = airDetector()
            for s in data.streams[.deviceMotion] ?? [] {
                if let t = air.feed(time: s.time, value: -LiveCalculator.totalG(s.values)) {
                    inputs.append((s.time, .air(t)))
                }
            }
        }
        inputs.sort { $0.time < $1.time }

        var tracker = SnowTracker()
        for (time, input) in inputs {
            switch input {
            case .altitude(let a): _ = tracker.altitude(time: time, a)
            case .location(let v): tracker.location(time: time, v)
            case .air(let t): tracker.jump(air: t)
            case .pause: tracker.pause()
            case .resume: tracker.resume()
            }
        }
        tracker.finish()
        return tracker.runs
    }
}
