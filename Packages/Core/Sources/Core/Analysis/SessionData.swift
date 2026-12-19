import Foundation

/// A session's samples in memory, with named signals for the engine.
public struct SessionData: Sendable {
    public var manifest: SessionManifest
    public var streams: [SensorKind: [Sample]]

    public init(manifest: SessionManifest, streams: [SensorKind: [Sample]]) {
        self.manifest = manifest
        self.streams = streams
    }

    /// Reads a session folder (manifest + chunk files).
    public static func load(from dir: URL) throws -> SessionData {
        let data = try Data(contentsOf: dir.appendingPathComponent(SessionFiles.manifestName))
        let manifest = try SessionStore.decoder.decode(SessionManifest.self, from: data)
        var streams: [SensorKind: [Sample]] = [:]
        for kind in SensorKind.allCases {
            let samples = try SessionExporter.readStream(kind, in: dir)
            if !samples.isEmpty { streams[kind] = samples }
        }
        return SessionData(manifest: manifest, streams: streams)
    }

    /// Session length in seconds.
    public var duration: Double {
        if let d = manifest.duration { return d }
        return streams.values.compactMap { $0.last?.time }.max() ?? 0
    }

    /// Signals the engine can read, by name.
    public static let signals: [String: String] = [
        "gps.speed": "Speed from GPS, m/s",
        "hr.bpm": "Heart rate, beats/min",
        "accel.norm": "Raw acceleration magnitude, g (1 at rest)",
        "motion.user.norm": "Acceleration without gravity, magnitude, g",
        "motion.rot.norm": "Rotation speed magnitude, rad/s",
        "motion.yawRate": "Rotation around the wrist axis, rad/s",
        "baro.alt": "Relative altitude, m",
    ]

    public enum SignalError: Error, Equatable {
        case unknown(String)
        case missing(String)
    }

    public func series(_ name: String) throws -> Series {
        func make(_ kind: SensorKind, _ f: ([Double]) -> Double?) throws -> Series {
            guard let samples = streams[kind], !samples.isEmpty else { throw SignalError.missing(name) }
            var times: [Double] = []
            var values: [Double] = []
            times.reserveCapacity(samples.count)
            values.reserveCapacity(samples.count)
            for s in samples {
                if let v = f(s.values), v.isFinite {
                    times.append(s.time)
                    values.append(v)
                }
            }
            return Series(times: times, values: values)
        }
        func norm(_ v: ArraySlice<Double>) -> Double { (v.reduce(0) { $0 + $1 * $1 }).squareRoot() }

        switch name {
        case "gps.speed": return try make(.location) { $0[5] >= 0 ? $0[5] : nil } // -1 means unknown
        case "hr.bpm": return try make(.heartRate) { $0[0] }
        case "accel.norm": return try make(.accelerometer) { norm($0[0..<3]) }
        case "motion.user.norm": return try make(.deviceMotion) { norm($0[10..<13]) }
        case "motion.rot.norm": return try make(.deviceMotion) { norm($0[4..<7]) }
        case "motion.yawRate": return try make(.deviceMotion) { $0[6] }
        case "baro.alt": return try make(.altitude) { $0[0] }
        default: throw SignalError.unknown(name)
        }
    }

    /// GPS fixes good enough for a map (accuracy under 20 m).
    public var track: [(time: Double, coordinate: Coordinate)] {
        (streams[.location] ?? []).compactMap { s in
            guard s.values[3] >= 0 && s.values[3] < 20 else { return nil }
            return (s.time, Coordinate(lat: s.values[0], lon: s.values[1]))
        }
    }
}
