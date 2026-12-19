import CoreLocation
import Core

/// Tracks and requests every permission the app needs.
@MainActor
final class PermissionsModel: NSObject, ObservableObject {
    @Published private(set) var statuses: [Permission: PermissionStatus] = [:]

    private let locationManager = CLLocationManager()

    override init() {
        super.init()
        locationManager.delegate = self
        refresh()
    }

    var allGranted: Bool {
        Permission.allCases.allSatisfy { statuses[$0] == .granted }
    }

    func status(of permission: Permission) -> PermissionStatus {
        statuses[permission] ?? .notDetermined
    }

    func refresh() {
        statuses[.health] = HealthAccess.status
        statuses[.motion] = MotionAccess.status
        statuses[.location] = Self.map(locationManager.authorizationStatus)
    }

    /// Asks one permission at a time so prompts don't overlap.
    func requestAll() async {
        try? await HealthAccess.request()
        await MotionAccess.request()
        if locationManager.authorizationStatus == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        }
        refresh()
    }

    nonisolated static func map(_ status: CLAuthorizationStatus) -> PermissionStatus {
        switch status {
        case .authorizedAlways, .authorizedWhenInUse: .granted
        case .denied, .restricted: .denied
        default: .notDetermined
        }
    }
}

extension PermissionsModel: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = Self.map(manager.authorizationStatus)
        Task { @MainActor in
            self.statuses[.location] = status
        }
    }
}
