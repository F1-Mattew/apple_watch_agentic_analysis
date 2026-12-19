import Foundation
import Core

/// One chat about one session. The model proposes cards, the app runs them locally.
@MainActor
final class AgentChat: ObservableObject {
    struct Entry: Identifiable {
        enum Kind {
            case user(String)
            case assistant(String)
            case card(AnalysisSpec, AnalysisValue?, explanation: String?)
            case error(String)
        }
        let id = UUID()
        let kind: Kind
    }

    @Published private(set) var entries: [Entry] = []
    @Published private(set) var busy = false
    @Published private(set) var kept: Set<String> = []

    let session: SessionManifest
    private let directory: URL
    private var messages: [JSONValue] = []
    private var data: SessionData?

    /// Stops runaway loops: the model gets a few tries per question.
    private let maxRounds = 4

    init(session: SessionManifest, directory: URL) {
        self.session = session
        self.directory = directory
    }

    func ask(_ question: String) async {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !busy else { return }
        guard AgentConfig.isReady else {
            entries.append(Entry(kind: .error("Add your API key in Settings > Agent first.")))
            return
        }
        busy = true
        defer { busy = false }
        entries.append(Entry(kind: .user(question)))

        // First question carries the session summary (never the samples).
        let text = messages.isEmpty ? "Session:\n\(Agent.sessionSummary(session))\n\nQuestion: \(question)" : question
        let saved = messages
        messages.append(Agent.userText(text))
        let settings = AgentConfig.settings
        let client = AgentClient(apiKey: AgentConfig.apiKey ?? "local", settings: settings)

        do {
            for _ in 0..<maxRounds {
                let reply = try await client.send(messages)
                messages.append(reply.message)
                if !reply.text.isEmpty { entries.append(Entry(kind: .assistant(reply.text))) }
                guard !reply.toolCalls.isEmpty else { return }

                let data = try await loadData()
                var results: [(id: String, text: String, isError: Bool)] = []
                for call in reply.toolCalls {
                    let input = call.input
                    let outcome = await Task.detached { Agent.run(toolInput: input, on: data) }.value
                    if let spec = outcome.spec, !outcome.isError {
                        entries.append(Entry(kind: .card(spec, outcome.value, explanation: outcome.explanation)))
                    }
                    results.append((call.id, outcome.resultText, outcome.isError))
                }
                messages += Agent.toolResults(results, format: settings.format)
            }
            entries.append(Entry(kind: .error("Stopped after \(maxRounds) tries. Rephrase the question?")))
        } catch {
            // Drop the failed turn so the next question starts clean.
            messages = saved
            entries.append(Entry(kind: .error(error.localizedDescription)))
        }
    }

    func keep(_ spec: AnalysisSpec) {
        do {
            try AgentConfig.userCards.add(spec)
            kept.insert(spec.id)
        } catch {
            entries.append(Entry(kind: .error("Could not save the card: \(error.localizedDescription)")))
        }
    }

    /// Reads the session once, off the main thread.
    private func loadData() async throws -> SessionData {
        if let data { return data }
        let directory = directory
        let loaded = try await Task.detached { try SessionData.load(from: directory) }.value
        data = loaded
        return loaded
    }
}
