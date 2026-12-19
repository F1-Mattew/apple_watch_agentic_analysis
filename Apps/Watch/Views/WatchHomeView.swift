import SwiftUI
import Core

/// Home: pick an activity, see saved sessions and permissions.
struct WatchHomeView: View {
    @StateObject private var permissions = PermissionsModel()
    @ObservedObject private var types = SessionTypeStore.shared
    @State private var capabilities: DeviceCapabilities?

    var body: some View {
        NavigationStack {
            List {
                if !permissions.allGranted {
                    Section("Access") {
                        PermissionsList(model: permissions)
                        Button("Allow access") {
                            Task { await permissions.requestAll() }
                        }
                    }
                }

                Section("Start") {
                    // Custom types made on the iPhone come first.
                    ForEach(types.custom + SessionType.builtIns) { type in
                        NavigationLink {
                            StartView(type: type)
                        } label: {
                            Label(type.name, systemImage: type.symbol)
                        }
                    }
                }

                Section {
                    NavigationLink("Sessions") { SessionsListView() }
                    if let capabilities {
                        NavigationLink("This watch") {
                            List { CapabilitiesList(capabilities: capabilities) }
                        }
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
        .environmentObject(RecordingController.shared)
}
