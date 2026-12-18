import SwiftUI
import Core

/// M0 screen: permissions and what this watch can capture.
struct WatchHomeView: View {
    @StateObject private var permissions = PermissionsModel()
    @State private var capabilities: DeviceCapabilities?

    var body: some View {
        NavigationStack {
            List {
                Section("Access") {
                    PermissionsList(model: permissions)
                    if !permissions.allGranted {
                        Button("Allow access") {
                            Task { await permissions.requestAll() }
                        }
                    }
                }
                if let capabilities {
                    Section("This watch") {
                        CapabilitiesList(capabilities: capabilities)
                    }
                }
            }
            .navigationTitle("Agentic")
        }
        .onAppear {
            capabilities = CapabilityDetector.detect()
            permissions.refresh()
        }
    }
}

#Preview {
    WatchHomeView()
}
