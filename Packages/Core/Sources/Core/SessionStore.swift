import Foundation

/// Records one session on disk:
///   <root>/<session id>/manifest.json
///   <root>/<session id>/<stream>/0000.bin, 0001.bin, ...
/// Thread-safe: sensors call it from their own queues.
public final class SessionStore: @unchecked Sendable {
    public let directory: URL
    private var manifest: SessionManifest
    private var writers: [SensorKind: ChunkedStreamWriter] = [:]
    private let lock = NSLock()
    private var lastManifestSave: Date = .distantPast
    /// Sees every sample after it is written (live values). Set before sensors start.
    public var onAppend: (@Sendable (SensorKind, [Sample]) -> Void)?

    public init(root: URL, manifest: SessionManifest) throws {
        self.manifest = manifest
        self.directory = root.appendingPathComponent(manifest.id.uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try saveManifest()
    }

    public var snapshot: SessionManifest {
        locked { current() }
    }

    public func append(_ kind: SensorKind, _ samples: [Sample]) {
        guard !samples.isEmpty else { return }
        locked {
            do {
                let writer = try writer(for: kind)
                for sample in samples {
                    try writer.append(sample)
                }
            } catch {
                record(error, kind: kind)
            }
            // Keep the manifest fresh in case the app is killed.
            if Date().timeIntervalSince(lastManifestSave) > 30 {
                try? saveManifest()
            }
        }
        onAppend?(kind, samples)
    }

    public func mark(_ marker: Marker) {
        locked {
            manifest.markers.append(marker)
            try? saveManifest()
        }
    }

    /// Notes a pause and writes everything to disk.
    public func beginPause(at time: Double, automatic: Bool) {
        locked {
            for (kind, writer) in writers {
                do { try writer.flush() } catch { record(error, kind: kind) }
                // These two keep recording during a pause.
                if kind != .altitude && kind != .heartRate { writer.afterPause = true }
            }
            manifest.pauses = (manifest.pauses ?? []) + [SessionPause(start: time, automatic: automatic)]
            try? saveManifest()
        }
    }

    public func endPause(at time: Double, byUser: Bool) {
        locked {
            guard let i = manifest.pauses?.indices.last, manifest.pauses?[i].end == nil else { return }
            manifest.pauses?[i].end = time
            manifest.pauses?[i].resumedByUser = byUser
            try? saveManifest()
        }
    }

    /// Adds a note to an existing marker. Blank text is ignored.
    public func annotate(markerAt index: Int, label: String) {
        let text = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        locked {
            guard manifest.markers.indices.contains(index) else { return }
            manifest.markers[index].label = text
            try? saveManifest()
        }
    }

    /// Flushes everything and writes the final manifest.
    @discardableResult
    public func finish(endDate: Date, batteryEnd: Double?) -> SessionManifest {
        locked {
            for (kind, writer) in writers {
                do { try writer.flush() } catch { record(error, kind: kind) }
            }
            manifest.endDate = endDate
            manifest.batteryEnd = batteryEnd
            try? saveManifest()
            return current()
        }
    }

    // MARK: - Private (call with lock held)

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private func writer(for kind: SensorKind) throws -> ChunkedStreamWriter {
        if let writer = writers[kind] { return writer }
        let folder = directory.appendingPathComponent(kind.rawValue)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let writer = ChunkedStreamWriter(kind: kind, directory: folder, expectedHz: manifest.plan.expectedHz(for: kind))
        writers[kind] = writer
        return writer
    }

    private func current() -> SessionManifest {
        var copy = manifest
        for (kind, writer) in writers {
            copy.streams[kind] = writer.stats
        }
        return copy
    }

    private func saveManifest() throws {
        manifest = current()
        let data = try Self.encoder.encode(manifest)
        try data.write(to: directory.appendingPathComponent("manifest.json"), options: .atomic)
        lastManifestSave = Date()
    }

    private func record(_ error: Error, kind: SensorKind) {
        // Keep the list short.
        if manifest.errors.count < 20 {
            manifest.errors.append("\(kind.rawValue): \(error.localizedDescription)")
        }
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

public extension SessionStore {
    /// All sessions saved under `root`, newest first.
    static func list(root: URL) -> [SessionManifest] {
        let folders = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return folders
            .compactMap { folder in
                let url = folder.appendingPathComponent("manifest.json")
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? decoder.decode(SessionManifest.self, from: data)
            }
            .sorted { $0.startDate > $1.startDate }
    }

    /// Closes sessions cut short by a crash or an empty battery, so they get sent too.
    /// Call only when nothing is recording.
    static func finishInterrupted(root: URL) {
        for var manifest in list(root: root) where manifest.endDate == nil {
            let last = manifest.streams.values.compactMap(\.lastTime).max() ?? 0
            manifest.endDate = manifest.startDate.addingTimeInterval(last)
            manifest.errors.append("The app stopped before End")
            let url = root.appendingPathComponent(manifest.id.uuidString).appendingPathComponent("manifest.json")
            try? encoder.encode(manifest).write(to: url, options: .atomic)
        }
    }

    static func delete(id: UUID, root: URL) throws {
        try FileManager.default.removeItem(at: root.appendingPathComponent(id.uuidString))
    }
}
