import CoreMotion
import Core

/// Motion permission. iOS and watchOS show the prompt on the first activity query.
enum MotionAccess {
    static var status: PermissionStatus {
        switch CMMotionActivityManager.authorizationStatus() {
        case .authorized: return .granted
        case .denied, .restricted: return .denied
        default: return .notDetermined
        }
    }

    static func request() async {
        guard CMMotionActivityManager.isActivityAvailable() else { return }
        let manager = CMMotionActivityManager()
        let now = Date()
        // An empty query is enough to trigger the prompt.
        await withCheckedContinuation { continuation in
            manager.queryActivityStarting(from: now, to: now, to: .main) { _, _ in
                continuation.resume()
            }
        }
    }
}
