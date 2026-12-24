import Foundation

/// Writes one stream to disk in one-minute chunk files.
/// Data is flushed every few seconds so a crash loses very little.
/// Not thread-safe: `SessionStore` guards it with a lock.
final class ChunkedStreamWriter {
    let kind: SensorKind
    let directory: URL
    let chunkDuration: Double
    let flushInterval: Double
    let gapThreshold: Double?

    private(set) var stats = StreamStats()
    /// Set by a pause, so the hole is not counted as a gap.
    var afterPause = false
    private var chunkIndex: Int?
    private var buffer = Data()
    private var lastFlushTime: Double = 0

    init(kind: SensorKind, directory: URL, expectedHz: Double?, chunkDuration: Double = 60, flushInterval: Double = 5) {
        self.kind = kind
        self.directory = directory
        self.chunkDuration = chunkDuration
        self.flushInterval = flushInterval
        // A gap is a pause longer than 3 expected intervals (and at least 50 ms).
        self.gapThreshold = expectedHz.map { max(3 / $0, 0.05) }
    }

    func append(_ sample: Sample) throws {
        let index = max(0, Int((sample.time / chunkDuration).rounded(.down)))
        if index != chunkIndex {
            try flush()
            chunkIndex = index
            let start = Double(index) * chunkDuration
            // Reopening an existing chunk only appends records.
            if !FileManager.default.fileExists(atPath: fileURL(index).path) {
                buffer.append(ChunkFormat.header(kind: kind, chunkStart: start))
            }
        }
        let start = Double(index) * chunkDuration
        ChunkFormat.appendRecord(sample, kind: kind, chunkStart: start, to: &buffer)
        stats.add(time: sample.time, gapThreshold: gapThreshold, afterPause: afterPause)
        afterPause = false

        if sample.time - lastFlushTime >= flushInterval {
            try flush()
            lastFlushTime = sample.time
        }
    }

    func flush() throws {
        guard let chunkIndex, !buffer.isEmpty else { return }
        let url = fileURL(chunkIndex)
        if FileManager.default.fileExists(atPath: url.path) {
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: buffer)
        } else {
            try buffer.write(to: url)
        }
        stats.bytes += buffer.count
        buffer.removeAll(keepingCapacity: true)
    }

    func fileURL(_ index: Int) -> URL {
        directory.appendingPathComponent(String(format: "%04d.bin", index))
    }
}
