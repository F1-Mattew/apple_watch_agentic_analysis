import Foundation

/// Everything about a session except the raw samples. Saved as manifest.json.
public struct SessionManifest: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var plan: RecordingPlan
    public var capabilities: DeviceCapabilities
    public var startDate: Date
    public var endDate: Date?
    public var batteryStart: Double?
    public var batteryEnd: Double?
    public var markers: [Marker] = []
    public var streams: [SensorKind: StreamStats] = [:]
    /// Non-fatal write errors, kept for debugging.
    public var errors: [String] = []

    public init(id: UUID = UUID(), plan: RecordingPlan, capabilities: DeviceCapabilities, startDate: Date, batteryStart: Double?) {
        self.id = id
        self.plan = plan
        self.capabilities = capabilities
        self.startDate = startDate
        self.batteryStart = batteryStart
    }

    public var duration: TimeInterval? {
        endDate.map { $0.timeIntervalSince(startDate) }
    }

    public var totalBytes: Int {
        streams.values.reduce(0) { $0 + $1.bytes }
    }

    public var totalGaps: Int {
        streams.values.reduce(0) { $0 + $1.gapCount }
    }

    /// Battery used, in percent per hour.
    public var batteryPerHour: Double? {
        guard let start = batteryStart, let end = batteryEnd,
              let duration, duration > 60 else { return nil }
        return (start - end) * 100 / (duration / 3600)
    }
}

/// A tap on "Mark" during the session.
public struct Marker: Codable, Equatable, Sendable {
    public var time: Double
    public var label: String?

    public init(time: Double, label: String? = nil) {
        self.time = time
        self.label = label
    }
}
