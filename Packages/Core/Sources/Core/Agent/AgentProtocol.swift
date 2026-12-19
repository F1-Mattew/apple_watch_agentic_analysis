import Foundation

/// Everything about talking to Claude that does not need the network:
/// prompt, tool, request body, response parsing. The app only sends the bytes.
public enum Agent {
    public static let defaultModel = "claude-sonnet-5-5"
    public static let defaultBaseURL = "https://api.anthropic.com"
    public static let apiVersion = "2026-10-21"
    /// Lets the API retry on another model if a safety filter declines.
    public static let fallbackBeta = "server-side-fallback-2026-07-01"
    public static let toolName = "propose_card"

    // MARK: Prompt

    /// Signals, primitives and display rules, shared by every agent prompt.
    public static let catalogDescription: String = {
        let primitives = Catalog.all.map { p in
            let params = p.params.sorted { $0.key < $1.key }.map { "    - \($0.key): \($0.value)" }.joined(separator: "\n")
            return "- \(p.id): \(p.summary)" + (params.isEmpty ? "" : "\n" + params)
        }.joined(separator: "\n")
        let signals = SessionData.signals.sorted { $0.key < $1.key }.map { "- \($0.key): \($0.value)" }.joined(separator: "\n")
        let example = String(data: (try? JSONEncoder().encode(DefaultCards.all.first { $0.id == "football-sprints" }!.steps)) ?? Data(), encoding: .utf8) ?? ""

        return """
        Steps run in order; each reads the previous step's value. Split steps (split_halves,
        split_by_marker, effort_rest) must come before a step using group_by "segment".

        Signals (for the `signal` primitive):
        \(signals)

        Primitives:
        \(primitives)

        Example steps (count sprints over 20 km/h):
        \(example)

        Display: type is number, bar (groups), heatmap (grid) or list. `scale` multiplies values
        before display (3.6 for m/s to km/h, 0.001 for m to km, 1/60 for s to min).
        """
    }()

    /// Fixed part of the prompt (cached by the API across turns).
    public static let systemPrompt = """
        You help an amateur athlete analyze sessions recorded on their Apple Watch.
        You never compute numbers yourself and you never see raw sensor data. Instead you build an
        analysis card from the primitives below and call the \(toolName) tool. The app runs the card
        on the real data and sends you the result.

        How to answer:
        - If the question can be answered with the primitives, call \(toolName). Pick sensible thresholds
          and say which ones in `explanation`.
        - After the result comes back, reply in one or two short sentences, in the user's language.
          If the result looks wrong or empty, adjust the card and call the tool again.
        - If the data needed was not recorded (see the session summary), say so and suggest what to
          record next time. Do not invent a card that cannot work.

        \(catalogDescription)
        """

