import CoreMotion
import Core

/// Barometer: relative altitude and pressure, a few Hz.
final class AltitudeSource {
    private let altimeter = CMAltimeter()
    private let queue = OperationQueue()

    func start(uptimeAtStart t0: TimeInterval, store: SessionStore) {
        guard CMAltimeter.isRelativeAltitudeAvailable() else { return }
        altimeter.startRelativeAltitudeUpdates(to: queue) { data, _ in
            guard let data else { return }
            store.append(.altitude, [Sample(time: data.timestamp - t0, values: [
                data.relativeAltitude.doubleValue,
                data.pressure.doubleValue,
            ])])
        }
    }

    func stop() {
        altimeter.stopRelativeAltitudeUpdates()
    }
}
