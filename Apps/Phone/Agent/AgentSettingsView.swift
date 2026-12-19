import SwiftUI
import Core

/// Provider, key, server and model for the agent.
struct AgentSettingsView: View {
    @State private var settings = AgentConfig.settings
    @State private var apiKey = AgentConfig.apiKey ?? ""

    private var provider: AgentProvider { AgentProvider.with(id: settings.provider) }

    var body: some View {
        Form {
            Section {
                Picker("Provider", selection: providerBinding) {
                    ForEach(AgentProvider.all) { Text($0.name).tag($0.id) }
                }
            } footer: {
                Text(provider.note)
            }

            if let keyURL = provider.keyURL.flatMap(URL.init(string:)) {
                Section {
                    SecureField("API key", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Link("Get a key", destination: keyURL)
                } header: {
                    Text("API key")
                } footer: {
                    Text("Stored in this iPhone's Keychain only.")
                }
            }

            Section {
                TextField("Server", text: $settings.baseURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Model", text: $settings.model)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Reset to defaults") { settings = provider.settings }
            } header: {
                Text("Server")
            } footer: {
                Text(settings.usesAnthropicAPI
                     ? "A declined request is retried on another model automatically."
                     : "Change the model if the provider renamed it.")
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

    /// Switching provider saves the current key and loads the other one.
    private var providerBinding: Binding<String> {
        Binding(
            get: { settings.provider },
            set: { id in
                save()
                settings = AgentProvider.with(id: id).settings
                apiKey = AgentConfig.apiKey(for: id) ?? ""
            }
        )
    }

    private func save() {
        AgentConfig.setAPIKey(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: settings.provider)
        var s = settings
        s.baseURL = s.baseURL.trimmingCharacters(in: .whitespaces)
        s.model = s.model.trimmingCharacters(in: .whitespaces)
        if s.baseURL.isEmpty { s.baseURL = provider.settings.baseURL }
        if s.model.isEmpty { s.model = provider.settings.model }
        AgentConfig.settings = s
    }
}
