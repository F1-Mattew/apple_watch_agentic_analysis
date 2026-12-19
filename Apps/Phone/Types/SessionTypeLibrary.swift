import Foundation
import WatchConnectivity
import Core

/// Built-in and custom session types. Custom ones are sent to the watch.
@MainActor
final class SessionTypeLibrary: ObservableObject {
    static let shared = SessionTypeLibrary()

    @Published private(set) var custom: [SessionType]
    private let file = SessionTypeFile(url: URL.documentsDirectory.appendingPathComponent("SessionTypes.json"))

    private init() {
        custom = file.load()
    }

    var all: [SessionType] { SessionType.builtIns + custom }

    func type(id: String) -> SessionType? {
        all.first { $0.id == id }
    }

    func save(_ type: SessionType) {
        custom.removeAll { $0.id == type.id }
        custom.append(type)
        persist()
    }

    func remove(id: String) {
        custom.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        try? file.save(custom)
        sendToWatch()
    }

    /// The watch keeps the latest list, even if it is not reachable now.
    func sendToWatch() {
        let session = WCSession.default
        guard WCSession.isSupported(), session.activationState == .activated,
              let data = try? JSONEncoder().encode(custom) else { return }
        try? session.updateApplicationContext([TransferKey.sessionTypes: data])
    }
}
