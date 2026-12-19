import Foundation
import Core

/// Agent settings: key in the Keychain, the rest in UserDefaults.
enum AgentConfig {
    private static let settingsKey = "agent.settings"

    static var apiKey: String? {
        get { KeychainStore.read("apiKey") }
        set { KeychainStore.save(newValue ?? "", for: "apiKey") }
    }

    static var settings: Agent.Settings {
        get {
            guard let data = UserDefaults.standard.data(forKey: settingsKey),
                  let s = try? JSONDecoder().decode(Agent.Settings.self, from: data) else { return .init() }
            return s
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: settingsKey) }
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

    func send(_ messages: [JSONValue]) async throws -> Agent.Reply {
        let base = settings.baseURL.hasSuffix("/") ? String(settings.baseURL.dropLast()) : settings.baseURL
        guard let url = URL(string: base + "/v1/messages") else { throw Agent.APIError.badResponse }
        var request = URLRequest(url: url, timeoutInterval: 180)
        request.httpMethod = "POST"
        request.httpBody = try Agent.requestBody(messages: messages, settings: settings)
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
            return try Agent.parse(data, status: status)
        }
        throw Agent.APIError.badResponse
    }
}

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
