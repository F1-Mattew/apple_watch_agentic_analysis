import Foundation
import Testing
@testable import Core

private func tempDir() -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private let series8 = DeviceCapabilities(
    model: "Watch", osVersion: "26.0",
    accelMaxHz: 800, deviceMotionMaxHz: 200,
    hasGPS: true, hasBarometer: true
)

@Test func chunkRoundTrip() throws {
    var data = ChunkFormat.header(kind: .accelerometer, chunkStart: 60)
    let samples = [
        Sample(time: 60.00125, values: [0.1, -0.2, 0.98]),
        Sample(time: 60.0025, values: [0.11, -0.21, 0.97]),
    ]
    for s in samples {
        ChunkFormat.appendRecord(s, kind: .accelerometer, chunkStart: 60, to: &data)
    }
    #expect(data.count == ChunkFormat.headerSize + 2 * ChunkFormat.recordSize(for: .accelerometer))

    let decoded = try ChunkFormat.decode(data)
    #expect(decoded.kind == .accelerometer)
    #expect(decoded.samples.count == 2)
    #expect(abs(decoded.samples[0].time - 60.00125) < 1e-5)
    #expect(abs(decoded.samples[1].values[2] - 0.97) < 1e-6)
}

@Test func locationKeepsFullPrecision() throws {
    var data = ChunkFormat.header(kind: .location, chunkStart: 0)
    let lat = 48.856613_123
    ChunkFormat.appendRecord(Sample(time: 1, values: [lat, 2.352222]), kind: .location, chunkStart: 0, to: &data)
    let decoded = try ChunkFormat.decode(data)
    #expect(decoded.samples[0].values[0] == lat)
    // Missing fields become NaN.
    #expect(decoded.samples[0].values[7].isNaN)
}

@Test func partialRecordIsIgnored() throws {
    var data = ChunkFormat.header(kind: .heartRate, chunkStart: 0)
    ChunkFormat.appendRecord(Sample(time: 1, values: [120]), kind: .heartRate, chunkStart: 0, to: &data)
    data.append(contentsOf: [1, 2, 3])
    #expect(try ChunkFormat.decode(data).samples.count == 1)
}

@Test func decimatorKeepsOneInFour() {
    var d = Decimator(from: 800, to: 200)
    let kept = (0..<800).filter { _ in d.keep() }.count
    #expect(kept == 200)
}

@Test func statsCountGaps() {
    var stats = StreamStats()
    for t in [0.0, 0.01, 0.02, 0.5, 0.51] {
        stats.add(time: t, gapThreshold: 0.05)
    }
    #expect(stats.sampleCount == 5)
    #expect(stats.gapCount == 1)
    #expect(abs(stats.maxGap - 0.48) < 1e-9)
}

@Test func planFollowsActivity() {
    let basket = RecordingPlan(activity: .basketball, mode: .maximum, capabilities: series8)
    #expect(!basket.gps)
    #expect(!basket.compass)
    #expect(basket.barometer)

    let footEco = RecordingPlan(activity: .football, mode: .economy, capabilities: series8)
    #expect(footEco.gps)
    #expect(footEco.rates.accelerometerHz == nil)
    #expect(!footEco.barometer)
}

@Test func storeWritesMinuteChunks() throws {
    let root = tempDir()
    let plan = RecordingPlan(activity: .football, mode: .maximum, capabilities: series8)
    let manifest = SessionManifest(plan: plan, capabilities: series8, startDate: Date(), batteryStart: 0.9)
    let store = try SessionStore(root: root, manifest: manifest)

    // 2.5 minutes of 800 Hz accel, sent in 1 s batches.
    for second in 0..<150 {
        let batch = (0..<800).map { i in
            Sample(time: Double(second) + Double(i) / 800, values: [0, 0, 1])
        }
        store.append(.accelerometer, batch)
    }
    store.mark(Marker(time: 42, label: "goal"))
    let final = store.finish(endDate: manifest.startDate.addingTimeInterval(150), batteryEnd: 0.85)

    let stats = try #require(final.streams[.accelerometer])
    #expect(stats.sampleCount == 120_000)
    #expect(stats.gapCount == 0)
    #expect(abs(stats.meanHz - 800) < 0.1)

    // Three chunk files: minute 0, 1 and 2.
    let folder = store.directory.appendingPathComponent("accelerometer")
    let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    #expect(files == ["0000.bin", "0001.bin", "0002.bin"])

    // Every sample is on disk.
    var total = 0
    var bytes = 0
    for file in files {
        let data = try Data(contentsOf: folder.appendingPathComponent(file))
        bytes += data.count
        total += try ChunkFormat.decode(data).samples.count
    }
    #expect(total == 120_000)
    #expect(bytes == stats.bytes)

    // Manifest is listed and complete.
    let listed = SessionStore.list(root: root)
    #expect(listed.count == 1)
    #expect(listed[0].markers == [Marker(time: 42, label: "goal")])
    #expect(listed[0].streams[.accelerometer]?.sampleCount == 120_000)
    #expect(abs((listed[0].batteryPerHour ?? 0) - 120) < 0.01)

    try SessionStore.delete(id: manifest.id, root: root)
    #expect(SessionStore.list(root: root).isEmpty)
}
