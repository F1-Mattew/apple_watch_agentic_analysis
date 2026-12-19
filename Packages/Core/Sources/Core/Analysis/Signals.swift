/// Plain signal processing used by the primitives.
enum Signals {
    static func movingAverage(_ s: Series, window: Double) -> Series {
        guard window > 0, !s.isEmpty else { return s }
        var out = [Double](repeating: 0, count: s.values.count)
        var sum = 0.0
        var lo = 0
        for i in s.values.indices {
            sum += s.values[i]
            while s.times[i] - s.times[lo] > window {
                sum -= s.values[lo]
                lo += 1
            }
            out[i] = sum / Double(i - lo + 1)
        }
        return Series(times: s.times, values: out)
    }

    /// Runs where value > threshold, lasting at least `minDuration`.
    static func aboveEvents(_ s: Series, threshold: Double, minDuration: Double) -> [Event] {
        var events: [Event] = []
        var start: Int?
        var peak = -Double.infinity
        func close(_ end: Int) {
            guard let i = start else { return }
            let e = Event(start: s.times[i], end: s.times[end], value: peak)
            if e.duration >= minDuration { events.append(e) }
            start = nil
            peak = -.infinity
        }
        for i in s.values.indices {
            if s.values[i] > threshold {
                if start == nil { start = i }
                peak = max(peak, s.values[i])
            } else if start != nil {
                close(i - 1)
            }
        }
        if start != nil { close(s.values.count - 1) }
        return events
    }

    static func peaks(_ s: Series, minHeight: Double, minDistance: Double) -> [Event] {
        guard s.values.count >= 3 else { return [] }
        var events: [Event] = []
        for i in 1..<(s.values.count - 1) {
            let v = s.values[i]
            guard v >= minHeight, v > s.values[i - 1], v >= s.values[i + 1] else { continue }
            if let last = events.last, s.times[i] - last.start < minDistance {
                // Keep the higher of two close peaks.
                if v > last.value { events[events.count - 1] = Event(start: s.times[i], end: s.times[i], value: v) }
            } else {
                events.append(Event(start: s.times[i], end: s.times[i], value: v))
            }
        }
        return events
    }

    static func effortRest(_ s: Series, threshold: Double, minDuration: Double) -> [Segment] {
        guard let first = s.times.first, let last = s.times.last else { return [] }
        var segments: [Segment] = []
        var start = first
        var effort = s.values[0] > threshold
        for i in s.values.indices.dropFirst() where (s.values[i] > threshold) != effort {
            segments.append(Segment(start: start, end: s.times[i], label: effort ? "effort" : "rest"))
            start = s.times[i]
            effort.toggle()
        }
        segments.append(Segment(start: start, end: last, label: effort ? "effort" : "rest"))

        // Merge phases shorter than minDuration into the previous one.
        var merged: [Segment] = []
        for seg in segments {
            if let prev = merged.last, seg.duration < minDuration || prev.label == seg.label {
                merged[merged.count - 1].end = seg.end
            } else {
                merged.append(seg)
            }
        }
        return merged
    }

    /// Trapezoid rule. Gaps over 5 s are skipped (lost signal).
    static func integral(_ s: Series) -> Double {
        guard s.values.count > 1 else { return 0 }
        var total = 0.0
        for i in 1..<s.values.count {
            let dt = s.times[i] - s.times[i - 1]
            if dt > 0 && dt <= 5 { total += (s.values[i] + s.values[i - 1]) / 2 * dt }
        }
        return total
    }

    static func timeWeightedMean(_ s: Series) -> Double {
        guard let first = s.times.first, let last = s.times.last, last > first else {
            return s.values.first ?? 0
        }
        return integral(s) / (last - first)
    }

    static func slice(_ s: Series, from start: Double, to end: Double) -> Series {
        var out = Series(times: [], values: [])
        for i in s.times.indices where s.times[i] >= start && s.times[i] < end {
            out.times.append(s.times[i])
            out.values.append(s.values[i])
        }
        return out
    }

    static func zones(_ s: Series, bounds: [Double], labels: [String]?, integral: Bool) -> [Group] {
        guard bounds.count >= 2 else { return [] }
        let names = (0..<(bounds.count - 1)).map { i in
            if let labels, i < labels.count { return labels[i] }
            return "\(format(bounds[i]))–\(format(bounds[i + 1]))"
        }
        var totals = [Double](repeating: 0, count: names.count)
        for i in s.values.indices.dropFirst() {
            let dt = s.times[i] - s.times[i - 1]
            guard dt > 0 && dt <= 5 else { continue }
            let v = s.values[i]
            // Values above the last bound go to the last zone.
            guard v >= bounds[0] else { continue }
            let zone = min(bounds.lastIndex { $0 <= v } ?? 0, names.count - 1)
            totals[zone] += integral ? v * dt : dt
        }
        return zip(names, totals).map { Group(label: $0, value: $1) }
    }

    /// Sums values by label, keeping first-seen order.
    static func grouped(_ pairs: [(String, Double)]) -> [Group] {
        var groups: [Group] = []
        for (label, value) in pairs {
            if let i = groups.firstIndex(where: { $0.label == label }) {
                groups[i].value += value
            } else {
                groups.append(Group(label: label, value: value))
            }
        }
        return groups
    }

    private static func format(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(v)
    }
}
