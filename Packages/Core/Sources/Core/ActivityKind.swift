/// Built-in activities.
public enum ActivityKind: String, CaseIterable, Codable, Sendable {
    case football
    case basketball
    case snow
    case free

    public var title: String {
        switch self {
        case .football: "Football"
        case .basketball: "Basketball"
        case .snow: "Snowboard"
        case .free: "Free session"
        }
    }

    public var symbol: String {
        switch self {
        case .football: "soccerball"
        case .basketball: "basketball"
        case .snow: "figure.snowboarding"
        case .free: "figure.mixed.cardio"
        }
    }

    public var defaultMode: CaptureMode {
        switch self {
        case .basketball: .maximum
        // A whole day outside: small files and low battery use.
        case .snow: .economy
        case .football, .free: .balanced
        }
    }

    /// Indoor sports skip GPS.
    public var usesGPS: Bool {
        self != .basketball
    }
}

/// Which streams to record for an activity and mode.
public struct RecordingPlan: Codable, Equatable, Sendable {
    public var activity: ActivityKind
    public var mode: CaptureMode
    public var rates: SensorRates
    public var gps: Bool
    public var barometer: Bool
    public var compass: Bool

    public init(activity: ActivityKind, mode: CaptureMode, capabilities: DeviceCapabilities) {
        self.activity = activity
        self.mode = mode
        self.rates = capabilities.rates(for: mode)
        self.gps = activity.usesGPS && capabilities.hasGPS
        // Snow needs the barometer to find runs and lifts.
        self.barometer = (mode.usesBarometer || activity == .snow) && capabilities.hasBarometer
        self.compass = mode.usesCompass && activity.usesGPS
    }

    /// Expected rate per stream, used to count gaps. Nil = irregular stream.
    public func expectedHz(for kind: SensorKind) -> Double? {
        switch kind {
        case .accelerometer: rates.accelerometerHz.map(Double.init)
        case .deviceMotion: Double(rates.deviceMotionHz)
        case .location: gps ? 1 : nil
        default: nil
        }
    }
}