    /// What the agent learns about a session. Summary only, never samples.
    public static func sessionSummary(_ m: SessionManifest) -> String {
        var lines = [
            "Activity: " + (m.sessionType.map { "\($0.name) (\(m.plan.activity.title))" } ?? m.plan.activity.title),
            "Duration: \(Int((m.duration ?? 0) / 60)) min",
            "Capture mode: \(m.plan.mode.title)",
            "Field calibration: \(m.calibration?.isComplete == true ? "yes" : "no")",
        ]
        let streams = SensorKind.allCases.compactMap { kind -> String? in
            guard let s = m.streams[kind], s.sampleCount > 0 else { return nil }
            return "\(kind.rawValue) (\(Int(s.meanHz.rounded())) Hz)"
        }
        lines.append("Recorded streams: " + (streams.isEmpty ? "none" : streams.joined(separator: ", ")))
        if !m.markers.isEmpty {
            let marks = m.markers.map { "\(Int($0.time / 60))'\(String(format: "%02d", Int($0.time) % 60)) \($0.label ?? "")" }
            lines.append("Markers: " + marks.joined(separator: "; "))
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Tool

    public static let tool: JSONValue = [
        "name": .string(toolName),
        "description": "Propose an analysis card. The app runs it on the session and returns the result.",
        "input_schema": [
            "type": "object",
            "properties": [
                "title": ["type": "string", "description": "Short card title"],
                "explanation": ["type": "string", "description": "One sentence for the user: what the card measures and the thresholds used"],
                "steps": [
                    "type": "array",
                    "items": [
                        "type": "object",
                        "properties": [
                            "primitive": ["type": "string", "enum": .array(Catalog.all.map { .string($0.id) })],
                            "params": ["type": "object", "description": "Parameters of the primitive: numbers, strings or arrays of numbers"],
                        ],
                        "required": ["primitive"],
                    ],
                ],
                "display": [
                    "type": "object",
                    "properties": [
                        "type": ["type": "string", "enum": ["number", "bar", "heatmap", "list"]],
                        "title": ["type": "string"],
                        "unit": ["type": "string"],
                        "scale": ["type": "number"],
                    ],
                    "required": ["type", "title"],
                ],
            ],
            "required": ["title", "steps", "display"],
        ],
    ]

    /// The tool's input, as the model sends it.
    public struct Proposal: Codable, Equatable, Sendable {
        public var title: String
        public var explanation: String?
        public var steps: [AnalysisSpec.Step]
        public var display: AnalysisSpec.Display

        public func spec(for activity: ActivityKind) -> AnalysisSpec {
            let slug = title.lowercased().filter { $0.isLetter || $0.isNumber || $0 == " " }.split(separator: " ").joined(separator: "-")
            return AnalysisSpec(id: "user-\(slug)-\(UUID().uuidString.prefix(6))", activity: activity, steps: steps, display: display)
        }
    }

    // MARK: Request

    /// Wire format of the server.
    public enum Format: String, Codable, Sendable {
        /// Anthropic Messages API (Claude, Ollama).
        case anthropic
        /// OpenAI chat completions (Gemini, Groq and most free APIs).
        case openAI
    }

    public struct Settings: Codable, Equatable, Sendable {
        public var provider: String
        public var baseURL: String
        public var model: String
        public var format: Format

        public init(provider: String = "claude", baseURL: String = Agent.defaultBaseURL,
                    model: String = Agent.defaultModel, format: Format = .anthropic) {
            self.provider = provider
            self.baseURL = baseURL
            self.model = model
            self.format = format
        }

        // Settings saved before providers existed are Claude ones.
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            baseURL = try c.decode(String.self, forKey: .baseURL)
            model = try c.decode(String.self, forKey: .model)
            format = try c.decodeIfPresent(Format.self, forKey: .format) ?? .anthropic
            provider = try c.decodeIfPresent(String.self, forKey: .provider) ?? "claude"
        }

        /// Server-side fallbacks only exist on the Anthropic API.
        public var usesAnthropicAPI: Bool { baseURL.hasPrefix(Agent.defaultBaseURL) }

        public var endpoint: String {
            let base = baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
            return base + (format == .anthropic ? "/v1/messages" : "/chat/completions")
        }
    }

    public static func headers(apiKey: String, settings: Settings) -> [String: String] {
        var h = ["content-type": "application/json"]
        switch settings.format {
        case .anthropic:
            h["x-api-key"] = apiKey
            h["anthropic-version"] = apiVersion
            if settings.usesAnthropicAPI { h["anthropic-beta"] = fallbackBeta }
        case .openAI:
            h["authorization"] = "Bearer \(apiKey)"
        }
        return h
    }

    public static func requestBody(messages: [JSONValue], settings: Settings,
                                   system: String = Agent.systemPrompt, tool: JSONValue = Agent.tool) throws -> Data {
        var body: [String: JSONValue]
        switch settings.format {
        case .anthropic:
            body = [
                "model": .string(settings.model),
                "max_tokens": 16000,
                "system": .string(system),
                "tools": [tool],
                "messages": .array(messages),
            ]
            // Anthropic-only options. Local servers (Ollama, llama.cpp) get the plain request.
            if settings.usesAnthropicAPI {
                body["system"] = [["type": "text", "text": .string(system), "cache_control": ["type": "ephemeral"]]]
                body["tool_choice"] = ["type": "auto"]
                body["output_config"] = ["effort": "medium"]
                body["fallbacks"] = "default"
            }
        case .openAI:
            let function: JSONValue = [
                "name": tool["name"] ?? .null,
                "description": tool["description"] ?? .null,
                "parameters": tool["input_schema"] ?? .null,
            ]
            body = [
                "model": .string(settings.model),
                "max_tokens": 8000,
                "messages": .array([["role": "system", "content": .string(system)]] + messages),
                "tools": [["type": "function", "function": function]],
                "tool_choice": "auto",
            ]
        }
        return try JSONEncoder().encode(JSONValue.object(body))
    }

    // MARK: Messages

    /// Same shape in both formats.
    public static func userText(_ text: String) -> JSONValue {
        ["role": "user", "content": .string(text)]
    }

    /// Anthropic: one user message with all results. OpenAI: one "tool" message per result.
    public static func toolResults(_ results: [(id: String, text: String, isError: Bool)], format: Format) -> [JSONValue] {
        switch format {
        case .anthropic:
            return [["role": "user", "content": .array(results.map { r in [
                "type": "tool_result", "tool_use_id": .string(r.id),
                "content": .string(r.text), "is_error": .bool(r.isError),
            ] })]]
        case .openAI:
            return results.map { r in
                ["role": "tool", "tool_call_id": .string(r.id), "content": .string(r.isError ? "Error: \(r.text)" : r.text)]
            }
        }
    }

    // MARK: Response

    public struct Reply: Sendable {
        /// The assistant message to append, unchanged (thinking blocks included).
        public var message: JSONValue
        public var text: String
        public var toolCalls: [(id: String, input: JSONValue)]
        public var stopReason: String?
    }

    public enum APIError: Error, Equatable {
        case http(status: Int, type: String?, message: String?)
        case refusal
        case badResponse
    }

    public static func parse(_ data: Data, status: Int, format: Format = .anthropic, toolName: String = Agent.toolName) throws -> Reply {
        let json = try? JSONDecoder().decode(JSONValue.self, from: data)
        guard (200..<300).contains(status) else {
            // Gemini wraps errors in an array.
            let error = json?["error"] ?? json?.array?.first?["error"]
            let type = error?["type"]?.string ?? error?["status"]?.string
            throw APIError.http(status: status, type: type, message: error?["message"]?.string)
        }
        guard let json else { throw APIError.badResponse }
        return format == .anthropic ? try parseAnthropic(json, toolName) : try parseOpenAI(json, toolName)
    }

    private static func parseAnthropic(_ json: JSONValue, _ toolName: String) throws -> Reply {
        guard let content = json["content"]?.array else { throw APIError.badResponse }
        let stop = json["stop_reason"]?.string
        if stop == "refusal" { throw APIError.refusal }

        var text: [String] = []
        var calls: [(id: String, input: JSONValue)] = []
        for block in content {
            switch block["type"]?.string {
            case "text": if let t = block["text"]?.string { text.append(t) }
            case "tool_use":
                if block["name"]?.string == toolName, let id = block["id"]?.string, let input = block["input"] {
                    calls.append((id, input))
                }
            default: break // thinking, fallback, ... kept in `message` only
            }
        }
        return Reply(message: ["role": "assistant", "content": .array(content)],
                     text: text.joined(separator: "\n"), toolCalls: calls, stopReason: stop)
    }

    private static func parseOpenAI(_ json: JSONValue, _ toolName: String) throws -> Reply {
        guard let choice = json["choices"]?.array?.first, let message = choice["message"] else { throw APIError.badResponse }
        var calls: [(id: String, input: JSONValue)] = []
        for call in message["tool_calls"]?.array ?? [] {
            guard let id = call["id"]?.string, call["function"]?["name"]?.string == toolName else { continue }
            // Arguments arrive as a JSON string. A broken one is sent back as an invalid card.
            let raw = call["function"]?["arguments"]?.string ?? "{}"
            let input = (try? JSONDecoder().decode(JSONValue.self, from: Data(raw.utf8))) ?? .string(raw)
            calls.append((id, input))
        }
        return Reply(message: message, text: message["content"]?.string ?? "",
                     toolCalls: calls, stopReason: choice["finish_reason"]?.string)
    }

    // MARK: Results sent back to the model

    /// Short text describing a card result, with the display scale applied.
    public static func describe(_ value: AnalysisValue, display: AnalysisSpec.Display) -> String {
        let scale = display.scale ?? 1
        let unit = display.unit.map { " \($0)" } ?? ""
        func f(_ v: Double) -> String { String(format: "%.2f", v * scale) + unit }
        switch value {
        case .number(let n): return f(n)
        case .groups(let g): return g.map { "\($0.label): \(f($0.value))" }.joined(separator: ", ")
        case .events(let e): return "\(e.count) events"
        case .segments(let s): return s.map { "\($0.label) \(Int($0.duration)) s" }.joined(separator: ", ")
        case .series(let s): return "series of \(s.values.count) samples"
        case .grid(let g):
            let cells = g.cells.flatMap { $0 }
            return "heat map \(g.cells.count)x\(g.cells.first?.count ?? 0), \(cells.filter { $0 > 0 }.count) cells visited"
        }
    }
}

// MARK: Running a proposal

public extension Agent {
    /// Outcome of one tool call: the card (if valid) and the text sent back to the model.
    struct ToolOutcome: Sendable {
        public var spec: AnalysisSpec?
        public var value: AnalysisValue?
        public var explanation: String?
        public var resultText: String
        public var isError: Bool
    }

