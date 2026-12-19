import Foundation

/// Turns a recorded session folder into CSV and Parquet files.
public enum SessionExporter {
    public enum Format: String, CaseIterable, Sendable {
        case csv
        case parquet
    }

    /// Reads every chunk of a stream, in time order.
    public static func readStream(_ kind: SensorKind, in sessionDir: URL) throws -> [Sample] {
        let folder = sessionDir.appendingPathComponent(kind.rawValue)
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { $0.hasSuffix(".bin") }
            .sorted()
        var samples: [Sample] = []
        for file in files {
            let data = try Data(contentsOf: folder.appendingPathComponent(file))
            samples += try ChunkFormat.decode(data).samples
        }
        return samples.sorted { $0.time < $1.time }
    }

    /// Writes one file per stream and format, plus markers.csv and manifest.json.
    /// Returns the files written.
    @discardableResult
    public static func export(sessionDir: URL, to outputDir: URL, formats: [Format] = Format.allCases) throws -> [URL] {
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        var written: [URL] = []

        for kind in SensorKind.allCases {
            let samples = try readStream(kind, in: sessionDir)
            guard !samples.isEmpty else { continue }
            for format in formats {
                let url = outputDir.appendingPathComponent("\(kind.rawValue).\(format.rawValue)")
                switch format {
                case .csv: try writeCSV(samples, kind: kind, to: url)
                case .parquet: try parquet(samples, kind: kind).write(to: url)
                }
                written.append(url)
            }
        }

        let manifestURL = sessionDir.appendingPathComponent("manifest.json")
        if let data = try? Data(contentsOf: manifestURL) {
            let copy = outputDir.appendingPathComponent("manifest.json")
            try data.write(to: copy)
            written.append(copy)

            let manifest = try SessionStore.decoder.decode(SessionManifest.self, from: data)
            let markers = outputDir.appendingPathComponent("markers.csv")
            var csv = "time,label\n"
            for marker in manifest.markers {
                csv += "\(marker.time),\(escape(marker.label ?? ""))\n"
            }
            try Data(csv.utf8).write(to: markers)
            written.append(markers)
        }
        return written
    }

    static func parquet(_ samples: [Sample], kind: SensorKind) -> Data {
        var columns = [ParquetWriter.Column(name: "time", values: samples.map(\.time))]
        for (i, field) in kind.fields.enumerated() {
            columns.append(.init(name: field, values: samples.map { i < $0.values.count ? $0.values[i] : .nan }))
        }
        return ParquetWriter.encode(columns)
    }

    /// Streams rows to disk in blocks to keep memory low.
    static func writeCSV(_ samples: [Sample], kind: SensorKind, to url: URL) throws {
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }

        var block = (["time"] + kind.fields).joined(separator: ",") + "\n"
        for (n, sample) in samples.enumerated() {
            block += ([sample.time] + sample.values).map(format).joined(separator: ",") + "\n"
            if n % 10_000 == 0 {
                try handle.write(contentsOf: Data(block.utf8))
                block = ""
            }
        }
        try handle.write(contentsOf: Data(block.utf8))
    }

    /// NaN becomes an empty cell.
    private static func format(_ value: Double) -> String {
        value.isNaN ? "" : "\(value)"
    }

    private static func escape(_ text: String) -> String {
        guard text.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
