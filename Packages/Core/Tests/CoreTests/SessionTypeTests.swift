import Foundation
import Testing
@testable import Core

private let goodInput: JSONValue = [
    "name": "Five-a-side",
    "symbol": "soccerball",
    "base": "football",
    "mode": "balanced",
    "gps": true,
    "live_fields": ["sprints", "elapsed", "heartRate"],
    "heart_rate_limit": 180,
    "cards": [
        ["title": "Sprints", "steps": [
            ["primitive": "signal", "params": ["name": "gps.speed"]],
            ["primitive": "threshold_events", "params": ["above": 5.5, "min_duration_s": 1]],
            ["primitive": "count"],
        ], "display": ["type": "number", "title": "Sprints"]],
        ["title": "Jumps", "steps": [
            ["primitive": "signal", "params": ["name": "accel.norm"]],
            ["primitive": "free_fall"],
            ["primitive": "count"],
        ], "display": ["type": "number", "title": "Jumps"]],
    ],
]

@Test func designerAcceptsGoodType() throws {
    let outcome = SessionDesigner.check(toolInput: goodInput)
    #expect(!outcome.isError, "\(outcome.resultText)")
    let type = try #require(outcome.type)
    #expect(type.id.hasPrefix("custom-five-a-side-"))
    // Kept in catalog order.
    #expect(type.live.fields == [.elapsed, .heartRate, .sprints])
    #expect(type.live.heartRateLimit == 180)
    #expect(type.cards.count == 2)
    #expect(type.cards.allSatisfy { $0.activity == .football })
}

@Test func designerRejectsBadType() {
    guard case .object(var o) = goodInput else { return }
    o["gps"] = false
    o["cards"] = [["title": "x", "steps": [["primitive": "threshold_events"]], "display": ["type": "number", "title": "x"]]]
    let outcome = SessionDesigner.check(toolInput: .object(o))
    #expect(outcome.isError)
    #expect(outcome.resultText.contains("sprints needs GPS"))
    #expect(outcome.resultText.contains("card \"x\""))
}

@Test func builtInsAndFile() throws {
    #expect(SessionType.builtIns.map(\.id) == ["builtin-football", "builtin-basketball", "builtin-snow", "builtin-free"])
    #expect(SessionType.builtIn(.football).cards.count == DefaultCards.cards(forSession: .football).count)

    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
    defer { try? FileManager.default.removeItem(at: url) }
    let file = SessionTypeFile(url: url)
    let type = try #require(SessionDesigner.check(toolInput: goodInput).type)
    try file.save([type])
    #expect(file.load() == [type])
}

@Test func designerPromptIsSeparate() {
    #expect(SessionDesigner.systemPrompt.contains(SessionDesigner.toolName))
    #expect(!SessionDesigner.systemPrompt.contains("call the \(Agent.toolName) tool"))
    let body = try? JSONDecoder().decode(JSONValue.self, from: Agent.requestBody(
        messages: [], settings: .init(), system: SessionDesigner.systemPrompt, tool: SessionDesigner.tool))
    #expect(body?["tools"]?.array?.first?["name"]?.string == SessionDesigner.toolName)
}

@Test func oldManifestDecodes() throws {
    let type = SessionType.builtIn(.free)
    var m = SampleSession.make(activity: .free, gps: false).manifest
    m.sessionType = type.ref
    let data = try JSONEncoder().encode(m)
    #expect(try JSONDecoder().decode(SessionManifest.self, from: data).sessionType == type.ref)
}
