/// System permissions the app asks for.
public enum Permission: String, CaseIterable, Sendable {
    case health
    case motion
    case location

    public var title: String {
        switch self {
        case .health: "Health"
        case .motion: "Motion"
        case .location: "Location"
        }
    }

    /// Short reason shown next to the permission.
    public var reason: String {
        switch self {
        case .health: "Heart rate and workouts"
        case .motion: "Accelerometer and gyroscope"
        case .location: "GPS for outdoor sports"
        }
    }
}

/// Simplified status, same for every permission.
public enum PermissionStatus: Sendable {
    case notDetermined
    case granted
    case denied
}
