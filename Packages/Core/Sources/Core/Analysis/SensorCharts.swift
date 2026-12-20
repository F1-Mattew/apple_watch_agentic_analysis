import Foundation

/// One fixed chart: a sensor over the session, small enough to draw.
public struct ChartSeries: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let unit: String
    /// Seconds since the start.
    public let times: [Double]
    public let values: [Double]
}

/// The same charts for every session, one per recorded sensor.
public enum SensorCharts {
    public static let maxPoints = 400

    /// How a bucket of samples becomes one point.
    enum Reduce { case mean, max, first }

    public static func make(_ data: SessionData) -> [ChartSeries] {
        var charts: [ChartSeries] = []
        func add(_ id: String, _ title: String, _ unit: String, _ series: Series?, _ reduce: Reduce, scale: Double = 1) {
            guard let series, !series.values.isEmpty else { return }
            let s = downsample(series, to: maxPoints, reduce)
            charts.append(ChartSeries(id: id, title: title, unit: unit, times: s.times, values: s.values.map { $0 * scale }))
        }
        func signal(_ name: String) -> Series? { try? data.series(name) }
        func stream(_ kind: SensorKind, _ index: Int) -> Series? {
            guard let samples = data.streams[kind], !samples.isEmpty else { return nil }
            return Series(times: samples.map(\.time), values: samples.map { $0.values[index] })
        }

        add("hr", "Heart rate", "bpm", signal("hr.bpm"), .mean)
        add("speed", "Speed", "km/h", signal("gps.speed"), .mean, scale: 3.6)
        add("accel", "Acceleration (peaks)", "g", signal("accel.norm"), .max)
        add("motion", "Movement intensity (peaks)", "g", signal("motion.user.norm"), .max)
        add("rotation", "Wrist rotation (peaks)", "rad/s", signal("motion.rot.norm"), .max)
        add("altitude", "Relative altitude", "m", signal("baro.alt"), .mean)
        add("heading", "Compass heading", "°", stream(.heading, 0), .first)
        add("battery", "Battery", "%", stream(.battery, 0), .mean, scale: 100)
        return charts
    }

    /// Splits time into equal buckets and keeps one point per bucket.
    static func downsample(_ s: Series, to n: Int, _ reduce: Reduce) -> Series {
        guard s.values.count > n, let t0 = s.times.first, let t1 = s.times.last, t1 > t0 else { return s }
        let width = (t1 - t0) / Double(n)
        var times: [Double] = []
        var values: [Double] = []
        var start = 0
        for b in 0..<n {
            let end = b == n - 1 ? s.times.count : (s.times[start...].firstIndex { $0 >= t0 + width * Double(b + 1) } ?? s.times.count)
            if end > start {
                let slice = s.values[start..<end]
                times.append(t0 + width * (Double(b) + 0.5))
                switch reduce {
                case .mean: values.append(slice.reduce(0, +) / Double(slice.count))
                case .max: values.append(slice.max()!)
                case .first: values.append(slice.first!)
                }
            }
            start = end
        }
        return Series(times: times, values: values)
    }
}
