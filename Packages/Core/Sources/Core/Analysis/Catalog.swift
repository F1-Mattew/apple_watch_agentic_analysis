import Foundation

/// A deterministic building block. `summary` and `params` describe it to the agent.
public struct Primitive: Sendable {
    public let id: String
    public let version: Int
    public let summary: String
    public let params: [String: String]
    let run: @Sendable (inout AnalysisEngine.Context, Params) throws -> Void
}

/// Every primitive the engine knows.
public enum Catalog {
    public static let primitives: [String: Primitive] = Dictionary(
        uniqueKeysWithValues: all.map { ($0.id, $0) }
    )

    static let all: [Primitive] = [
        Primitive(id: "signal", version: 1,
                  summary: "Loads a named signal as a series.",
                  params: ["name": "Signal name, see SessionData.signals"]) { ctx, p in
            guard let name = p.text("name") else {
                throw AnalysisEngine.EngineError.missingParam(primitive: "signal", name: "name")
            }
            ctx.value = .series(try ctx.data.series(name))
        },

        Primitive(id: "smooth", version: 1,
                  summary: "Moving average over a time window.",
                  params: ["window_s": "Window length in seconds"]) { ctx, p in
            let s = try ctx.series("smooth")
            ctx.value = .series(Signals.movingAverage(s, window: try p.number("window_s")))
        },

        Primitive(id: "abs", version: 1,
                  summary: "Absolute value of each sample.",
                  params: [:]) { ctx, _ in
            var s = try ctx.series("abs")
            s.values = s.values.map(Swift.abs)
            ctx.value = .series(s)
        },

        Primitive(id: "threshold_events", version: 1,
                  summary: "Events where the series stays above a value long enough. Event value = peak.",
                  params: ["above": "Threshold, in the signal's unit",
                           "min_duration_s": "Minimum length in seconds (default 0)"]) { ctx, p in
            let s = try ctx.series("threshold_events")
            ctx.value = .events(Signals.aboveEvents(s, threshold: try p.number("above"),
                                                    minDuration: p.number("min_duration_s", default: 0)))
        },

        Primitive(id: "peaks", version: 1,
                  summary: "Local maxima above a height, at least min_distance_s apart.",
                  params: ["min_height": "Minimum peak value",
                           "min_distance_s": "Minimum time between peaks (default 0.5)"]) { ctx, p in
            let s = try ctx.series("peaks")
            ctx.value = .events(Signals.peaks(s, minHeight: try p.number("min_height"),
                                              minDistance: p.number("min_distance_s", default: 0.5)))
        },

        Primitive(id: "free_fall", version: 1,
                  summary: "Jumps from accel.norm: time near 0 g. Event value = height in m (g·t²/8).",
                  params: ["below_g": "Free-fall threshold (default 0.35)",
                           "min_s": "Shortest flight (default 0.12)",
                           "max_s": "Longest flight (default 1.2)"]) { ctx, p in
            let s = try ctx.series("free_fall")
            let below = p.number("below_g", default: 0.35)
            let minS = p.number("min_s", default: 0.12)
            let maxS = p.number("max_s", default: 1.2)
            let inverted = Series(times: s.times, values: s.values.map { -$0 })
            let events = Signals.aboveEvents(inverted, threshold: -below, minDuration: minS)
                .filter { $0.duration <= maxS }
                .map { Event(start: $0.start, end: $0.end, value: 9.81 * $0.duration * $0.duration / 8) }
            ctx.value = .events(events)
        },

        Primitive(id: "split_halves", version: 1,
                  summary: "Splits the session in two equal halves.",
                  params: [:]) { ctx, _ in
            let d = ctx.data.duration
            ctx.segments = [Segment(start: 0, end: d / 2, label: "1st half"),
                            Segment(start: d / 2, end: d, label: "2nd half")]
        },

        Primitive(id: "split_by_marker", version: 1,
                  summary: "Splits at the first marker whose note contains `label` (any marker if empty). Falls back to halves.",
                  params: ["label": "Text to look for in marker notes (optional)"]) { ctx, p in
            let d = ctx.data.duration
            let label = p.text("label")?.lowercased() ?? ""
            let marker = ctx.data.manifest.markers.first {
                label.isEmpty || ($0.label?.lowercased().contains(label) ?? false)
            }
            let cut = marker?.time ?? d / 2
            ctx.segments = [Segment(start: 0, end: cut, label: "1st half"),
                            Segment(start: cut, end: d, label: "2nd half")]
        },

        Primitive(id: "effort_rest", version: 1,
                  summary: "Splits the session into effort and rest from a series (smooth it first).",
                  params: ["threshold": "Above = effort",
                           "min_duration_s": "Shorter phases merge into their neighbors (default 5)"]) { ctx, p in
            let s = try ctx.series("effort_rest")
            let segments = Signals.effortRest(s, threshold: try p.number("threshold"),
                                              minDuration: p.number("min_duration_s", default: 5))
            ctx.segments = segments
            ctx.value = .segments(segments)
        },

        Primitive(id: "count", version: 1,
                  summary: "Number of events. With group_by: segment, one count per segment.",
                  params: ["group_by": "\"segment\" (optional)"]) { ctx, p in
            let events = try ctx.events("count")
            ctx.value = try ctx.aggregate(events: events, perSegment: p.groupBySegment) { Double($0.count) }
        },

        Primitive(id: "total_duration", version: 1,
                  summary: "Total seconds of events, or of segments grouped by label.",
                  params: [:]) { ctx, _ in
            switch ctx.value {
            case .events(let events):
                ctx.value = .number(events.reduce(0) { $0 + $1.duration })
            case .segments(let segments):
                ctx.value = .groups(Signals.grouped(segments.map { ($0.label, $0.duration) }))
            default:
                throw AnalysisEngine.EngineError.wrongInput(primitive: "total_duration", expected: "events or segments")
            }
        },

        Primitive(id: "integrate", version: 1,
                  summary: "Area under the series (speed → distance). With group_by: segment, per segment.",
                  params: ["group_by": "\"segment\" (optional)"]) { ctx, p in
            let s = try ctx.series("integrate")
            ctx.value = try ctx.aggregate(series: s, perSegment: p.groupBySegment) { Signals.integral($0) }
        },

        Primitive(id: "max", version: 1,
                  summary: "Largest value of a series or of event values.",
                  params: ["group_by": "\"segment\" (optional)"]) { ctx, p in
            try ctx.reduce("max", perSegment: p.groupBySegment) { $0.max() ?? 0 }
        },

        Primitive(id: "mean", version: 1,
                  summary: "Average of a series (time-weighted) or of event values.",
                  params: ["group_by": "\"segment\" (optional)"]) { ctx, p in
            if case .series(let s) = ctx.value {
                ctx.value = try ctx.aggregate(series: s, perSegment: p.groupBySegment) { Signals.timeWeightedMean($0) }
            } else {
                try ctx.reduce("mean", perSegment: p.groupBySegment) { $0.isEmpty ? 0 : $0.reduce(0, +) / Double($0.count) }
            }
        },

        Primitive(id: "zones", version: 1,
                  summary: "Splits a series into zones. measure: time (seconds in each zone) or integral (e.g. distance per speed zone).",
                  params: ["bounds": "Zone limits, ascending, e.g. [0, 2, 4]",
                           "labels": "Zone names, comma separated (optional)",
                           "measure": "\"time\" (default) or \"integral\""]) { ctx, p in
            let s = try ctx.series("zones")
            let bounds = try p.numbers("bounds")
            let labels = p.text("labels")?.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            ctx.value = .groups(Signals.zones(s, bounds: bounds, labels: labels, integral: p.text("measure") == "integral"))
        },

        Primitive(id: "workload", version: 1,
                  summary: "Movement load: integral of |accel.norm − 1 g| per minute of session.",
                  params: [:]) { ctx, _ in
            let s = try ctx.data.series("accel.norm")
            let load = Signals.integral(Series(times: s.times, values: s.values.map { Swift.abs($0 - 1) }))
            ctx.value = .number(load / max(ctx.data.duration / 60, 1))
        },

        Primitive(id: "snow_runs", version: 1,
                  summary: "Snowboard or ski runs, found from the barometer. Lifts and pauses are left out. Needs baro.alt.",
                  params: ["measure": "count (default), drop (m), top_speed (m/s), duration (s), distance (m), jumps, best_air (s), or time_split (seconds riding and not riding)",
                           "group_by": "\"run\" for one value per run (optional)"]) { ctx, p in
            let measure = p.text("measure") ?? "count"
            let jumps = measure == "jumps" || measure == "best_air"
            let runs = try SnowTracker.runs(in: ctx.data, withJumps: jumps)
            let value: (SnowRun) -> Double
            switch measure {
            case "count": value = { _ in 1 }
            case "drop": value = { $0.drop }
            case "top_speed": value = { $0.topSpeed }
            case "duration", "time_split": value = { $0.duration }
            case "distance": value = { $0.distance }
            case "jumps": value = { Double($0.jumps) }
            case "best_air": value = { $0.bestAir }
            default: throw AnalysisEngine.EngineError.missingParam(primitive: "snow_runs", name: "measure")
            }
            let values = runs.map(value)
            let total = values.reduce(0, +)
            if measure == "time_split" {
                ctx.value = .groups([Group(label: "Riding", value: total),
                                     Group(label: "Lifts and breaks", value: max(ctx.data.duration - total, 0))])
            } else if p.text("group_by") == "run" {
                ctx.value = .groups(values.enumerated().map { Group(label: "Run \($0 + 1)", value: $1) })
            } else if measure == "top_speed" || measure == "best_air" {
                ctx.value = .number(values.max() ?? 0)
            } else {
                ctx.value = .number(total)
            }
        },

        Primitive(id: "heatmap", version: 1,
                  summary: "Time spent in each cell of the field, from GPS. Uses the field calibration if set.",
                  params: ["rows": "Cells across the width (default 8)",
                           "cols": "Cells along the length (default 12)"]) { ctx, p in
            let rows = Int(p.number("rows", default: 8))
            let cols = Int(p.number("cols", default: 12))
            ctx.value = .grid(FieldMap.heatmap(track: ctx.data.track, calibration: ctx.data.manifest.calibration,
                                               rows: max(rows, 1), cols: max(cols, 1)))
        },
    ]
}

