import Foundation
import WatchConnectivity
import Core

/// Receives session files from the watch and confirms complete sessions.
final class PhoneTransfer: NSObject, WCSessionDelegate {
    static let shared = PhoneTransfer()

    /// Called on the main queue after a file is saved.
    var onChange: (() -> Void)?

    /// Sessions received from the watch: Documents/Sessions.
    static var sessionsRoot: URL {
        URL.documentsDirectory.appendingPathComponent("Sessions")
    }

    /// Expected file list, saved when the manifest arrives.
    static let expectedName = ".expected.json"

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Received and expected file counts. Nil when the manifest has not arrived yet.
    static func progress(of sessionDir: URL) -> (received: Int, expected: Int)? {
        guard let expected = expectedFiles(in: sessionDir) else { return nil }
        let received = expected.filter {
            FileManager.default.fileExists(atPath: sessionDir.appendingPathComponent($0).path)
        }.count
        return (received, expected.count)
    }

    // MARK: - WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        // Make sure the watch has the latest session types.
        guard state == .activated else { return }
        Task { @MainActor in SessionTypeLibrary.shared.sendToWatch() }
    }
    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        // Happens when switching watches. Reconnect to the new one.
        WCSession.default.activate()
    }

    func session(_ session: WCSession, didReceive file: WCSessionFile) {
        guard let meta = file.metadata,
              let id = meta[TransferKey.session] as? String, UUID(uuidString: id) != nil,
              let path = meta[TransferKey.path] as? String, SessionFiles.isSafe(path)
        else { return }

        let dir = Self.sessionsRoot.appendingPathComponent(id)
        let target = dir.appendingPathComponent(path)
        let fm = FileManager.default
        // The file is deleted when this method returns, so move it now.
        do {
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
            try fm.moveItem(at: file.fileURL, to: target)
            if let expected = meta[TransferKey.expected] as? [String] {
                let data = try JSONEncoder().encode(expected)
                try data.write(to: dir.appendingPathComponent(Self.expectedName))
            }
        } catch {
            print("Could not save \(path): \(error)")
            return
        }

        if let expected = Self.expectedFiles(in: dir), SessionFiles.isComplete(dir, expected: expected) {
            session.transferUserInfo([TransferKey.ack: id])
        }
        DispatchQueue.main.async { self.onChange?() }
    }

    private static func expectedFiles(in dir: URL) -> [String]? {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent(expectedName)) else { return nil }
        return try? JSONDecoder().decode([String].self, from: data)
    }
}
