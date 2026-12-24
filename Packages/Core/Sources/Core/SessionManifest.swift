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
    /// Pauses (snow). nil in older sessions.
    public var pauses: [SessionPause]?
    /// Custom session type used, nil for built-in activities.
    public var sessionType: SessionTypeRef?
    /// Field corners set before the session (football).
    public var calibration: FieldCalibration?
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

/// Part of a session where motion and GPS were off. Times are seconds since session start.
public struct SessionPause: Codable, Equatable, Sendable {
    public var start: Double
    /// nil while the pause is running.
    public var end: Double?
    /// Started by lift detection, not by hand.
    public var automatic: Bool
    public var resumedByUser = false

    public init(start: Double, end: Double? = nil, automatic: Bool, resumedByUser: Bool = false) {
        self.start = start
        self.end = end
        self.automatic = automatic
        self.resumedByUser = resumedByUser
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

/// Four corners of a field, tapped in order around it.
/// Corner 1 → 2 is the length, corner 1 → 4 the width.
public struct FieldCalibration: Codable, Equatable, Sendable {
    public var corners: [Coordinate]

    public init(corners: [Coordinate]) {
        self.corners = corners
    }

    public var isComplete: Bool { corners.count == 4 }
}

public struct Coordinate: Codable, Equatable, Sendable {
    public var lat: Double
    public var lon: Double

    public init(lat: Double, lon: Double) {
        self.lat = lat
        self.lon = lon
    }
}
