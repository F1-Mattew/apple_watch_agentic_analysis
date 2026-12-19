import CoreLocation
import Core

/// GPS fixes (about 1 Hz) and compass heading.
final class LocationSource: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var store: SessionStore?
    private var startDate = Date()

    func start(gps: Bool, compass: Bool, startDate: Date, store: SessionStore) {
        self.store = store
        self.startDate = startDate
        manager.delegate = self
        if gps {
            manager.desiredAccuracy = kCLLocationAccuracyBest
            manager.distanceFilter = kCLDistanceFilterNone
            manager.startUpdatingLocation()
        }
        if compass && CLLocationManager.headingAvailable() {
            manager.headingFilter = kCLHeadingFilterNone
            manager.startUpdatingHeading()
        }
    }

    func stop() {
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
        store = nil
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let samples = locations.map { l in
            Sample(time: l.timestamp.timeIntervalSince(startDate), values: [
                l.coordinate.latitude, l.coordinate.longitude, l.altitude,
                l.horizontalAccuracy, l.verticalAccuracy,
                l.speed, l.course, l.speedAccuracy,
            ])
        }
        store?.append(.location, samples)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading heading: CLHeading) {
        let sample = Sample(time: heading.timestamp.timeIntervalSince(startDate), values: [
            heading.magneticHeading, heading.trueHeading, heading.headingAccuracy,
        ])
        store?.append(.heading, [sample])
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("Location error: \(error)")
    }
}
