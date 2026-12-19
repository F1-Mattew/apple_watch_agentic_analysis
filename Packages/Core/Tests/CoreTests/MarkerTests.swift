import Foundation
import Testing
@testable import Core

@Test func notesAreSavedOnTheirMarker() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let watch = DeviceCapabilities(
        model: "Watch", osVersion: "26.0",
        accelMaxHz: 800, deviceMotionMaxHz: 200,
        hasGPS: true, hasBarometer: true
    )
    let plan = RecordingPlan(activity: .football, mode: .maximum, capabilities: watch)
    let store = try SessionStore(root: root, manifest: SessionManifest(plan: plan, capabilities: watch, startDate: Date(), batteryStart: nil))

    store.mark(Marker(time: 10))
    store.mark(Marker(time: 20))
    store.annotate(markerAt: 1, label: "  But de la tête \n")
    store.annotate(markerAt: 0, label: "   ")
    store.annotate(markerAt: 5, label: "no such marker")

    // Already on disk, even if the app is killed now.
    let saved = try #require(SessionStore.list(root: root).first)
    #expect(saved.markers == [Marker(time: 10), Marker(time: 20, label: "But de la tête")])
}