    /// Decodes the tool input, runs the card on the session, and describes the result.
    static func run(toolInput: JSONValue, on data: SessionData) -> ToolOutcome {
        let proposal: Proposal
        do {
            proposal = try toolInput.decode(Proposal.self)
        } catch {
            return ToolOutcome(resultText: "Invalid card: \(error)", isError: true)
        }
        let spec = proposal.spec(for: data.manifest.plan.activity)
        do {
            let value = try AnalysisEngine.run(spec, on: data)
            return ToolOutcome(spec: spec, value: value, explanation: proposal.explanation,
                               resultText: describe(value, display: spec.display), isError: false)
        } catch {
            return ToolOutcome(spec: spec, explanation: proposal.explanation, resultText: "Card failed: \(error)", isError: true)
        }
    }
}

// In Core, next to the type, so the app has no retroactive conformance.
extension Agent.APIError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .http(401, _, _): "The API key was refused. Check it in Settings > Agent."
        case .http(429, _, _): "Rate limit reached. Try again in a minute."
        case .http(529, _, _): "The API is overloaded. Try again shortly."
        case .http(let status, _, let message): "API error \(status): \(message ?? "unknown")"
        case .refusal: "The model declined this request."
        case .badResponse: "Unexpected answer from the server."
        }
    }
}
