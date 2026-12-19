import Foundation
import Core

/// Sessions stored on the iPhone, refreshed when the watch sends files.
@MainActor
final class SessionLibrary: ObservableObject {
    @Published private(set) var sessions: [SessionManifest] = []

    init() {
        PhoneTransfer.shared.onChange = { [weak self] in
            Task { @MainActor in self?.reload() }
        }
        PhoneTransfer.shared.activate()
        reload()
    }

    func reload() {
        sessions = SessionStore.list(root: PhoneTransfer.sessionsRoot)
    }

    func directory(of session: SessionManifest) -> URL {
        PhoneTransfer.sessionsRoot.appendingPathComponent(session.id.uuidString)
    }

    func delete(_ session: SessionManifest) {
        try? SessionStore.delete(id: session.id, root: PhoneTransfer.sessionsRoot)
        reload()
    }

    /// Exports to Documents/Exports/<date> <activity>/, visible in the Files app.
    nonisolated static func export(_ session: SessionManifest, from dir: URL) throws -> [URL] {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH-mm"
        let name = "\(formatter.string(from: session.startDate)) \(session.plan.activity.title)"
        let out = URL.documentsDirectory.appendingPathComponent("Exports").appendingPathComponent(name)
        try? FileManager.default.removeItem(at: out)
        return try SessionExporter.export(sessionDir: dir, to: out)
    }
}
