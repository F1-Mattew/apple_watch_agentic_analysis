import SwiftUI
import Core

/// Permissions, capture modes and phone capabilities.
struct SettingsView: View {
    @StateObject private var permissions = PermissionsModel()
    @State private var capabilities: DeviceCapabilities?

    var body: some View {
        List {
                Section {
                    PermissionsList(model: permissions)
                    if !permissions.allGranted {
                        Button("Allow access") {
                            Task { await permissions.requestAll() }
                        }
                    }
                } header: {
                    Text("Access")
                } footer: {
                    Text("Your data stays on this iPhone unless you choose otherwise.")
                }

                Section {
                    NavigationLink {
                        AgentSettingsView()
                    } label: {
                        Label("Agent", systemImage: "sparkles")
                    }
                }

                Section("Capture modes") {
                    ForEach(CaptureMode.allCases, id: \.self) { mode in
                        LabeledContent(mode.title, value: Self.summary(of: mode))
                    }
                }

                if let capabilities {
                    Section("This iPhone") {
                        CapabilitiesList(capabilities: capabilities)
                    }
                }
        }
        .navigationTitle("Settings")
        .onAppear {
            capabilities = CapabilityDetector.detect()
            permissions.refresh()
        }
    }

    /// e.g. "Accel 800 Hz · Motion 200 Hz"
    private static func summary(of mode: CaptureMode) -> String {
        let accel = mode.accelerometerHz.map { "Accel \($0) Hz · " } ?? ""
        return accel + "Motion \(mode.deviceMotionHz) Hz"
    }
}

#Preview {
    NavigationStack { SettingsView() }
}
