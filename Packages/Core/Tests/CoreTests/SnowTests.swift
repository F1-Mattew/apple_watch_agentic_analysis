import Foundation
import Testing
@testable import Core

private let caps = DeviceCapabilities(model: "Watch", osVersion: "26.0", accelMaxHz: 800, deviceMotionMaxHz: 200, hasGPS: true, hasBarometer: true)

/// Builds 1 Hz altitude and GPS from (seconds, climb in m/s, speed in m/s) parts.
private struct Day {
    var altitude: [Sample] = []
    var location: [Sample] = []
    private var t = 0.0
    private var alt = 0.0

    init(_ parts: [(seconds: Int, climb: Double, speed: Double)]) {
        for part in parts {
            for _ in 0..<part.seconds {
                // Barometer noise of about 0.3 m.
                altitude.append(Sample(time: t, values: [alt + 0.3 * sin(t * 1.7), 80]))
                location.append(Sample(time: t, values: [45.9, 6.8, 1800, 5, 5, part.speed, 90, 0.5]))
                t += 1
                alt += part.climb
            }
        }
    }

    var duration: Double { t }
}

private let lift = (seconds: 200, climb: 1.5, speed: 2.5)
private let top = (seconds: 60, climb: 0.0, speed: 0.5)
private let ride = (seconds: 100, climb: -3.0, speed: 14.0)
private let queue = (seconds: 120, climb: 0.0, speed: 0.3)

private func session(_ day: Day, pauses: [SessionPause]? = nil, motion: [Sample] = []) -> SessionData {
    var m = SessionManifest(plan: RecordingPlan(activity: .snow, mode: .economy, capabilities: caps),
                            capabilities: caps, startDate: Date(timeIntervalSince1970: 0), batteryStart: 1)
    m.endDate = m.startDate.addingTimeInterval(day.duration)
    m.pauses = pauses
    return SessionData(manifest: m, streams: [.altitude: day.altitude, .location: day.location, .deviceMotion: motion])
}

@Test func snowPlanIsLight() {
    let plan = RecordingPlan(activity: .snow, mode: ActivityKind.snow.defaultMode, capabilities: caps)
    #expect(plan.gps && plan.barometer && !plan.compass)
    #expect(plan.rates.accelerometerHz == nil)
}

@Test func snowFindsRunsAndLifts() throws {
    let day = Day([queue, lift, top, ride, queue, lift, top, ride, queue])
    let runs = try SnowTracker.runs(in: session(day))
    #expect(runs.count == 2)
    for run in runs {
        #expect(abs(run.drop - 300) < 3)
        #expect(run.topSpeed == 14)
        // The first meters are missed until the descent is detected.
        #expect(run.distance > 1300 && run.distance < 1460)
    }
}

@Test func snowEventsComeQuickly() {
    let day = Day([queue, lift, top, ride])
    var c = LiveCalculator(snow: true)
    var events: [(Double, LiveEvent)] = []
    for s in day.altitude { events += c.feed(.altitude, [s]).map { (s.time, $0) } }
    #expect(events.map(\.1) == [.liftStarted, .descentStarted])
    #expect(events[0].0 < 120 + 16)
    #expect(events[1].0 < 380 + 5)
}

@Test func bumpsAndFlatsDoNotPause() {
    // Going down with 10 m bumps, then a long flat traverse.
    let day = Day([ride, (10, 1, 8), ride, (10, 1, 8), ride, (300, 0.02, 3)])
    var c = LiveCalculator(snow: true)
    let events = c.feed(.altitude, day.altitude)
    #expect(events == [.descentStarted])
}

@Test func weatherDriftDoesNotResume() {
    // Lunch: 1 hour, the pressure drifts by 30 m.
    var c = LiveCalculator(snow: true)
    c.setPaused(true)
    #expect(c.feed(.altitude, Day([(3600, -30.0 / 3600, 0)]).altitude).isEmpty)
    #expect(c.metrics.phase == .paused)
}

