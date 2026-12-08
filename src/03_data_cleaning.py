
import polars as pl
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "data/raw/scada_raw.xlsx"
OUTPUT = ROOT / "data/processed"

OUTPUT.mkdir(parents=True, exist_ok=True)

print("Loading raw SCADA data...")
df = pl.read_excel(RAW)

raw_count = df.height
print("Raw records:", raw_count)

# 1. Remove exact duplicates
df = df.unique(maintain_order=True)

exact_duplicates = raw_count - df.height
print("Exact duplicates removed:", exact_duplicates)

# 2. Quarantine conflicting timestamps
conflicts = df.filter(
    pl.col("Timestamps").is_duplicated()
)

conflicts.write_csv(
    OUTPUT / "duplicate_conflicts.csv"
)

df = df.filter(
    ~pl.col("Timestamps").is_duplicated()
)

print("Conflicting records excluded:", conflicts.height)

# 3. Remove inactive sensor
df = df.drop("GenTemp")

# 4. Create data quality flags
df = df.with_columns(
    (
        (pl.col("WindSpeed") < 0)
        | (pl.col("WindSpeed") > 60)
    ).alias("invalid_wind_speed"),

    (
        (pl.col("StdDevWindSpeed") < 0)
        | (pl.col("StdDevWindSpeed") > 60)
    ).alias("invalid_wind_std"),

    (
        (pl.col("Power") < -100)
        | (pl.col("Power") > 1000)
    ).alias("invalid_power"),

    (
        (pl.col("WindDirAbs") < 0)
        | (pl.col("WindDirAbs") > 360)
    ).alias("invalid_wind_direction"),

    (
        pl.col("WindDirRel").abs() > 360
    ).alias("invalid_relative_direction"),

    (
        (pl.col("MinPower") > pl.col("Power"))
        | (pl.col("Power") > pl.col("MaxPower"))
    ).alias("power_range_inconsistent"),

    pl.any_horizontal(
        [
            (pl.col(c) > 150) | (pl.col(c) < -40)
            for c in [
                "GearOilTemp",
                "GearBearTemp",
                "GenPh1Temp",
                "GenPh2Temp",
                "GenPh3Temp",
                "GenBearTemp"
            ]
        ]
    ).alias("temperature_anomaly")
)

flags = [
    "invalid_wind_speed",
    "invalid_wind_std",
    "invalid_power",
    "invalid_wind_direction",
    "invalid_relative_direction",
    "power_range_inconsistent",
    "temperature_anomaly"
]

df = df.with_columns(
    pl.any_horizontal(
        [pl.col(c) for c in flags]
    ).alias("has_quality_issue")
)

# 5. Export suspicious original measurements
anomalies = df.filter(
    pl.col("has_quality_issue")
)

anomalies.write_csv(
    OUTPUT / "sensor_anomalies.csv"
)

# 6. Replace invalid measurements with null
rules = {
    "WindSpeed": "invalid_wind_speed",
    "StdDevWindSpeed": "invalid_wind_std",
    "Power": "invalid_power",
    "WindDirAbs": "invalid_wind_direction",
    "WindDirRel": "invalid_relative_direction"
}

df = df.with_columns(
    [
        pl.when(pl.col(flag))
        .then(None)
        .otherwise(pl.col(sensor))
        .alias(sensor)
        for sensor, flag in rules.items()
    ]
)

# 7. Sort by timestamp and detect gaps
df = df.sort("Timestamps")

df = df.with_columns(
    pl.col("Timestamps")
    .diff()
    .dt.total_minutes()
    .alias("interval_minutes")
)

df = df.with_columns(
    (pl.col("interval_minutes") > 10)
    .fill_null(False)
    .alias("has_time_gap")
)

# 8. Feature engineering
df = df.with_columns(
    pl.col("Timestamps").dt.date().alias("date"),
    pl.col("Timestamps").dt.year().alias("year"),
    pl.col("Timestamps").dt.month().alias("month"),
    pl.col("Timestamps").dt.hour().alias("hour"),

    (pl.col("Power") / 6)
    .alias("net_energy_kwh"),

    (pl.col("Power").clip(lower_bound=0) / 6)
    .alias("energy_production_kwh"),

    (
        (-pl.col("Power")).clip(lower_bound=0) / 6
    ).alias("energy_consumption_kwh")
)

# 9. Export processed dataset
df.write_parquet(
    OUTPUT / "scada_clean.parquet"
)

df.write_csv(
    OUTPUT / "scada_clean.csv"
)

# 10. ETL summary
print("\n--- ETL SUMMARY ---")
print("Raw records:", raw_count)
print("Exact duplicates removed:", exact_duplicates)
print("Conflicting records excluded:", conflicts.height)
print("Processed records:", df.height)
print("Processed columns:", df.width)
print("Flagged sensor records:", anomalies.height)

print("\n--- QUALITY FLAGS ---")

for flag in flags:
    print(flag, ":", df[flag].sum())

print("\n--- ENERGY SUMMARY ---")
print(
    "Observed production (MWh):",
    round(df["energy_production_kwh"].sum() / 1000, 2)
)

print(
    "Observed consumption (MWh):",
    round(df["energy_consumption_kwh"].sum() / 1000, 2)
)

print("\nETL pipeline completed successfully!")
