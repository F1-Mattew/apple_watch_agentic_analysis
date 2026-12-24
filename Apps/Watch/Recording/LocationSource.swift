import CoreLocation
import Core

/// GPS fixes (about 1 Hz) and compass heading.
final class LocationSource: NSObject, CLLocationManagerDelegate {
    /// Raw fixes, also used for the Apple Health route.
    var onLocations: (([CLLocation]) -> Void)?

    private let manager = CLLocationManager()
    private var store: SessionStore?
    private var clock: SessionClock?
    private var paused = false

    func start(gps: Bool, compass: Bool, clock: SessionClock, store: SessionStore) {
        self.store = store
        self.clock = clock
        paused = false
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

    /// Lets the GPS rest without stopping updates: they may not restart
    /// while the screen is off.
    func setPaused(_ paused: Bool) {
        self.paused = paused
        manager.desiredAccuracy = paused ? kCLLocationAccuracyThreeKilometers : kCLLocationAccuracyBest
        manager.distanceFilter = paused ? 1000 : kCLDistanceFilterNone
    }

    func stop() {
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
        store = nil
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let clock, !paused else { return }
        // The first fix can be a cached one from before the session.
        let samples = locations.compactMap { l -> Sample? in
            guard let time = clock.time(date: l.timestamp) else { return nil }
            return Sample(time: time, values: [
                l.coordinate.latitude, l.coordinate.longitude, l.altitude,
                l.horizontalAccuracy, l.verticalAccuracy,
                l.speed, l.course, l.speedAccuracy,
            ])
        }
        store?.append(.location, samples)
        onLocations?(locations.filter { clock.time(date: $0.timestamp) != nil })
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading heading: CLHeading) {
        guard let time = clock?.time(date: heading.timestamp) else { return }
        let sample = Sample(time: time, values: [
            heading.magneticHeading, heading.trueHeading, heading.headingAccuracy,
        ])
        store?.append(.heading, [sample])
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("Location error: \(error)")
    }
}
