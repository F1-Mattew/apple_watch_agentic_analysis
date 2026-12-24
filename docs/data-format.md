# Session data format

One folder per session on the watch, in `Application Support/Sessions`:

```
<session id>/
  manifest.json          activity, mode, rates, markers, battery, stats per stream
  accelerometer/0000.bin one file per minute of session
  deviceMotion/0000.bin
  heartRate/0000.bin
  location/0000.bin
  altitude/0000.bin
  heading/0000.bin
  battery/0000.bin
```

Each marker has a `time` (seconds since session start) and an optional `label`,
the note typed or dictated with **Annotate**.

Snow sessions also have `pauses`: `start` and `end` in seconds, `automatic` (a lift
was detected) and `resumedByUser`. Motion and GPS are off during a pause;
barometer and heart rate keep recording.

## Chunk file (.bin), little endian

| Bytes | Field |
| --- | --- |
| 4 | magic `AWSC` |
| 1 | version (1) |
| 1 | stream kind (index in `SensorKind.allCases`) |
| 1 | value size: 4 = float32, 8 = float64 |
| 1 | field count |
| 8 | chunk start, float64 seconds since session start |

Then one record per sample: `dt` float32 (seconds since chunk start),
followed by the fields. A partial record at the end of a file is ignored.

## Fields

| Stream | Fields | Units |
| --- | --- | --- |
| accelerometer | x, y, z | g |
| deviceMotion | qx, qy, qz, qw, rotX..Z, gravX..Z, userX..Z | quaternion, rad/s, g, g |
| heartRate | bpm | beats/min |
| location (float64) | lat, lon, alt, hAcc, vAcc, speed, course, speedAcc | deg, m, m/s |
| altitude | relAlt, pressure | m, kPa |
| heading | magnetic, true, accuracy | degrees |
| battery | level | 0...1 |

`ChunkFormat.decode` in `Packages/Core` reads a file back.

## Transfer and export (M2)

After **End**, the watch sends every file to the iPhone in the background
(WatchConnectivity). The iPhone confirms once it has the full list; only then
does the watch delete the raw files (it keeps `manifest.json`).

On the iPhone, open a session and tap **Export CSV + Parquet**. Files go to
`On My iPhone > AgenticWatch > Exports/<date> <activity>/`:

```
accelerometer.csv  accelerometer.parquet
deviceMotion.csv   deviceMotion.parquet
...
markers.csv        time, label (Annotate notes)
manifest.json
```

Every file has a `time` column: seconds since session start.

Open in a notebook:

```python
import pandas as pd
accel = pd.read_parquet("accelerometer.parquet")
markers = pd.read_csv("markers.csv")
```
