import CoreMotion
import Core

/// Barometer: relative altitude and pressure, a few Hz.
final class AltitudeSource {
    private let altimeter = CMAltimeter()
    private let queue = OperationQueue()

    func start(clock: SessionClock, store: SessionStore) {
        guard CMAltimeter.isRelativeAltitudeAvailable() else { return }
        altimeter.startRelativeAltitudeUpdates(to: queue) { data, _ in
            guard let data else { return }
            store.append(.altitude, [Sample(time: clock.time(motionTimestamp: data.timestamp), values: [
                data.relativeAltitude.doubleValue,
                data.pressure.doubleValue,
            ])])
        }
    }

    func stop() {
        altimeter.stopRelativeAltitudeUpdates()
    }
}