// MARK: - Helpers shared by primitives

extension AnalysisEngine.Context {
    init(data: SessionData) {
        self.init(data: data, value: nil, segments: nil)
    }

    func series(_ primitive: String) throws -> Series {
        guard case .series(let s) = value else {
            throw AnalysisEngine.EngineError.wrongInput(primitive: primitive, expected: "series")
        }
        return s
    }

    func events(_ primitive: String) throws -> [Event] {
        guard case .events(let e) = value else {
            throw AnalysisEngine.EngineError.wrongInput(primitive: primitive, expected: "events")
        }
        return e
    }

    /// One number, or one per segment label.
    func aggregate(events: [Event], perSegment: Bool, _ f: ([Event]) -> Double) throws -> AnalysisValue {
        guard perSegment, let segments else { return .number(f(events)) }
        return .groups(Signals.grouped(segments.map { seg in
            (seg.label, f(events.filter { $0.start >= seg.start && $0.start < seg.end }))
        }))
    }

    func aggregate(series: Series, perSegment: Bool, _ f: (Series) -> Double) throws -> AnalysisValue {
        guard perSegment, let segments else { return .number(f(series)) }
        return .groups(Signals.grouped(segments.map { seg in
            (seg.label, f(Signals.slice(series, from: seg.start, to: seg.end)))
        }))
    }

    /// Applies `f` to series values or event values.
    mutating func reduce(_ primitive: String, perSegment: Bool, _ f: @escaping ([Double]) -> Double) throws {
        switch value {
        case .series(let s):
            value = try aggregate(series: s, perSegment: perSegment) { f($0.values) }
        case .events(let e):
            value = try aggregate(events: e, perSegment: perSegment) { f($0.map(\.value)) }
        default:
            throw AnalysisEngine.EngineError.wrongInput(primitive: primitive, expected: "series or events")
        }
    }
}
