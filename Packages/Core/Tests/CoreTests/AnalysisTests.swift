import Foundation
import Testing
@testable import Core

private let caps = DeviceCapabilities(model: "Watch", osVersion: "26.0", accelMaxHz: 800, deviceMotionMaxHz: 200, hasGPS: true, hasBarometer: true)

private func session(_ activity: ActivityKind, duration: Double, markers: [Marker] = [], calibration: FieldCalibration? = nil, streams: [SensorKind: [Sample]]) -> SessionData {
    var m = SessionManifest(plan: RecordingPlan(activity: activity, mode: .maximum, capabilities: caps),
                            capabilities: caps, startDate: Date(timeIntervalSince1970: 0), batteryStart: 1)
    m.endDate = m.startDate.addingTimeInterval(duration)
    m.markers = markers
    m.calibration = calibration
    return SessionData(manifest: m, streams: streams)
}

/// 1 Hz GPS fixes at a given speed per second, moving east from Paris.
private func gps(_ speeds: [Double]) -> [Sample] {
    var lon = 2.35
    return speeds.enumerated().map { t, v in
        lon += v / (111_320 * cos(48.85 * .pi / 180))
        return Sample(time: Double(t), values: [48.85, lon, 35, 5, 5, v, 90, 0.5])
    }
}

private func number(_ v: AnalysisValue) -> Double? {
    if case .number(let n) = v { return n }
    return nil
}

@Test func defaultCardsDecode() {
    #expect(DefaultCards.cards(for: .football).count == 6)
    #expect(DefaultCards.cards(for: .basketball).count == 5)
    #expect(DefaultCards.cards(for: .free).isEmpty)
    // Every primitive used by a default card exists.
    for card in DefaultCards.all {
        for step in card.steps { #expect(Catalog.primitives[step.primitive] != nil, "\(step.primitive)") }
    }
}

@Test func footballCards() throws {
    // 60 s jogging at 3 m/s, 3 sprints of 3 s at 7 m/s, then 60 s walking.
    var speeds = [Double](repeating: 3, count: 60)
    for _ in 0..<3 { speeds += [7, 7, 7] + [Double](repeating: 3, count: 10) }
    speeds += [Double](repeating: 1, count: 60)
    let data = session(.football, duration: Double(speeds.count), markers: [Marker(time: 80, label: "Half time")], streams: [.location: gps(speeds)])
    let card = { (id: String) in try AnalysisEngine.run(DefaultCards.all.first { $0.id == id }!, on: data) }

    #expect(number(try card("football-sprints")) == 3)
    let distance = try #require(number(try card("football-distance")))
    #expect(abs(distance - speeds.dropFirst().reduce(0, +)) < 20)

    let top = try #require(number(try card("football-top-speed")))
    #expect(top > 5 && top <= 7)

    guard case .groups(let halves) = try card("football-halves") else { Issue.record("no groups"); return }
    #expect(halves.map(\.label) == ["1st half", "2nd half"])

    guard case .groups(let zones) = try card("football-distance-by-intensity") else { Issue.record("no zones"); return }
    #expect(zones.map(\.label) == ["Walk", "Jog", "Run", "Sprint"])
    #expect(zones[3].value > 50)

    guard case .grid(let grid) = try card("football-heatmap") else { Issue.record("no grid"); return }
    #expect(grid.cells.flatMap { $0 }.reduce(0, +) > 0)
}

@Test func basketballJumps() throws {
    // 100 Hz accel at 1 g with two flights: 0.4 s and 0.6 s near 0 g.
    var samples: [Sample] = []
    for i in 0..<1000 {
        let t = Double(i) / 100
        let flying = (2.0..<2.4).contains(t) || (6.0..<6.6).contains(t)
        samples.append(Sample(time: t, values: [0, 0, flying ? 0.05 : 1]))
    }
    let data = session(.basketball, duration: 10, streams: [.accelerometer: samples])
    let jumps = DefaultCards.all.first { $0.id == "basketball-jumps" }!
    #expect(number(try AnalysisEngine.run(jumps, on: data)) == 2)

    let height = DefaultCards.all.first { $0.id == "basketball-jump-height" }!
    let h = try #require(number(try AnalysisEngine.run(height, on: data)))
    // Flight ≈ 0.59 s → about 0.43 m.
    #expect(h > 0.35 && h < 0.5)
}

@Test func effortRestSplits() {
    let times = (0..<120).map(Double.init)
    let values = times.map { $0 < 40 || $0 >= 80 ? 0.5 : 0.05 }
    let segments = Signals.effortRest(Series(times: times, values: values), threshold: 0.15, minDuration: 5)
    #expect(segments.map(\.label) == ["effort", "rest", "effort"])
}

@Test func heatmapUsesCalibration() {
    // Field 40 m east × 20 m north. One fix in the far corner area.
    let o = Coordinate(lat: 48.85, lon: 2.35)
    let east = 40 / (111_320 * cos(48.85 * .pi / 180))
    let north = 20.0 / 110_540
    let cal = FieldCalibration(corners: [o, Coordinate(lat: o.lat, lon: o.lon + east),
                                         Coordinate(lat: o.lat + north, lon: o.lon + east), Coordinate(lat: o.lat + north, lon: o.lon)])
    let track = [(time: 0.0, coordinate: Coordinate(lat: o.lat + north * 0.9, lon: o.lon + east * 0.95))]
    let grid = FieldMap.heatmap(track: track, calibration: cal, rows: 2, cols: 4)
    #expect(grid.cells[1][3] == 1)
    #expect(grid.cells.flatMap { $0 }.reduce(0, +) == 1)
}

@Test func unknownPrimitiveFails() {
    let spec = AnalysisSpec(id: "x", activity: nil, steps: [.init("teleport")], display: .init(type: .number, title: "X"))
    #expect(throws: AnalysisEngine.EngineError.unknownPrimitive("teleport")) {
        try AnalysisEngine.run(spec, on: session(.free, duration: 1, streams: [:]))
    }
}

@Test func specRoundTrip() throws {
    let spec = DefaultCards.all[1]
    let data = try JSONEncoder().encode(spec)
    #expect(try JSONDecoder().decode(AnalysisSpec.self, from: data) == spec)
}
