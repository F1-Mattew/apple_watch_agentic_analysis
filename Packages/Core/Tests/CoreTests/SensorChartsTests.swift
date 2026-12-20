import Foundation
import Testing
@testable import Core

@Test func chartsForEveryRecordedSensor() {
    let data = SampleSession.make(activity: .football, gps: true)
    let charts = SensorCharts.make(data)
    #expect(charts.map(\.id) == ["hr", "speed", "accel", "motion", "rotation", "altitude"])
    for c in charts { #expect(c.values.count <= SensorCharts.maxPoints && c.times.count == c.values.count) }

    // Indoor: no speed chart.
    #expect(!SensorCharts.make(SampleSession.make(activity: .basketball, gps: false)).contains { $0.id == "speed" })
}

@Test func downsampleKeepsPeaks() {
    var values = [Double](repeating: 1, count: 10_000)
    values[5_000] = 8
    let s = Series(times: values.indices.map { Double($0) / 100 }, values: values)
    let max = SensorCharts.downsample(s, to: 100, .max)
    #expect(max.values.count == 100)
    #expect(max.values.max() == 8)
    let mean = SensorCharts.downsample(s, to: 100, .mean)
    #expect(mean.values.max()! < 2)
    // Short series stay as they are.
    #expect(SensorCharts.downsample(Series(times: [0, 1], values: [1, 2]), to: 100, .mean) == Series(times: [0, 1], values: [1, 2]))
}
