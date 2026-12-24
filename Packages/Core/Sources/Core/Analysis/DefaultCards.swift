import Foundation

/// Analysis cards shipped with each activity. Same format as the agent's specs.
public enum DefaultCards {
    public static func cards(for activity: ActivityKind) -> [AnalysisSpec] {
        all.filter { $0.activity == activity }
    }

    public static let all: [AnalysisSpec] = {
        let decoder = JSONDecoder()
        // A broken default card is a bug: fail loudly in tests.
        return try! decoder.decode([AnalysisSpec].self, from: Data(json.utf8))
    }()

    // Speeds in m/s: 2 ≈ 7 km/h, 4 ≈ 14 km/h, 5.5 ≈ 20 km/h, 7 ≈ 25 km/h.
    static let json = """
    [
      {
        "id": "football-distance", "version": 1, "activity": "football",
        "steps": [
          { "primitive": "signal", "params": { "name": "gps.speed" } },
          { "primitive": "integrate" }
        ],
        "display": { "type": "number", "title": "Distance", "unit": "km", "scale": 0.001 }
      },
      {
        "id": "football-distance-by-intensity", "version": 1, "activity": "football",
        "steps": [
          { "primitive": "signal", "params": { "name": "gps.speed" } },
          { "primitive": "zones", "params": {
              "bounds": [0, 2, 4, 5.5, 100],
              "labels": "Walk, Jog, Run, Sprint",
              "measure": "integral" } }
        ],
        "display": { "type": "bar", "title": "Distance by intensity", "unit": "m" }
      },
      {
        "id": "football-sprints", "version": 1, "activity": "football",
        "steps": [
          { "primitive": "signal", "params": { "name": "gps.speed" } },
          { "primitive": "threshold_events", "params": { "above": 5.5, "min_duration_s": 1 } },
          { "primitive": "count" }
        ],
        "display": { "type": "number", "title": "Sprints" }
      },
      {
        "id": "football-top-speed", "version": 1, "activity": "football",
        "steps": [
          { "primitive": "signal", "params": { "name": "gps.speed" } },
          { "primitive": "smooth", "params": { "window_s": 2 } },
          { "primitive": "max" }
        ],
        "display": { "type": "number", "title": "Top speed", "unit": "km/h", "scale": 3.6 }
      },
      {
        "id": "football-halves", "version": 1, "activity": "football",
        "steps": [
          { "primitive": "split_by_marker", "params": { "label": "half" } },
          { "primitive": "signal", "params": { "name": "gps.speed" } },
          { "primitive": "integrate", "params": { "group_by": "segment" } }
        ],
        "display": { "type": "bar", "title": "Distance per half", "unit": "m" }
      },
      {
        "id": "football-heatmap", "version": 1, "activity": "football",
        "steps": [
          { "primitive": "heatmap", "params": { "rows": 8, "cols": 12 } }
        ],
        "display": { "type": "heatmap", "title": "Heat map" }
      },
      {
        "id": "basketball-jumps", "version": 1, "activity": "basketball",
        "steps": [
          { "primitive": "signal", "params": { "name": "accel.norm" } },
          { "primitive": "free_fall" },
          { "primitive": "count" }
        ],
        "display": { "type": "number", "title": "Jumps" }
      },
      {
        "id": "basketball-jump-height", "version": 1, "activity": "basketball",
        "steps": [
          { "primitive": "signal", "params": { "name": "accel.norm" } },
          { "primitive": "free_fall" },
          { "primitive": "max" }
        ],
        "display": { "type": "number", "title": "Highest jump", "unit": "cm", "scale": 100 }
      },
      {
        "id": "basketball-direction-changes", "version": 1, "activity": "basketball",
        "steps": [
          { "primitive": "signal", "params": { "name": "motion.yawRate" } },
          { "primitive": "abs" },
          { "primitive": "peaks", "params": { "min_height": 4, "min_distance_s": 0.5 } },
          { "primitive": "count" }
        ],
        "display": { "type": "number", "title": "Direction changes" }
      },
      {
        "id": "basketball-effort-rest", "version": 1, "activity": "basketball",
        "steps": [
          { "primitive": "signal", "params": { "name": "motion.user.norm" } },
          { "primitive": "smooth", "params": { "window_s": 3 } },
          { "primitive": "effort_rest", "params": { "threshold": 0.15, "min_duration_s": 5 } },
          { "primitive": "total_duration" }
        ],
        "display": { "type": "bar", "title": "Effort and rest", "unit": "min", "scale": 0.016666666666666666 }
      },
      {
        "id": "basketball-workload", "version": 1, "activity": "basketball",
        "steps": [
          { "primitive": "workload" }
        ],
        "display": { "type": "number", "title": "Workload", "unit": "per min" }
      },
      {
        "id": "snow-count", "version": 1, "activity": "snow",
        "steps": [
          { "primitive": "snow_runs", "params": { "measure": "count" } }
        ],
        "display": { "type": "number", "title": "Runs" }
      },
      {
        "id": "snow-drop", "version": 1, "activity": "snow",
        "steps": [
          { "primitive": "snow_runs", "params": { "measure": "drop" } }
        ],
        "display": { "type": "number", "title": "Total descent", "unit": "m" }
      },
      {
        "id": "snow-top-speed", "version": 1, "activity": "snow",
        "steps": [
          { "primitive": "snow_runs", "params": { "measure": "top_speed" } }
        ],
        "display": { "type": "number", "title": "Top speed", "unit": "km/h", "scale": 3.6 }
      },
      {
        "id": "snow-distance", "version": 1, "activity": "snow",
        "steps": [
          { "primitive": "snow_runs", "params": { "measure": "distance" } }
        ],
        "display": { "type": "number", "title": "Distance ridden", "unit": "km", "scale": 0.001 }
      },
      {
        "id": "snow-time", "version": 1, "activity": "snow",
        "steps": [
          { "primitive": "snow_runs", "params": { "measure": "time_split" } }
        ],
        "display": { "type": "bar", "title": "Riding and lifts", "unit": "min", "scale": 0.016666666666666666 }
      },
      {
        "id": "snow-drop-by-run", "version": 1, "activity": "snow",
        "steps": [
          { "primitive": "snow_runs", "params": { "measure": "drop", "group_by": "run" } }
        ],
        "display": { "type": "bar", "title": "Descent per run", "unit": "m" }
      },
      {
        "id": "snow-speed-by-run", "version": 1, "activity": "snow",
        "steps": [
          { "primitive": "snow_runs", "params": { "measure": "top_speed", "group_by": "run" } }
        ],
        "display": { "type": "bar", "title": "Top speed per run", "unit": "km/h", "scale": 3.6 }
      },
      {
        "id": "snow-time-by-run", "version": 1, "activity": "snow",
        "steps": [
          { "primitive": "snow_runs", "params": { "measure": "duration", "group_by": "run" } }
        ],
        "display": { "type": "bar", "title": "Time per run", "unit": "min", "scale": 0.016666666666666666 }
      },
      {
        "id": "snow-jumps", "version": 1, "activity": "snow",
        "steps": [
          { "primitive": "snow_runs", "params": { "measure": "jumps" } }
        ],
        "display": { "type": "number", "title": "Jumps (about)" }
      },
      {
        "id": "snow-air", "version": 1, "activity": "snow",
        "steps": [
          { "primitive": "snow_runs", "params": { "measure": "best_air" } }
        ],
        "display": { "type": "number", "title": "Longest air", "unit": "s" }
      },
      {
        "id": "any-heart-rate", "version": 1,
        "steps": [
          { "primitive": "signal", "params": { "name": "hr.bpm" } },
          { "primitive": "mean" }
        ],
        "display": { "type": "number", "title": "Average heart rate", "unit": "bpm" }
      }
    ]
    """
}

public extension DefaultCards {
    /// Cards for a session: the activity's own plus the ones for every activity.
    static func cards(forSession activity: ActivityKind) -> [AnalysisSpec] {
        all.filter { $0.activity == activity || $0.activity == nil }
    }
}