@Test func manualPauseEndsRunAndDescentResumes() {
    var c = LiveCalculator(snow: true)
    let first = Day([ride])
    #expect(c.feed(.altitude, first.altitude) == [.descentStarted])
    c.setPaused(true)
    #expect(c.metrics.runs.count == 1)
    let later = Day([queue, ride]).altitude.map { Sample(time: $0.time + 100, values: $0.values) }
    #expect(c.feed(.altitude, later) == [.descentStarted])
    #expect(c.metrics.runs.count == 2)
}

@Test func oneSpeedSpikeIsIgnored() throws {
    var day = Day([ride])
    day.location[50].values[5] = 45
    #expect(try SnowTracker.runs(in: session(day))[0].topSpeed == 14)
}

@Test func liveMatchesReport() throws {
    let day = Day([queue, lift, top, ride, queue, lift, top, ride, queue])
    // 50 Hz motion with a 0.6 s jump in each run.
    let motion = (0..<Int(day.duration * 50)).map { i -> Sample in
        let t = Double(i) / 50
        let air = (430.0..<430.6).contains(t) || (910.0..<910.6).contains(t)
        return Sample(time: t, values: [0, 0, 0, 1, 0, 0, 0, 0, 0, -1, 0, 0, air ? 0.9 : 0])
    }
    var c = LiveCalculator(snow: true)
    for i in day.altitude.indices {
        _ = c.feed(.altitude, [day.altitude[i]])
        _ = c.feed(.location, [day.location[i]])
        _ = c.feed(.deviceMotion, Array(motion[(i * 50)..<(i * 50 + 50)]))
    }
    c.finish()
    let runs = try SnowTracker.runs(in: session(day, motion: motion))
    #expect(runs.map(\.jumps) == [1, 1])
    #expect(abs(runs[0].bestAir - 0.6) < 0.05)
    #expect(c.metrics.runs.map(\.jumps) == [1, 1])
    #expect(c.metrics.runs.map(\.drop) == runs.map(\.drop))
}

@Test func snowCardsRun() throws {
    let day = Day([queue, lift, top, ride, queue, lift, top, ride, queue])
    let data = session(day)
    let cards = DefaultCards.cards(for: .snow)
    #expect(cards.count == 10)
    for card in cards { _ = try AnalysisEngine.run(card, on: data) }
    #expect(try AnalysisEngine.run(cards[0], on: data) == .number(2))
    guard case .groups(let split) = try AnalysisEngine.run(cards[4], on: data) else { Issue.record("no split"); return }
    #expect(abs(split.reduce(0) { $0 + $1.value } - day.duration) < 1)
}

@Test func pauseIsSavedAndNotAGap() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let plan = RecordingPlan(activity: .snow, mode: .economy, capabilities: caps)
    let store = try SessionStore(root: root, manifest: SessionManifest(plan: plan, capabilities: caps, startDate: Date(timeIntervalSince1970: 0), batteryStart: 1))
    func motion(_ range: Range<Int>) -> [Sample] {
        range.map { Sample(time: Double($0) / 50, values: [Double](repeating: 0, count: 13)) }
    }
    store.append(.deviceMotion, motion(0..<500))
    store.beginPause(at: 10, automatic: true)
    // On disk already: a crash during the pause loses nothing.
    #expect(try SessionData.load(from: store.directory).streams[.deviceMotion]?.count == 500)
    store.endPause(at: 300, byUser: true)
    store.append(.deviceMotion, motion(15_000..<15_500))

    // The app dies here: the session is closed on the next launch.
    store.beginPause(at: 310, automatic: false)
    SessionStore.finishInterrupted(root: root)
    let saved = try #require(SessionStore.list(root: root).first)
    #expect(saved.pauses == [SessionPause(start: 10, end: 300, automatic: true, resumedByUser: true), SessionPause(start: 310, automatic: false)])
    #expect(saved.totalGaps == 0)
    #expect(abs((saved.duration ?? 0) - 310) <= 1)
}
