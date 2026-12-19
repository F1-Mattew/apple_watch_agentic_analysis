import SwiftUI
import CoreLocation
import WatchKit
import Core

/// Walk to each corner of the field and tap. One instruction at a time.
struct CalibrationView: View {
    @StateObject private var gps = FixReader()
    @State private var corners: [Coordinate] = []
    @Environment(\.dismiss) private var dismiss

    /// Good enough to place a corner.
    private let maxAccuracy = 15.0

    var body: some View {
        VStack(spacing: 8) {
            Text("Corner \(corners.count + 1) of 4")
                .font(.headline)
            Text(corners.isEmpty ? "Stand on a corner and tap" : "Walk to the next corner, then tap")
                .font(.caption2)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            Button {
                guard let fix = gps.fix else { return }
                corners.append(Coordinate(lat: fix.coordinate.latitude, lon: fix.coordinate.longitude))
                WKInterfaceDevice.current().play(.click)
                if corners.count == 4 {
                    FieldStore.save(FieldCalibration(corners: corners))
                    WKInterfaceDevice.current().play(.success)
                    dismiss()
                }
            } label: {
                Label("Here", systemImage: "mappin.and.ellipse")
                    .frame(maxWidth: .infinity)
            }
            .tint(.green)
            .disabled(!isReady)

            Text(gpsStatus)
                .font(.caption2)
                .foregroundStyle(isReady ? .green : .orange)
        }
        .navigationTitle("Field")
        .onAppear { gps.start() }
        .onDisappear { gps.stop() }
    }

    private var isReady: Bool {
        guard let fix = gps.fix else { return false }
        return fix.horizontalAccuracy >= 0 && fix.horizontalAccuracy <= maxAccuracy
    }

    private var gpsStatus: String {
        guard let fix = gps.fix else { return "Waiting for GPS…" }
        return String(format: "GPS ±%.0f m", fix.horizontalAccuracy)
    }
}

/// Latest GPS fix, for calibration only.
@MainActor
final class FixReader: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var fix: CLLocation?
    private let manager = CLLocationManager()

    func start() {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.startUpdatingLocation()
    }

    func stop() {
        manager.stopUpdatingLocation()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        Task { @MainActor in self.fix = last }
    }
}

/// Remembers the last field, so the same pitch needs no new calibration.
enum FieldStore {
    private static let key = "field.last"

    static func load() -> FieldCalibration? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(FieldCalibration.self, from: data)
    }

    static func save(_ field: FieldCalibration) {
        UserDefaults.standard.set(try? JSONEncoder().encode(field), forKey: key)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
