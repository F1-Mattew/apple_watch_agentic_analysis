import SwiftUI
import Core

/// API key, server and model for the agent.
struct AgentSettingsView: View {
    @State private var apiKey = AgentConfig.apiKey ?? ""
    @State private var baseURL = AgentConfig.settings.baseURL
    @State private var model = AgentConfig.settings.model

    var body: some View {
        Form {
            Section {
                SecureField("sk-ant-…", text: $apiKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Link("Get a key at console.anthropic.com", destination: URL(string: "https://console.anthropic.com/settings/keys")!)
            } header: {
                Text("Anthropic API key")
            } footer: {
                Text("Stored in this iPhone's Keychain only. Usage is billed to your Anthropic account.")
            }

            Section {
                TextField("Server", text: $baseURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Model", text: $model)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Reset to defaults") {
                    baseURL = Agent.defaultBaseURL
                    model = Agent.defaultModel
                }
            } header: {
                Text("Server")
            } footer: {
                Text("Any server speaking the Anthropic Messages API works, for example one on your local network. On api.anthropic.com, a declined request is retried on another model automatically.")
            }

            Section {
                Text("The agent gets your question, the list of analysis blocks and a short session summary (activity, duration, sensors). Raw sensor data never leaves the iPhone.")
                    .font(.footnote)
            } header: {
                Text("Privacy")
            }
        }
        .navigationTitle("Agent")
        .onDisappear(perform: save)
    }

    private func save() {
        AgentConfig.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        AgentConfig.settings = Agent.Settings(
            baseURL: baseURL.trimmingCharacters(in: .whitespaces).isEmpty ? Agent.defaultBaseURL : baseURL.trimmingCharacters(in: .whitespaces),
            model: model.trimmingCharacters(in: .whitespaces).isEmpty ? Agent.defaultModel : model.trimmingCharacters(in: .whitespaces))
    }
}
