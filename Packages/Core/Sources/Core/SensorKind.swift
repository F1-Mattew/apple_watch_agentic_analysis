/// A raw data stream recorded during a session.
public enum SensorKind: String, CaseIterable, Codable, CodingKeyRepresentable, Sendable {
    case accelerometer
    case deviceMotion
    case heartRate
    case location
    case altitude
    case heading
    case battery

    /// Column names, in the order they are stored.
    public var fields: [String] {
        switch self {
        case .accelerometer:
            ["x", "y", "z"] // g
        case .deviceMotion:
            ["qx", "qy", "qz", "qw",          // attitude quaternion
             "rotX", "rotY", "rotZ",          // rad/s
             "gravX", "gravY", "gravZ",       // g
             "userX", "userY", "userZ"]       // g, gravity removed
        case .heartRate:
            ["bpm"]
        case .location:
            ["lat", "lon", "alt", "hAcc", "vAcc", "speed", "course", "speedAcc"]
        case .altitude:
            ["relAlt", "pressure"] // m, kPa
        case .heading:
            ["magnetic", "true", "accuracy"] // degrees
        case .battery:
            ["level"] // 0...1
        }
    }

    /// GPS needs 64-bit floats for sub-meter precision. The rest fits in 32 bits.
    public var valueType: ValueType {
        self == .location ? .float64 : .float32
    }

    /// Stable id used in the binary header.
    var code: UInt8 {
        UInt8(Self.allCases.firstIndex(of: self)!)
    }

    init?(code: UInt8) {
        guard Int(code) < Self.allCases.count else { return nil }
        self = Self.allCases[Int(code)]
    }
}

public enum ValueType: UInt8, Codable, Sendable {
    case float32 = 4
    case float64 = 8

    var byteCount: Int { Int(rawValue) }
}

/// One timestamped reading. `time` is seconds since session start.
public struct Sample: Equatable, Sendable {
    public var time: Double
    public var values: [Double]

    public init(time: Double, values: [Double]) {
        self.time = time
        self.values = values
    }
}
