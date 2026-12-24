# Analysis specs and the primitive catalog

An analysis card is a JSON recipe (`AnalysisSpec`). Steps run in order; each
reads the previous step's value. The engine is deterministic: same spec, same
data, same result. The agent (M4) writes specs; it never computes numbers itself.

```json
{
  "id": "football-sprints", "version": 1, "activity": "football",
  "steps": [
    { "primitive": "signal", "params": { "name": "gps.speed" } },
    { "primitive": "threshold_events", "params": { "above": 5.5, "min_duration_s": 1 } },
    { "primitive": "count" }
  ],
  "display": { "type": "number", "title": "Sprints" }
}
```

## Signals

| Name | Meaning |
| --- | --- |
| gps.speed | GPS speed, m/s |
| hr.bpm | Heart rate |
| accel.norm | Raw acceleration magnitude, g (1 at rest) |
| motion.user.norm | Acceleration without gravity, g |
| motion.rot.norm | Rotation speed, rad/s |
| motion.yawRate | Rotation around the wrist axis, rad/s |
| baro.alt | Relative altitude, m |

## Primitives

| Primitive | In → out | Params |
| --- | --- | --- |
| signal | → series | name |
| smooth | series → series | window_s |
| abs | series → series | |
| threshold_events | series → events | above, min_duration_s |
| peaks | series → events | min_height, min_distance_s |
| free_fall | accel.norm → jump events (value = height m) | below_g, min_s, max_s |
| split_halves | sets segments | |
| split_by_marker | sets segments | label |
| effort_rest | series → segments | threshold, min_duration_s |
| count | events → number / groups | group_by |
| total_duration | events → number, segments → groups | |
| integrate | series → number / groups | group_by |
| max, mean | series or events → number / groups | group_by |
| zones | series → groups | bounds, labels, measure |
| workload | → number | |
| snow_runs | baro.alt + GPS → number / groups | measure, group_by ("run") |
| heatmap | → grid | rows, cols |

`group_by: "segment"` gives one value per segment set by a split step.

## Display

`type`: number, bar, heatmap, list. `unit` is shown as is; `scale` multiplies
numbers first (3.6 for m/s → km/h, 0.001 for m → km).

Default cards live in `Packages/Core/Sources/Core/Analysis/DefaultCards.swift`.
