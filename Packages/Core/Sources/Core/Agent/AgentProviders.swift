import Foundation

/// Ready-made agent servers. The user only adds a key.
public struct AgentProvider: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let settings: Agent.Settings
    /// Where to create a key. nil = no key needed.
    public let keyURL: String?
    public let note: String

    public static let claude = AgentProvider(
        id: "claude", name: "Claude (Anthropic)",
        settings: .init(provider: "claude"),
        keyURL: "https://console.anthropic.com/settings/keys",
        note: "Best cards. Paid per use, a few cents per question.")

    public static let gemini = AgentProvider(
        id: "gemini", name: "Gemini (Google, free tier)",
        settings: .init(provider: "gemini", baseURL: "https://generativelanguage.googleapis.com/v1beta/openai",
                        model: "gemini-3.8-flash", format: .openAI),
        keyURL: "https://aistudio.google.com/apikey",
        note: "Free daily quota. In Europe, free tier data is not used for training.")

    public static let groq = AgentProvider(
        id: "groq", name: "Groq (free tier)",
        settings: .init(provider: "groq", baseURL: "https://api.groq.com/openai/v1",
                        model: "openai/gpt-oss-120b", format: .openAI),
        keyURL: "https://console.groq.com/keys",
        note: "Free, about 100 questions per day. Data is not used for training.")

    public static let ollama = AgentProvider(
        id: "ollama", name: "Ollama on your Mac",
        settings: .init(provider: "ollama", baseURL: "http://your-mac.local:11434", model: "qwen3:8b"),
        keyURL: nil,
        note: "Free and private. iPhone and Mac on the same Wi-Fi.")

    public static let all = [claude, gemini, groq, ollama]

    public static func with(id: String) -> AgentProvider {
        all.first { $0.id == id } ?? claude
    }
}
