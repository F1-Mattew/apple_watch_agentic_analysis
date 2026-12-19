import HealthKit
import Core

/// Runs the HealthKit workout. It keeps the app alive and unlocks 800 Hz sensors.
final class WorkoutSession: NSObject {
    /// Called with each new heart rate reading (date, bpm).
    var onHeartRate: ((Date, Double) -> Void)?

    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var lastHeartRateDate: Date?

    func start(activity: ActivityKind, at date: Date) async throws {
        let config = HKWorkoutConfiguration()
        config.activityType = activity.workoutType
        config.locationType = activity.usesGPS ? .outdoor : .indoor

        let store = HealthAccess.store
        let session = try HKWorkoutSession(healthStore: store, configuration: config)
        let builder = session.associatedWorkoutBuilder()
        builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: config)
        builder.delegate = self
        self.session = session
        self.builder = builder

        session.startActivity(with: date)
        try await builder.beginCollection(at: date)
    }

    /// Ends the workout and saves it to Apple Health.
    func end(at date: Date) async {
        session?.end()
        guard let builder else { return }
        do {
            try await builder.endCollection(at: date)
            _ = try await builder.finishWorkout()
        } catch {
            print("Workout end failed: \(error)")
        }
        session = nil
        self.builder = nil
    }
}

extension WorkoutSession: HKLiveWorkoutBuilderDelegate {
    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let type = HKQuantityType(.heartRate)
        guard collectedTypes.contains(type),
              let stats = workoutBuilder.statistics(for: type),
              let quantity = stats.mostRecentQuantity(),
              let interval = stats.mostRecentQuantityDateInterval(),
              interval.end != lastHeartRateDate
        else { return }

        lastHeartRateDate = interval.end
        let bpm = quantity.doubleValue(for: .count().unitDivided(by: .minute()))
        onHeartRate?(interval.end, bpm)
    }
}

extension ActivityKind {
    var workoutType: HKWorkoutActivityType {
        switch self {
        case .football: .soccer
        case .basketball: .basketball
        case .free: .other
        }
    }
}
