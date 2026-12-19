import SwiftUI
import Core

/// Home: pick an activity, see saved sessions and permissions.
struct WatchHomeView: View {
    @StateObject private var permissions = PermissionsModel()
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
                    ForEach(ActivityKind.allCases, id: \.self) { activity in
                        NavigationLink {
                            StartView(activity: activity)
                        } label: {
                            Label(activity.title, systemImage: activity.symbol)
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
