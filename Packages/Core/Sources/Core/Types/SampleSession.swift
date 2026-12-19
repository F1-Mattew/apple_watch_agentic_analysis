import Foundation

/// A fake 10 minute session with every sensor, to check cards before real data exists.
public enum SampleSession {
    public static func make(activity: ActivityKind, gps: Bool) -> SessionData {
        let caps = DeviceCapabilities(model: "Sample", osVersion: "26.0", accelMaxHz: 800, deviceMotionMaxHz: 200, hasGPS: true, hasBarometer: true)
        var manifest = SessionManifest(plan: RecordingPlan(activity: activity, mode: .balanced, capabilities: caps),
                                       capabilities: caps, startDate: Date(timeIntervalSince1970: 0), batteryStart: 1)
        let duration = 600.0
        manifest.endDate = manifest.startDate.addingTimeInterval(duration)
        manifest.markers = [Marker(time: 300, label: "half")]

        var streams: [SensorKind: [Sample]] = [:]
        // 1 Hz: heart rate, altitude, GPS with a sprint every minute.
        var lon = 2.35
        for t in stride(from: 0.0, to: duration, by: 1) {
            let sprint = Int(t) % 60 < 4
            let speed = sprint ? 7.0 : 2.5 + sin(t / 20)
            streams[.heartRate, default: []].append(Sample(time: t, values: [130 + 30 * sin(t / 90)]))
            streams[.altitude, default: []].append(Sample(time: t, values: [sin(t / 100), 101]))
            if gps {
                lon += speed / 73_000
                streams[.location, default: []].append(Sample(time: t, values: [48.85, lon, 35, 5, 5, speed, 90, 0.5]))
            }
        }
        // 50 Hz: accel and device motion, with a short jump every 30 s.
        for i in 0..<Int(duration * 50) {
            let t = Double(i) / 50
            let flying = t.truncatingRemainder(dividingBy: 30) < 0.4
            let g = flying ? 0.05 : 1.0
            streams[.accelerometer, default: []].append(Sample(time: t, values: [0, 0, -g]))
            streams[.deviceMotion, default: []].append(Sample(time: t, values: [
                0, 0, 0, 1, 0.5 * sin(t), 0.3, 2 * sin(t / 3), 0, 0, -1, 0, 0, flying ? 0.95 : 0.1,
            ]))
        }
        return SessionData(manifest: manifest, streams: streams)
    }
}
