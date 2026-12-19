import Foundation
import Core

/// Agent settings: key in the Keychain, the rest in UserDefaults.
enum AgentConfig {
    private static let settingsKey = "agent.settings"

    /// One key per provider. Claude keeps the key saved before providers existed.
    static func apiKey(for provider: String) -> String? {
        KeychainStore.read(provider == "claude" ? "apiKey" : "apiKey.\(provider)")
    }

    static func setAPIKey(_ key: String, for provider: String) {
        KeychainStore.save(key, for: provider == "claude" ? "apiKey" : "apiKey.\(provider)")
    }

    static var apiKey: String? { apiKey(for: settings.provider) }

    static var settings: Agent.Settings {
        get {
            guard let data = UserDefaults.standard.data(forKey: settingsKey),
                  let s = try? JSONDecoder().decode(Agent.Settings.self, from: data) else { return .init() }
            return s
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: settingsKey) }
    }

    /// Local servers need no key.
    static var isReady: Bool {
        AgentProvider.with(id: settings.provider).keyURL == nil || apiKey?.isEmpty == false
    }

    /// Cards kept from the agent, in Documents/Cards.
    static var userCards: UserCards {
        UserCards(directory: URL.documentsDirectory.appendingPathComponent("Cards"))
    }
}

/// Sends one Messages API request. Retries once when the API is busy.
struct AgentClient {
    var apiKey: String
    var settings: Agent.Settings

    func send(_ messages: [JSONValue], system: String = Agent.systemPrompt,
              tool: JSONValue = Agent.tool, toolName: String = Agent.toolName) async throws -> Agent.Reply {
        guard let url = URL(string: settings.endpoint) else { throw Agent.APIError.badResponse }
        var request = URLRequest(url: url, timeoutInterval: 180)
        request.httpMethod = "POST"
        request.httpBody = try Agent.requestBody(messages: messages, settings: settings, system: system, tool: tool)
        for (k, v) in Agent.headers(apiKey: apiKey, settings: settings) {
            request.setValue(v, forHTTPHeaderField: k)
        }

        for attempt in 0..<2 {
            let (data, response) = try await URLSession.shared.data(for: request)
            let http = response as? HTTPURLResponse
            let status = http?.statusCode ?? 0
            // 429 rate limit, 5xx / 529 overloaded: wait and try once more.
            if attempt == 0, status == 429 || status >= 500 {
                let wait = Double(http?.value(forHTTPHeaderField: "retry-after") ?? "") ?? 3
                try await Task.sleep(for: .seconds(min(wait, 20)))
                continue
            }
            return try Agent.parse(data, status: status, format: settings.format, toolName: toolName)
        }
        throw Agent.APIError.badResponse
    }
}
