/// A time series: `values[i]` measured at `times[i]` (seconds since start).
public struct Series: Equatable, Sendable {
    public var times: [Double]
    public var values: [Double]

    public init(times: [Double], values: [Double]) {
        self.times = times
        self.values = values
    }

    public var isEmpty: Bool { times.isEmpty }
}

/// Something that happened between two times (a sprint, a jump).
public struct Event: Equatable, Sendable {
    public var start: Double
    public var end: Double
    /// Main value of the event (peak speed, jump height...).
    public var value: Double

    public init(start: Double, end: Double, value: Double) {
        self.start = start
        self.end = end
        self.value = value
    }

    public var duration: Double { end - start }
}

/// A labeled slice of the session (first half, effort, rest...).
public struct Segment: Equatable, Sendable {
    public var start: Double
    public var end: Double
    public var label: String

    public init(start: Double, end: Double, label: String) {
        self.start = start
        self.end = end
        self.label = label
    }

    public var duration: Double { end - start }
}

/// A labeled number, for bar charts.
public struct Group: Equatable, Sendable {
    public var label: String
    public var value: Double

    public init(label: String, value: Double) {
        self.label = label
        self.value = value
    }
}

/// Heat map counts, `cells[row][col]`. Row 0 is the corner 1 side.
public struct FieldGrid: Equatable, Sendable {
    public var cells: [[Double]]

    public init(cells: [[Double]]) {
        self.cells = cells
    }
}

/// What a step produces. The last step's value is the card's result.
public enum AnalysisValue: Equatable, Sendable {
    case series(Series)
    case events([Event])
    case segments([Segment])
    case number(Double)
    case groups([Group])
    case grid(FieldGrid)
}
