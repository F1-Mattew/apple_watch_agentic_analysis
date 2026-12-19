import HealthKit
import Core

/// HealthKit types the app reads and writes.
enum HealthAccess {
    static let store = HKHealthStore()

    /// Written at the end of a session.
    static let shareTypes: Set<HKSampleType> = [
        HKObjectType.workoutType(),
        HKSeriesType.workoutRoute(),
        HKQuantityType(.heartRate),
        HKQuantityType(.activeEnergyBurned),
        HKQuantityType(.distanceWalkingRunning),
    ]

    /// Read for live stats and fitness context.
    static let readTypes: Set<HKObjectType> = shareTypes.union([
        HKQuantityType(.restingHeartRate),
        HKQuantityType(.heartRateVariabilitySDNN),
        HKQuantityType(.vo2Max),
        HKQuantityType(.oxygenSaturation),
        HKQuantityType(.appleSleepingWristTemperature),
    ])

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    static func request() async throws {
        guard isAvailable else { return }
        try await store.requestAuthorization(toShare: shareTypes, read: readTypes)
    }

    /// HealthKit only exposes write status, so we check workouts.
    static var status: PermissionStatus {
        guard isAvailable else { return .denied }
        switch store.authorizationStatus(for: HKObjectType.workoutType()) {
        case .sharingAuthorized: return .granted
        case .sharingDenied: return .denied
        default: return .notDetermined
        }
    }
}
