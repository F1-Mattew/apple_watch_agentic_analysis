/// What the current device can capture. Detected at launch.
public struct DeviceCapabilities: Codable, Equatable, Sendable {
    public var model: String
    public var osVersion: String
    public var accelMaxHz: Int
    public var deviceMotionMaxHz: Int
    public var hasGPS: Bool
    public var hasBarometer: Bool

    public init(
        model: String,
        osVersion: String,
        accelMaxHz: Int,
        deviceMotionMaxHz: Int,
        hasGPS: Bool,
        hasBarometer: Bool
    ) {
        self.model = model
        self.osVersion = osVersion
        self.accelMaxHz = accelMaxHz
        self.deviceMotionMaxHz = deviceMotionMaxHz
        self.hasGPS = hasGPS
        self.hasBarometer = hasBarometer
    }

    /// Rates for a mode, capped to what this device supports.
    public func rates(for mode: CaptureMode) -> SensorRates {
        SensorRates(
            accelerometerHz: mode.accelerometerHz.map { min($0, accelMaxHz) },
            deviceMotionHz: min(mode.deviceMotionHz, deviceMotionMaxHz)
        )
    }
}

/// Sampling rates actually used for a session.
public struct SensorRates: Codable, Equatable, Sendable {
    public var accelerometerHz: Int?
    public var deviceMotionHz: Int

    public init(accelerometerHz: Int?, deviceMotionHz: Int) {
        self.accelerometerHz = accelerometerHz
        self.deviceMotionHz = deviceMotionHz
    }
}

public extension DeviceCapabilities {
    /// Max rates with batched sensors (Series 8, Ultra and newer, during a workout).
    static let batchedAccelHz = 800
    static let batchedMotionHz = 200
    /// Max rate with the classic motion API.
    static let classicHz = 100
}
