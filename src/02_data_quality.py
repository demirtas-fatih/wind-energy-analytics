
import polars as pl
from pathlib import Path

pl.Config.set_tbl_cols(-1)
pl.Config.set_tbl_rows(30)

ROOT = Path(__file__).resolve().parents[1]
FILE = ROOT / "data/raw/scada_raw.xlsx"

print("Loading SCADA data...")
df = pl.read_excel(FILE)

# 1. Dataset overview
print("\n--- DATASET OVERVIEW ---")
print("Total rows:", df.height)
print("Total columns:", df.width)

# 2. Duplicate timestamps
print("\n--- DUPLICATE TIMESTAMPS ---")

duplicates = (
    df.group_by("Timestamps")
    .len()
    .filter(pl.col("len") > 1)
)

print("Duplicate timestamp groups:", duplicates.height)
print(duplicates.head(10))

# 3. Missing time intervals
print("\n--- TIME INTERVAL ANALYSIS ---")

time_df = (
    df.select("Timestamps")
    .drop_nulls()
    .unique()
    .sort("Timestamps")
    .with_columns(
        pl.col("Timestamps")
        .diff()
        .dt.total_minutes()
        .alias("interval_minutes")
    )
)

gaps = time_df.filter(
    pl.col("interval_minutes") > 10
)

print("Number of time gaps:", gaps.height)
print("Largest gaps:")
print(
    gaps.sort("interval_minutes", descending=True)
    .head(10)
)

# 4. Sensor quality report
print("\n--- SENSOR QUALITY REPORT ---")

report = []

for column, dtype in df.schema.items():

    if not dtype.is_numeric():
        continue

    s = df[column]

    report.append({
        "sensor": column,
        "min": float(s.min()),
        "max": float(s.max()),
        "mean": round(float(s.mean()), 2),
        "null_count": s.null_count(),
        "nan_count": (
            int(s.is_nan().sum())
            if dtype.is_float()
            else 0
        ),
        "value_999": int((s == 999).sum()),
        "value_minus_999": int((s == -999).sum())
    })

quality_report = pl.DataFrame(report)

print(quality_report)

# 5. Suspicious wind speed values
print("\n--- SUSPICIOUS WIND SPEED ---")

invalid_wind = df.filter(
    (pl.col("WindSpeed") < 0)
    | (pl.col("WindSpeed") > 60)
)

print("Flagged records:", invalid_wind.height)

print(
    invalid_wind.select(
        "Timestamps",
        "WindSpeed",
        "Power",
        "RotorRPM"
    ).head(10)
)

# 6. Export quality report
output = ROOT / "data/processed"
output.mkdir(parents=True, exist_ok=True)

quality_report.write_csv(
    output / "data_quality_report.csv"
)

print("\nData quality report successfully saved.")
