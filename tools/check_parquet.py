"""Checks the Parquet files written by the Core tests can be read by pyarrow."""
import sys
import pyarrow.parquet as pq

folder = sys.argv[1]
accel = pq.read_table(f"{folder}/accelerometer.parquet")
assert accel.column_names == ["time", "x", "y", "z"], accel.column_names
assert accel.num_rows == 7000, accel.num_rows
assert accel.column("z")[6999].as_py() == 6999.0
hr = pq.read_table(f"{folder}/heartRate.parquet").to_pydict()
assert hr["bpm"] == [120.0, 125.0], hr
print("Parquet OK:", accel.num_rows, "rows")
