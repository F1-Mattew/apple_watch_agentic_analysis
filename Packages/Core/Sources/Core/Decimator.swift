/// Keeps one sample out of `factor`. Used to go from 800 Hz to 200 Hz, etc.
public struct Decimator: Sendable {
    public let factor: Int
    private var counter = 0

    public init(factor: Int) {
        self.factor = Swift.max(1, factor)
    }

    /// Factor to go from `sourceHz` down to `targetHz`.
    public init(from sourceHz: Int, to targetHz: Int) {
        self.init(factor: targetHz > 0 ? sourceHz / targetHz : 1)
    }

    public mutating func keep() -> Bool {
        defer { counter = (counter + 1) % factor }
        return counter == 0
    }
}
