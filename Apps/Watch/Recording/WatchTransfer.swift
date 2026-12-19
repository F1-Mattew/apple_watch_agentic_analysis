import Foundation
import WatchConnectivity
import Core

/// Sends finished sessions to the iPhone, file by file.
/// The system queues transfers and retries them, even after the app quits.
/// Raw files are deleted only once the iPhone confirms it has the whole session.
final class WatchTransfer: NSObject, WCSessionDelegate {
    static let shared = WatchTransfer()

    private var root: URL { RecordingController.sessionsRoot }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Queues every file of a session that is not already on its way.
    func send(sessionDir: URL) {
        let session = WCSession.default
        guard session.activationState == .activated else { return }

        let id = sessionDir.lastPathComponent
        let files = SessionFiles.list(in: sessionDir)
        let pending = Set(session.outstandingFileTransfers.compactMap { transfer -> String? in
            let meta = transfer.file.metadata
            guard meta?[TransferKey.session] as? String == id else { return nil }
            return meta?[TransferKey.path] as? String
        })

        for path in files where !pending.contains(path) {
            var metadata: [String: Any] = [TransferKey.session: id, TransferKey.path: path]
            if path == SessionFiles.manifestName {
                metadata[TransferKey.expected] = files
            }
            session.transferFile(sessionDir.appendingPathComponent(path), metadata: metadata)
        }
    }

    /// Sends finished sessions the iPhone has not confirmed yet.
    /// Also finishes a cleanup cut short when the app was stopped.
    func sendPending() {
        for manifest in SessionStore.list(root: root) where manifest.endDate != nil {
            let dir = root.appendingPathComponent(manifest.id.uuidString)
            if SessionFiles.isTransferred(dir) {
                SessionFiles.removeRawData(in: dir)
            } else {
                send(sessionDir: dir)
            }
        }
    }

    // MARK: - WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        guard state == .activated else { return }
        sendPending()
        receiveTypes(session.receivedApplicationContext)
    }

    func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        receiveTypes(context)
    }

    /// Custom session types made on the iPhone.
    private func receiveTypes(_ context: [String: Any]) {
        guard let data = context[TransferKey.sessionTypes] as? Data,
              let types = try? JSONDecoder().decode([SessionType].self, from: data) else { return }
        Task { @MainActor in SessionTypeStore.shared.replace(with: types) }
    }

    func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        guard let error else { return }
        print("Transfer failed, retrying: \(error)")
        session.transferFile(fileTransfer.file.fileURL, metadata: fileTransfer.file.metadata)
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let id = userInfo[TransferKey.ack] as? String, UUID(uuidString: id) != nil else { return }
        let dir = root.appendingPathComponent(id)
        let fm = FileManager.default
        guard fm.fileExists(atPath: dir.path) else { return }

        // Keep the manifest so the session still shows up; free the raw data.
        fm.createFile(atPath: dir.appendingPathComponent(SessionFiles.transferredMarker).path, contents: nil)
        SessionFiles.removeRawData(in: dir)
    }
}
