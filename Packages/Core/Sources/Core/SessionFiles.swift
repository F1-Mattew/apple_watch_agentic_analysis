import Foundation

/// Files of a session, as paths relative to the session folder.
/// Used by the watch to send a session and by the iPhone to check it got everything.
public enum SessionFiles {
    public static let manifestName = "manifest.json"
    /// Written by the watch once the iPhone confirmed the whole session.
    public static let transferredMarker = ".transferred"

    /// Chunk files first, manifest last.
    public static func list(in sessionDir: URL) -> [String] {
        var paths: [String] = []
        for kind in SensorKind.allCases {
            let folder = sessionDir.appendingPathComponent(kind.rawValue)
            let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            paths += files.filter { $0.hasSuffix(".bin") }.sorted().map { "\(kind.rawValue)/\($0)" }
        }
        if FileManager.default.fileExists(atPath: sessionDir.appendingPathComponent(manifestName).path) {
            paths.append(manifestName)
        }
        return paths
    }

    /// True once the iPhone confirmed the whole session.
    public static func isTransferred(_ sessionDir: URL) -> Bool {
        FileManager.default.fileExists(atPath: sessionDir.appendingPathComponent(transferredMarker).path)
    }

    /// Deletes the raw streams of a confirmed session. Keeps the manifest.
    /// Safe to call again if a previous cleanup was interrupted.
    public static func removeRawData(in sessionDir: URL) {
        guard isTransferred(sessionDir) else { return }
        for kind in SensorKind.allCases {
            try? FileManager.default.removeItem(at: sessionDir.appendingPathComponent(kind.rawValue))
        }
    }

    /// True when every expected file is present.
    public static func isComplete(_ sessionDir: URL, expected: [String]) -> Bool {
        expected.allSatisfy {
            FileManager.default.fileExists(atPath: sessionDir.appendingPathComponent($0).path)
        }
    }

    /// Rejects paths that could escape the session folder.
    public static func isSafe(_ path: String) -> Bool {
        !path.isEmpty && !path.hasPrefix("/") && !path.split(separator: "/").contains("..")
    }
}

/// Keys shared by the watch and iPhone for WatchConnectivity.
public enum TransferKey {
    /// File metadata: session id.
    public static let session = "session"
    /// File metadata: path relative to the session folder.
    public static let path = "path"
    /// Manifest metadata: every path of the session.
    public static let expected = "expected"
    /// User info sent by the iPhone: id of a fully received session.
    public static let ack = "ack"
    /// Application context sent by the iPhone: custom session types (JSON).
    public static let sessionTypes = "sessionTypes"
}
