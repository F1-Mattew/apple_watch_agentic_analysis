import Foundation
import Testing
@testable import Core

private func tempDir() -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func recordedSession(root: URL) throws -> SessionStore {
    let caps = DeviceCapabilities(model: "Watch", osVersion: "26.0", accelMaxHz: 800, deviceMotionMaxHz: 200, hasGPS: true, hasBarometer: true)
    let plan = RecordingPlan(activity: .football, mode: .maximum, capabilities: caps)
    let store = try SessionStore(root: root, manifest: SessionManifest(plan: plan, capabilities: caps, startDate: Date(), batteryStart: 1))
    // 70 s of 100 Hz accel, so two chunk files.
    store.append(.accelerometer, (0..<7000).map { Sample(time: Double($0) / 100, values: [0.1, 0.2, Double($0)]) })
    store.append(.heartRate, [Sample(time: 1, values: [120]), Sample(time: 6, values: [125])])
    store.mark(Marker(time: 3, label: "shot, left"))
    store.finish(endDate: Date(), batteryEnd: 0.99)
    return store
}

@Test func parquetLayout() {
    let data = ParquetWriter.encode([
        .init(name: "time", values: [0, 1, 2]),
        .init(name: "x", values: [1.5, .nan, 3]),
    ])
    let bytes = [UInt8](data)
    #expect(Array(bytes.prefix(4)) == Array("PAR1".utf8))
    #expect(Array(bytes.suffix(4)) == Array("PAR1".utf8))
    let footerLength = Int(bytes.readLE(at: bytes.count - 8) as UInt32)
    #expect(footerLength > 0 && footerLength < bytes.count)
}

@Test func exportWritesAllFiles() throws {
    let root = tempDir()
    let store = try recordedSession(root: root)
    let out = tempDir()
    let files = try SessionExporter.export(sessionDir: store.directory, to: out)
    let names = Set(files.map(\.lastPathComponent))
    #expect(names == ["accelerometer.csv", "accelerometer.parquet", "heartRate.csv", "heartRate.parquet", "manifest.json", "markers.csv"])

    let csv = try String(contentsOf: out.appendingPathComponent("accelerometer.csv"), encoding: .utf8)
    let lines = csv.split(separator: "\n")
    #expect(lines.first == "time,x,y,z")
    #expect(lines.count == 7001)

    let markers = try String(contentsOf: out.appendingPathComponent("markers.csv"), encoding: .utf8)
    #expect(markers.contains("\"shot, left\""))

    // Writes a fixture for the pyarrow check in CI, when asked.
    if let dir = ProcessInfo.processInfo.environment["PARQUET_FIXTURE_DIR"] {
        try? FileManager.default.removeItem(atPath: dir)
        try SessionExporter.export(sessionDir: store.directory, to: URL(fileURLWithPath: dir))
    }
}

@Test func sessionFilesListAndCheck() throws {
    let root = tempDir()
    let store = try recordedSession(root: root)
    let files = SessionFiles.list(in: store.directory)
    #expect(files == ["accelerometer/0000.bin", "accelerometer/0001.bin", "heartRate/0000.bin", "manifest.json"])
    #expect(SessionFiles.isComplete(store.directory, expected: files))
    #expect(!SessionFiles.isComplete(store.directory, expected: files + ["location/0000.bin"]))
    #expect(SessionFiles.isSafe("accelerometer/0000.bin"))
    #expect(!SessionFiles.isSafe("../secrets"))
    #expect(!SessionFiles.isSafe("/etc/passwd"))
}
