import Foundation
import Core

/// Chat that designs a session type. No session data involved.
@MainActor
final class DesignerChat: ObservableObject {
    struct Entry: Identifiable {
        enum Kind {
            case user(String)
            case assistant(String)
            case proposal(SessionType)
            case error(String)
        }
        let id = UUID()
        let kind: Kind
    }

    @Published private(set) var entries: [Entry] = []
    @Published private(set) var busy = false
    @Published private(set) var saved: Set<String> = []

    private var messages: [JSONValue] = []
    private let maxRounds = 4

    func ask(_ text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !busy else { return }
        guard AgentConfig.isReady else {
            entries.append(Entry(kind: .error("Add your API key in Settings > Agent first.")))
            return
        }
        busy = true
        defer { busy = false }
        entries.append(Entry(kind: .user(text)))

        let saved = messages
        messages.append(Agent.userText(text))
        let settings = AgentConfig.settings
        let client = AgentClient(apiKey: AgentConfig.apiKey ?? "local", settings: settings)

        do {
            for _ in 0..<maxRounds {
                let reply = try await client.send(messages, system: SessionDesigner.systemPrompt,
                                                  tool: SessionDesigner.tool, toolName: SessionDesigner.toolName)
                messages.append(reply.message)
                if !reply.text.isEmpty { entries.append(Entry(kind: .assistant(reply.text))) }
                guard !reply.toolCalls.isEmpty else { return }

                var results: [(id: String, text: String, isError: Bool)] = []
                for call in reply.toolCalls {
                    let input = call.input
                    let outcome = await Task.detached { SessionDesigner.check(toolInput: input) }.value
                    if let type = outcome.type { entries.append(Entry(kind: .proposal(type))) }
                    results.append((call.id, outcome.resultText, outcome.isError))
                }
                messages += Agent.toolResults(results, format: settings.format)
            }
            entries.append(Entry(kind: .error("Stopped after \(maxRounds) tries. Rephrase?")))
        } catch {
            messages = saved
            entries.append(Entry(kind: .error(error.localizedDescription)))
        }
    }

    func save(_ type: SessionType) {
        SessionTypeLibrary.shared.save(type)
        saved.insert(type.id)
    }
}
