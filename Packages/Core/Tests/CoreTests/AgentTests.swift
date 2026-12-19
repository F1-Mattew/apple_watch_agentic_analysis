import Foundation
import Testing
@testable import Core

private let caps = DeviceCapabilities(model: "Watch", osVersion: "26.0", accelMaxHz: 800, deviceMotionMaxHz: 200, hasGPS: true, hasBarometer: true)

private func footballSession() -> SessionData {
    var m = SessionManifest(plan: RecordingPlan(activity: .football, mode: .maximum, capabilities: caps),
                            capabilities: caps, startDate: Date(timeIntervalSince1970: 0), batteryStart: 1)
    m.endDate = m.startDate.addingTimeInterval(120)
    // 1 Hz GPS: 3 m/s with two 3 s sprints at 7 m/s.
    let speeds = [Double](repeating: 3, count: 30) + [7, 7, 7] + [Double](repeating: 3, count: 30) + [7, 7, 7] + [Double](repeating: 3, count: 30)
    var lon = 2.35
    let gps = speeds.indices.map { t -> Sample in
        lon += speeds[t] / (111_320 * cos(48.85 * .pi / 180))
        return Sample(time: Double(t), values: [48.85, lon, 35, 5, 5, speeds[t], 90, 0.5])
    }
    return SessionData(manifest: m, streams: [.location: gps])
}

private func object(_ data: Data) throws -> JSONValue {
    try JSONDecoder().decode(JSONValue.self, from: data)
}

@Test func requestBodyShape() throws {
    let body = try object(Agent.requestBody(messages: [Agent.userText("hi")], settings: .init()))
    #expect(body["model"]?.string == "claude-sonnet-5-5")
    #expect(body["tool_choice"]?["type"]?.string == "auto")
    #expect(body["fallbacks"]?.string == "default")
    #expect(body["tools"]?.array?.first?["name"]?.string == Agent.toolName)
    #expect(body["system"]?.array?.first?["cache_control"]?["type"]?.string == "ephemeral")
    #expect(body["thinking"] == nil)

    // A custom server gets no fallbacks and no beta header.
    let local = Agent.Settings(baseURL: "http://192.168.1.10:8080", model: "local")
    let plain = try object(Agent.requestBody(messages: [], settings: local))
    #expect(plain["fallbacks"] == nil)
    #expect(plain["tool_choice"] == nil)
    #expect(plain["output_config"] == nil)
    #expect(plain["system"]?.string == Agent.systemPrompt)
    #expect(Agent.headers(apiKey: "k", settings: local)["anthropic-beta"] == nil)
    #expect(Agent.headers(apiKey: "k", settings: .init())["anthropic-beta"] == Agent.fallbackBeta)
}

@Test func promptListsEveryPrimitive() {
    for p in Catalog.all { #expect(Agent.systemPrompt.contains("- \(p.id):")) }
}

@Test func summaryHasNoSamples() {
    let summary = Agent.sessionSummary(footballSession().manifest)
    #expect(summary.contains("Activity: Football"))
    #expect(summary.contains("Duration: 2 min"))
}

@Test func parseToolUseAndRun() throws {
    let response = """
    {"id":"msg_1","type":"message","role":"assistant","stop_reason":"tool_use",
     "content":[
      {"type":"thinking","thinking":"","signature":"abc"},
      {"type":"text","text":"Let me count."},
      {"type":"tool_use","id":"toolu_1","name":"propose_card","input":{
        "title":"Sprints over 20 km/h",
        "explanation":"Counts efforts above 5.5 m/s lasting 1 s or more.",
        "steps":[
          {"primitive":"signal","params":{"name":"gps.speed"}},
          {"primitive":"threshold_events","params":{"above":5.5,"min_duration_s":1}},
          {"primitive":"count"}],
        "display":{"type":"number","title":"Sprints"}}}]}
    """
    let reply = try Agent.parse(Data(response.utf8), status: 200)
    #expect(reply.text == "Let me count.")
    #expect(reply.toolCalls.count == 1)
    // Thinking block is kept for the next turn.
    #expect(reply.message["content"]?.array?.count == 3)

    let outcome = Agent.run(toolInput: reply.toolCalls[0].input, on: footballSession())
    #expect(!outcome.isError, "\(outcome.resultText)")
    #expect(outcome.value == .number(2))
    #expect(outcome.spec?.id.hasPrefix("user-sprints-over-20-kmh-") == true)
    #expect(outcome.spec?.activity == .football)
}

@Test func badCardIsAnError() {
    let input: JSONValue = ["title": "x", "steps": [["primitive": "nope"]], "display": ["type": "number", "title": "x"]]
    #expect(Agent.run(toolInput: input, on: footballSession()).isError)
    #expect(Agent.run(toolInput: ["title": "x"], on: footballSession()).isError)
}

@Test func parseErrors() {
    let err = #"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}"#
    #expect(throws: Agent.APIError.http(status: 401, type: "authentication_error", message: "invalid x-api-key")) {
        try Agent.parse(Data(err.utf8), status: 401)
    }
    let refusal = #"{"content":[],"stop_reason":"refusal"}"#
    #expect(throws: Agent.APIError.refusal) { try Agent.parse(Data(refusal.utf8), status: 200) }
}

