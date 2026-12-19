/// Runs a spec on a session. Each step reads the previous step's value.
/// Deterministic: same spec + same data = same result, on any device.
public enum AnalysisEngine {
    public enum EngineError: Error, Equatable {
        case unknownPrimitive(String)
        case missingParam(primitive: String, name: String)
        /// The step got the wrong kind of input (e.g. `count` on a series).
        case wrongInput(primitive: String, expected: String)
        case noResult
    }

    /// State passed from step to step.
    public struct Context {
        public let data: SessionData
        public var value: AnalysisValue?
        /// Set by split steps, used by `group_by: "segment"`.
        public var segments: [Segment]?
    }

    public static func run(_ spec: AnalysisSpec, on data: SessionData) throws -> AnalysisValue {
        var context = Context(data: data)
        for step in spec.steps {
            guard let primitive = Catalog.primitives[step.primitive] else {
                throw EngineError.unknownPrimitive(step.primitive)
            }
            try primitive.run(&context, Params(primitive: step.primitive, values: step.params))
        }
        guard let value = context.value else { throw EngineError.noResult }
        return value
    }
}

/// Typed access to a step's parameters.
public struct Params {
    let primitive: String
    let values: [String: Param]

    func number(_ name: String) throws -> Double {
        guard let v = values[name]?.number else {
            throw AnalysisEngine.EngineError.missingParam(primitive: primitive, name: name)
        }
        return v
    }

    func number(_ name: String, default value: Double) -> Double {
        values[name]?.number ?? value
    }

    func text(_ name: String) -> String? {
        values[name]?.text
    }

    func numbers(_ name: String) throws -> [Double] {
        guard let v = values[name]?.numbers else {
            throw AnalysisEngine.EngineError.missingParam(primitive: primitive, name: name)
        }
        return v
    }

    var groupBySegment: Bool { text("group_by") == "segment" }
}
