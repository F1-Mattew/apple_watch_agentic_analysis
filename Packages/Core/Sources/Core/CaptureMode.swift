/// How hard the watch samples its sensors. Picked per activity.
public enum CaptureMode: String, CaseIterable, Codable, Sendable {
    case economy
    case balanced
    case maximum

    /// Raw accelerometer rate in Hz. `nil` means off.
    public var accelerometerHz: Int? {
        switch self {
        case .economy: nil
        case .balanced: 200
        case .maximum: 800
        }
    }

    /// Fused motion rate in Hz (attitude, rotation, gravity, user accel).
    public var deviceMotionHz: Int {
        switch self {
        case .economy: 50
        case .balanced: 100
        case .maximum: 200
        }
    }

    /// Barometer and compass are skipped in economy mode.
    public var usesBarometer: Bool { self != .economy }
    public var usesCompass: Bool { self != .economy }

    public var title: String {
        switch self {
        case .economy: "Economy"
        case .balanced: "Balanced"
        case .maximum: "Maximum"
        }
    }
}
