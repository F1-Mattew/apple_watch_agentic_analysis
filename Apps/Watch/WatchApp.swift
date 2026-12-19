import SwiftUI

@main
struct WatchApp: App {
    @ObservedObject private var recorder = RecordingController.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(recorder)
                // Tap on the "Start" complication: agenticwatch://start/football
                .onOpenURL { url in
                    guard let activity = QuickStart.activity(from: url) else { return }
                    Task { await QuickStart.start(activity) }
                }
        }
    }
}

/// Shows the session screens on top of everything while recording.
struct RootView: View {
    @EnvironmentObject private var recorder: RecordingController

    var body: some View {
        switch recorder.state {
        case .idle, .starting:
            WatchHomeView()
                .alert("Could not start", isPresented: hasError) {
                    Button("OK") { recorder.errorMessage = nil }
                } message: {
                    Text(recorder.errorMessage ?? "")
                }
        case .recording:
            RecordingView()
        case .finished(let manifest):
            SummaryView(manifest: manifest)
        }
    }

    private var hasError: Binding<Bool> {
        Binding(
            get: { recorder.errorMessage != nil },
            set: { if !$0 { recorder.errorMessage = nil } }
        )
    }
}
