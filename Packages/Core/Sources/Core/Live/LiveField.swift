import Foundation

/// A value the watch can show during a session.
public enum LiveField: String, CaseIterable, Codable, Sendable {
    case elapsed
    case heartRate
    case distance
    case speed
    case topSpeed
    case sprints
    case jumps
    case bestJump
    case runs
    case drop
    case air
    case marks

    public var title: String {
        switch self {
        case .elapsed: "Time"
        case .heartRate: "Heart rate"
        case .distance: "Distance"
        case .speed: "Speed"
        case .topSpeed: "Top speed"
        case .sprints: "Sprints"
        case .jumps: "Jumps"
        case .bestJump: "Best jump"
        case .runs: "Runs"
        case .drop: "Total descent"
        case .air: "Best air"
        case .marks: "Marks"
        }
    }

    public var symbol: String {
        switch self {
        case .elapsed: "timer"
        case .heartRate: "heart.fill"
        case .distance: "point.topleft.down.to.point.bottomright.curvepath"
        case .speed, .topSpeed: "speedometer"
        case .sprints: "bolt.fill"
        case .jumps, .bestJump: "arrow.up.to.line"
        case .runs: "figure.snowboarding"
        case .drop: "arrow.down.right"
        case .air: "wind"
        case .marks: "flag.fill"
        }
    }

    /// Needs GPS, so hidden for indoor sports.
    public var needsGPS: Bool {
        [.distance, .speed, .topSpeed, .sprints].contains(self)
    }

    /// Only makes sense on snow.
    public var snowOnly: Bool {
        [.runs, .drop, .air].contains(self)
    }

    /// Text for the watch, e.g. "12:04", "142 bpm", "3.2 km", "18 km/h".
    public func format(_ m: LiveMetrics, elapsed: TimeInterval) -> String {
        switch self {
        case .elapsed:
            let s = Int(elapsed)
            return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                             : String(format: "%d:%02d", s / 60, s % 60)
        case .heartRate: return m.heartRate.map { "\(Int($0)) bpm" } ?? "-- bpm"
        case .distance: return String(format: "%.2f km", m.distance / 1000)
        case .speed: return m.speed.map { String(format: "%.0f km/h", $0 * 3.6) } ?? "-- km/h"
        case .topSpeed: return String(format: "%.0f km/h", m.topSpeed * 3.6)
        case .sprints: return "\(m.sprints)"
        case .jumps: return "\(m.jumps)"
        case .bestJump: return String(format: "%.0f cm", m.bestJump * 100)
        case .runs: return "\(m.runs.count) runs"
        case .drop: return String(format: "%.0f m", m.drop)
        case .air: return String(format: "%.1f s", m.bestAir)
        case .marks: return "\(m.marks)"
        }
    }

    public static func defaults(for activity: ActivityKind) -> [LiveField] {
        switch activity {
        case .football: [.elapsed, .heartRate, .sprints, .distance]
        case .basketball: [.elapsed, .heartRate, .jumps, .bestJump]
        case .snow: [.speed, .drop, .runs, .heartRate]
        case .free: [.elapsed, .heartRate, .distance, .marks]
        }
    }

    public static func available(for activity: ActivityKind) -> [LiveField] {
        allCases.filter { (activity.usesGPS || !$0.needsGPS) && (activity == .snow || !$0.snowOnly) }
    }
}

/// Live screen settings for one activity, chosen on the watch.
public struct LiveSettings: Codable, Equatable, Sendable {
    public var fields: [LiveField]
    /// Buzz when heart rate goes above this. nil = off.
    public var heartRateLimit: Int?
    /// Tap on each sprint or jump.
    public var hapticOnEvent: Bool

    public init(fields: [LiveField], heartRateLimit: Int? = nil, hapticOnEvent: Bool = true) {
        self.fields = fields
        self.heartRateLimit = heartRateLimit
        self.hapticOnEvent = hapticOnEvent
    }

    public static func defaults(for activity: ActivityKind) -> LiveSettings {
        LiveSettings(fields: LiveField.defaults(for: activity))
    }
}
