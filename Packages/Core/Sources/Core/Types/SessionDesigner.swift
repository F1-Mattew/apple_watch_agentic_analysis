import Foundation

/// The agent that turns a description of a sport into a `SessionType`.
public enum SessionDesigner {
    public static let toolName = "propose_session_type"

    /// SF Symbols the agent can pick from.
    public static let symbols = [
        "figure.run", "soccerball", "basketball", "tennisball", "figure.outdoor.cycle",
        "figure.pool.swim", "figure.strengthtraining.traditional", "figure.boxing", "figure.hiking",
        "figure.yoga", "figure.dance", "figure.climbing", "figure.snowboarding", "figure.skiing.downhill", "figure.mixed.cardio",
    ]

    public static let systemPrompt: String = {
        let live = LiveField.allCases.map { "- \($0.rawValue): \($0.title)\($0.needsGPS ? " (needs GPS)" : "")\($0.snowOnly ? " (snow only)" : "")" }.joined(separator: "\n")
        let modes = CaptureMode.allCases.map { "- \($0.rawValue): \($0.title)" }.joined(separator: "\n")
        return """
        You help an amateur athlete set up a new kind of session for their Apple Watch Series 8.
        A session type has: a name, an icon, the closest base activity, a capture mode, GPS on or off,
        up to 4 live values shown on the watch, and analysis cards for the report after the session.
        Call the \(toolName) tool with your proposal. The app checks it and tells you what is wrong.
        Then reply in one or two short sentences, in the user's language.

        Rules:
        - GPS only for outdoor sports. Indoors, live values that need GPS are not allowed.
        - Capture mode: maximum for jumps, shots and fast moves (800 Hz), balanced for most team
          sports, economy for long low-intensity sessions.
        - Pick live values the user asked for; otherwise time, heart rate and 1 or 2 useful ones.
        - Propose 3 to 8 cards that answer what the user wants to analyze. Name thresholds in titles.
        - If the sport or the goal is unclear, ask one short question instead of calling the tool.

        Base activities: football, basketball, snow (snowboard, ski: finds runs and pauses on lifts), free (anything else).

        Capture modes:
        \(modes)

        Live values:
        \(live)

        Cards:
        \(Agent.catalogDescription)
        """
    }()

    public static let tool: JSONValue = {
        let card = Agent.tool["input_schema"] ?? .null
        return [
            "name": .string(toolName),
            "description": "Propose a session type. The app checks it and returns problems, if any.",
            "input_schema": [
                "type": "object",
                "properties": [
                    "name": ["type": "string", "description": "Short name, e.g. Five-a-side"],
                    "symbol": ["type": "string", "enum": .array(symbols.map { .string($0) })],
                    "base": ["type": "string", "enum": .array(ActivityKind.allCases.map { .string($0.rawValue) })],
                    "mode": ["type": "string", "enum": .array(CaptureMode.allCases.map { .string($0.rawValue) })],
                    "gps": ["type": "boolean"],
                    "live_fields": ["type": "array", "items": ["type": "string", "enum": .array(LiveField.allCases.map { .string($0.rawValue) })]],
                    "heart_rate_limit": ["type": "integer", "description": "Buzz above this heart rate. Omit for no alert."],
                    "cards": ["type": "array", "items": card],
                ],
                "required": ["name", "symbol", "base", "mode", "gps", "live_fields", "cards"],
            ],
        ]
    }()

    struct Proposal: Decodable {
        var name: String
        var symbol: String
        var base: ActivityKind
        var mode: CaptureMode
        var gps: Bool
        var live_fields: [LiveField]
        var heart_rate_limit: Int?
        var cards: [Agent.Proposal]
    }

    public struct Outcome: Sendable {
        public var type: SessionType?
        public var resultText: String
        public var isError: Bool
    }

    /// Decodes the proposal and tries every card on a fake session to catch mistakes.
    public static func check(toolInput: JSONValue) -> Outcome {
        let p: Proposal
        do {
            p = try toolInput.decode(Proposal.self)
        } catch {
            return Outcome(resultText: "Invalid session type: \(error)", isError: true)
        }
        var problems: [String] = []
        if p.live_fields.isEmpty { problems.append("pick at least one live value") }
        if p.live_fields.count > LiveSettingsLimit.maxFields { problems.append("at most \(LiveSettingsLimit.maxFields) live values") }
        if !p.gps, let bad = p.live_fields.first(where: \.needsGPS) { problems.append("\(bad.rawValue) needs GPS") }
        if p.base != .snow, let bad = p.live_fields.first(where: \.snowOnly) { problems.append("\(bad.rawValue) is for snow only") }
        if p.cards.isEmpty { problems.append("add at least one card") }

        let data = SampleSession.make(activity: p.base, gps: p.gps)
        var specs: [AnalysisSpec] = []
        for card in p.cards {
            var spec = card.spec(for: p.base)
            // Part of the type, not a card kept from a chat.
            spec.id = "type-" + spec.id.dropFirst("user-".count)
            do {
                _ = try AnalysisEngine.run(spec, on: data)
                specs.append(spec)
            } catch {
                problems.append("card \"\(card.title)\": \(error)")
            }
        }
        guard problems.isEmpty else {
            return Outcome(resultText: "Fix these and call the tool again: " + problems.joined(separator: "; "), isError: true)
        }

        let slug = String(p.name.lowercased().map { $0.isLetter || $0.isNumber ? $0 : " " }).split(separator: " ").joined(separator: "-")
        let type = SessionType(
            id: "custom-\(slug)-\(UUID().uuidString.prefix(6))", name: p.name,
            symbol: symbols.contains(p.symbol) ? p.symbol : p.base.symbol,
            base: p.base, mode: p.mode, gps: p.gps,
            live: LiveSettings(fields: LiveField.allCases.filter(p.live_fields.contains), heartRateLimit: p.heart_rate_limit),
            cards: specs)
        return Outcome(type: type, resultText: "OK, shown to the user with a Save button.", isError: false)
    }
}

public enum LiveSettingsLimit {
    public static let maxFields = 4
}
