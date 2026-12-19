import Foundation

/// A kind of session the user can start on the watch: sensors, live screen and report cards.
/// Football, basketball and free are built in; others are made with the agent.
public struct SessionType: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var symbol: String
    /// Closest built-in activity: Apple Health workout type and indoor/outdoor.
    public var base: ActivityKind
    public var mode: CaptureMode
    public var gps: Bool
    public var live: LiveSettings
    public var cards: [AnalysisSpec]

    public init(id: String, name: String, symbol: String, base: ActivityKind, mode: CaptureMode,
                gps: Bool, live: LiveSettings, cards: [AnalysisSpec]) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.base = base
        self.mode = mode
        self.gps = gps
        self.live = live
        self.cards = cards
    }

    public var isBuiltIn: Bool { id.hasPrefix("builtin-") }

    public static func builtIn(_ activity: ActivityKind) -> SessionType {
        SessionType(id: "builtin-\(activity.rawValue)", name: activity.title, symbol: activity.symbol,
                    base: activity, mode: activity.defaultMode, gps: activity.usesGPS,
                    live: .defaults(for: activity), cards: DefaultCards.cards(forSession: activity))
    }

    public static let builtIns = ActivityKind.allCases.map(builtIn)

    /// Short reference saved in the session manifest.
    public var ref: SessionTypeRef { SessionTypeRef(id: id, name: name) }
}

public struct SessionTypeRef: Codable, Equatable, Sendable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// Custom session types saved as one JSON file.
public struct SessionTypeFile: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func load() -> [SessionType] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([SessionType].self, from: data)) ?? []
    }

    public func save(_ types: [SessionType]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(types).write(to: url, options: .atomic)
    }
}

public extension SessionManifest {
    /// Custom type name, else the activity.
    var displayName: String { sessionType?.name ?? plan.activity.title }
}
