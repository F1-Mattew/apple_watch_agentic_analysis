import Foundation

/// A recipe made of catalog primitives. Written by the agent or shipped as a default card.
public struct AnalysisSpec: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var version: Int
    public var activity: ActivityKind?
    public var steps: [Step]
    public var display: Display
    /// Simple enough to run live on the watch (later milestone).
    public var live: Bool?

    public init(id: String, version: Int = 1, activity: ActivityKind?, steps: [Step], display: Display, live: Bool? = nil) {
        self.id = id
        self.version = version
        self.activity = activity
        self.steps = steps
        self.display = display
        self.live = live
    }

    public struct Step: Codable, Equatable, Sendable {
        public var primitive: String
        public var params: [String: Param]

        public init(_ primitive: String, _ params: [String: Param] = [:]) {
            self.primitive = primitive
            self.params = params
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            primitive = try c.decode(String.self, forKey: .primitive)
            params = try c.decodeIfPresent([String: Param].self, forKey: .params) ?? [:]
        }
    }

    public struct Display: Codable, Equatable, Sendable {
        public var type: DisplayType
        public var title: String
        public var unit: String?
        /// Multiplies numbers before showing them (3.6 for m/s → km/h).
        public var scale: Double?

        public init(type: DisplayType, title: String, unit: String? = nil, scale: Double? = nil) {
            self.type = type
            self.title = title
            self.unit = unit
            self.scale = scale
        }
    }

    public enum DisplayType: String, Codable, Sendable {
        case number
        case bar
        case heatmap
        case list
    }
}

/// A step parameter: a number, a text or a list of numbers.
public enum Param: Codable, Equatable, Sendable {
    case number(Double)
    case text(String)
    case numbers([Double])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode([Double].self) { self = .numbers(v) }
        else { self = .text(try c.decode(String.self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .number(let v): try c.encode(v)
        case .text(let v): try c.encode(v)
        case .numbers(let v): try c.encode(v)
        }
    }

    var number: Double? { if case .number(let v) = self { v } else { nil } }
    var text: String? { if case .text(let v) = self { v } else { nil } }
    var numbers: [Double]? { if case .numbers(let v) = self { v } else { nil } }
}

extension Param: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral, ExpressibleByStringLiteral, ExpressibleByArrayLiteral {
    public init(floatLiteral value: Double) { self = .number(value) }
    public init(integerLiteral value: Int) { self = .number(Double(value)) }
    public init(stringLiteral value: String) { self = .text(value) }
    public init(arrayLiteral elements: Double...) { self = .numbers(elements) }
}