@Test func describeAppliesScale() {
    let d = AnalysisSpec.Display(type: .number, title: "Top", unit: "km/h", scale: 3.6)
    #expect(Agent.describe(.number(5), display: d) == "18.00 km/h")
}

@Test func userCardsRoundTrip() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let cards = UserCards(directory: dir)
    let spec = AnalysisSpec(id: "user-a", activity: .football, steps: [.init("count")], display: .init(type: .number, title: "A"))
    try cards.add(spec)
    try cards.add(spec) // same id replaces
    #expect(cards.load(.football) == [spec])
    #expect(cards.load(.basketball).isEmpty)
    try cards.remove(id: "user-a", activity: .football)
    #expect(cards.load(.football).isEmpty)
}

@Test func openAIFormat() throws {
    let settings = AgentProvider.groq.settings
    #expect(settings.endpoint == "https://api.groq.com/openai/v1/chat/completions")
    #expect(Agent.headers(apiKey: "k", settings: settings)["authorization"] == "Bearer k")

    let body = try object(Agent.requestBody(messages: [Agent.userText("hi")], settings: settings))
    let messages = try #require(body["messages"]?.array)
    #expect(messages.first?["role"]?.string == "system")
    #expect(messages.count == 2)
    #expect(body["tools"]?.array?.first?["function"]?["name"]?.string == Agent.toolName)
    #expect(body["tools"]?.array?.first?["function"]?["parameters"]?["type"]?.string == "object")

    let results = Agent.toolResults([("a", "3 events", false), ("b", "bad", true)], format: .openAI)
    #expect(results.count == 2)
    #expect(results[1]["content"]?.string == "Error: bad")
    #expect(Agent.toolResults([("a", "x", false), ("b", "y", false)], format: .anthropic).count == 1)
}

@Test func parseOpenAIToolCall() throws {
    let response = #"""
    {"choices":[{"finish_reason":"tool_calls","message":{"role":"assistant","content":null,
     "tool_calls":[{"id":"call_1","type":"function","function":{"name":"propose_card",
     "arguments":"{\"title\":\"Top speed\",\"steps\":[{\"primitive\":\"signal\",\"params\":{\"name\":\"gps.speed\"}},{\"primitive\":\"max\"}],\"display\":{\"type\":\"number\",\"title\":\"Top speed\",\"unit\":\"km/h\",\"scale\":3.6}}"}}]}}]}
    """#
    let reply = try Agent.parse(Data(response.utf8), status: 200, format: .openAI)
    #expect(reply.toolCalls.count == 1)
    #expect(reply.stopReason == "tool_calls")
    let outcome = Agent.run(toolInput: reply.toolCalls[0].input, on: footballSession())
    #expect(!outcome.isError, "\(outcome.resultText)")
    #expect(outcome.value == .number(7))

    let err = #"[{"error":{"code":429,"message":"Quota exceeded","status":"RESOURCE_EXHAUSTED"}}]"#
    #expect(throws: Agent.APIError.http(status: 429, type: "RESOURCE_EXHAUSTED", message: "Quota exceeded")) {
        try Agent.parse(Data(err.utf8), status: 429, format: .openAI)
    }
}

@Test func oldSettingsDecode() throws {
    let old = #"{"baseURL":"https://api.anthropic.com","model":"claude-sonnet-5-5"}"#
    let s = try JSONDecoder().decode(Agent.Settings.self, from: Data(old.utf8))
    #expect(s.format == .anthropic && s.provider == "claude")
}

