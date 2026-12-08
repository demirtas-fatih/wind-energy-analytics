
import polars as pl
from pathlib import Path

# Raw SCADA data
file_path = (
    Path(__file__).resolve().parents[1]
    / "data/raw/scada_raw.xlsx"
)

print("Loading SCADA dataset...")

df = pl.read_excel(file_path)

print("\n--- DATASET SHAPE ---")
print(df.shape)

print("\n--- COLUMN NAMES ---")
print(df.columns)

print("\n--- DATA TYPES ---")
print(df.schema)

print("\n--- FIRST 5 ROWS ---")
print(df.head(5))

print("\n--- MISSING VALUES ---")
print(df.null_count())

print("\n--- DESCRIPTIVE STATISTICS ---")
print(df.describe())
