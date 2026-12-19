import Foundation
import Core

/// Custom session types received from the iPhone, kept on disk.
@MainActor
final class SessionTypeStore: ObservableObject {
    static let shared = SessionTypeStore()

    @Published private(set) var custom: [SessionType]
    private let file = SessionTypeFile(url: URL.applicationSupportDirectory.appendingPathComponent("SessionTypes.json"))

    private init() {
        custom = file.load()
    }

    func replace(with types: [SessionType]) {
        guard types != custom else { return }
        custom = types
        try? file.save(types)
    }
}
