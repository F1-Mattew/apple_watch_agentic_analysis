import AppIntents
import Core

/// "Start football with Agentic"
struct StartSessionIntent: AppIntent {
    static let title: LocalizedStringResource = "Start session"
    static let description = IntentDescription("Starts recording with the last capture mode of the activity.")
    static let openAppWhenRun = true

    @Parameter(title: "Activity")
    var activity: ActivityOption

    init() {}

    init(activity: ActivityOption) {
        self.activity = activity
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await QuickStart.start(activity.kind)
        return .result()
    }
}

/// "Mark with Agentic"
struct MarkIntent: AppIntent {
    static let title: LocalizedStringResource = "Add a mark"
    static let description = IntentDescription("Marks the current moment of the session.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let index = RecordingController.shared.mark() else {
            return .result(dialog: "No session running.")
        }
        return .result(dialog: "Mark \(index + 1) saved.")
    }
}

/// "End session with Agentic"
struct EndSessionIntent: AppIntent {
    static let title: LocalizedStringResource = "End session"
    static let description = IntentDescription("Stops recording and sends the session to the iPhone.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        await RecordingController.shared.stop()
        return .result()
    }
}

struct WatchShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartSessionIntent(), phrases: [
            "Start \(\.$activity) with \(.applicationName)",
            "Start a session with \(.applicationName)",
        ], shortTitle: "Start session", systemImageName: "play.fill")
        AppShortcut(intent: MarkIntent(), phrases: [
            "Mark with \(.applicationName)",
        ], shortTitle: "Mark", systemImageName: "flag.fill")
        AppShortcut(intent: EndSessionIntent(), phrases: [
            "End session with \(.applicationName)",
        ], shortTitle: "End session", systemImageName: "stop.fill")
    }
}
