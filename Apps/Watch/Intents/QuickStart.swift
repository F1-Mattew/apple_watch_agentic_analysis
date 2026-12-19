import Foundation
import Core

/// Starts a session without the start screen (complication, Siri).
@MainActor
enum QuickStart {
    /// Same key as the start screen, so the last chosen mode is used.
    static func mode(for activity: ActivityKind) -> CaptureMode {
        UserDefaults.standard.string(forKey: "mode.\(activity.rawValue)").flatMap(CaptureMode.init(rawValue:)) ?? activity.defaultMode
    }

    static func start(_ activity: ActivityKind) async {
        let recorder = RecordingController.shared
        guard case .idle = recorder.state else { return }
        let calibration = activity == .football ? FieldStore.load() : nil
        await recorder.start(activity: activity, mode: mode(for: activity), calibration: calibration)
    }

    /// agenticwatch://start/football
    static func activity(from url: URL) -> ActivityKind? {
        guard url.scheme == "agenticwatch", url.host == "start" else { return nil }
        return ActivityKind(rawValue: url.lastPathComponent)
    }
}
