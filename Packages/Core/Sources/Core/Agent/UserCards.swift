import Foundation

/// Cards the user kept from the agent, one JSON file per activity.
public struct UserCards: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    private func file(_ activity: ActivityKind) -> URL {
        directory.appendingPathComponent("\(activity.rawValue).json")
    }

    public func load(_ activity: ActivityKind) -> [AnalysisSpec] {
        guard let data = try? Data(contentsOf: file(activity)) else { return [] }
        return (try? JSONDecoder().decode([AnalysisSpec].self, from: data)) ?? []
    }

    public func add(_ spec: AnalysisSpec) throws {
        guard let activity = spec.activity else { return }
        var cards = load(activity).filter { $0.id != spec.id }
        cards.append(spec)
        try save(cards, activity)
    }

    public func remove(id: String, activity: ActivityKind) throws {
        try save(load(activity).filter { $0.id != id }, activity)
    }

    private func save(_ cards: [AnalysisSpec], _ activity: ActivityKind) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(cards).write(to: file(activity), options: .atomic)
    }
}
