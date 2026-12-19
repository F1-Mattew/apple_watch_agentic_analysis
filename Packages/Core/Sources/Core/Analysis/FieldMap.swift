import Foundation

/// Projects GPS fixes onto the field to build a heat map.
enum FieldMap {
    /// Local east/north meters around an origin. Precise enough for a field.
    static func meters(_ c: Coordinate, origin: Coordinate) -> (x: Double, y: Double) {
        let x = (c.lon - origin.lon) * cos(origin.lat * .pi / 180) * 111_320
        let y = (c.lat - origin.lat) * 110_540
        return (x, y)
    }

    static func heatmap(track: [(time: Double, coordinate: Coordinate)], calibration: FieldCalibration?, rows: Int, cols: Int) -> FieldGrid {
        var cells = [[Double]](repeating: [Double](repeating: 0, count: cols), count: rows)
        guard let origin = calibration?.corners.first ?? track.first?.coordinate else { return FieldGrid(cells: cells) }

        // Field axes: length (u) and width (v), in meters.
        let toUV: ((x: Double, y: Double)) -> (Double, Double)?
        if let calibration, calibration.isComplete {
            let u = meters(calibration.corners[1], origin: origin)
            let v = meters(calibration.corners[3], origin: origin)
            let det = u.x * v.y - u.y * v.x
            guard abs(det) > 1 else { return FieldGrid(cells: cells) }
            // Solve p = a·u + b·v.
            toUV = { p in ((p.x * v.y - p.y * v.x) / det, (u.x * p.y - u.y * p.x) / det) }
        } else {
            // No calibration: use the box around the track.
            let pts = track.map { meters($0.coordinate, origin: origin) }
            guard let minX = pts.map(\.x).min(), let maxX = pts.map(\.x).max(),
                  let minY = pts.map(\.y).min(), let maxY = pts.map(\.y).max()
            else { return FieldGrid(cells: cells) }
            // At least 1 m per side, so a straight run still maps.
            let w = max(maxX - minX, 1)
            let h = max(maxY - minY, 1)
            toUV = { p in ((p.x - minX) / w, (p.y - minY) / h) }
        }

        // Weight each fix by the time until the next one (max 5 s).
        for (i, fix) in track.enumerated() {
            guard let (a, b) = toUV(meters(fix.coordinate, origin: origin)),
                  (0...1).contains(a), (0...1).contains(b) else { continue }
            let dt = i + 1 < track.count ? min(track[i + 1].time - fix.time, 5) : 1
            let col = min(Int(a * Double(cols)), cols - 1)
            let row = min(Int(b * Double(rows)), rows - 1)
            cells[row][col] += max(dt, 0)
        }
        return FieldGrid(cells: cells)
    }
}
