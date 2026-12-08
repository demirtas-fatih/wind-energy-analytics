
# =====================================================
# Wind Energy Analytics
# 05 - Automated Dashboard Data Export
# =====================================================

from pathlib import Path
from getpass import getpass
from time import perf_counter

import polars as pl
import psycopg2


# 1. Project configuration

ROOT = Path(__file__).resolve().parents[1]
EXPORT_DIR = ROOT / "dashboard" / "data"

EXPORT_DIR.mkdir(parents=True, exist_ok=True)


# 2. Analytics views and export configuration

EXPORTS = {
    "kpi_summary": (
        "vw_kpi_summary", ""
    ),
    "daily_performance": (
        "vw_daily_performance", "date"
    ),
    "monthly_performance": (
        "vw_monthly_performance", "month_start"
    ),
    "yearly_performance": (
        "vw_yearly_performance", "year"
    ),
    "power_curve": (
        "vw_power_curve", "wind_speed_bin"
    ),
    "temperature_monitoring": (
        "vw_temperature_monitoring", "date"
    ),
    "temperature_summary": (
        "vw_temperature_summary", "sensor_name"
    ),
    "sensor_anomalies": (
        "vw_sensor_anomalies", "timestamps"
    ),
    "data_quality_summary": (
        "vw_data_quality_summary", "issue_count DESC"
    ),
    "monthly_data_quality": (
        "vw_monthly_data_quality", "month_start"
    ),
    "time_gaps": (
        "vw_time_gaps", "gap_minutes DESC"
    ),
}


# 3. PostgreSQL connection

password = getpass("PostgreSQL password: ")

start_time = perf_counter()

conn = None
export_results = []

try:

    conn = psycopg2.connect(
        host="localhost",
        port=5432,
        database="wind_energy_db",
        user="postgres",
        password=password
    )

    conn.set_session(
        readonly=True,
        isolation_level="REPEATABLE READ"
    )

    print("\nConnected to PostgreSQL successfully.")
    print("Starting dashboard data export...\n")


    # 4. Export analytics views

    for filename, (view_name, order_by) in EXPORTS.items():

        query = f"SELECT * FROM analytics.{view_name}"

        if order_by:
            query += f" ORDER BY {order_by}"

        df = pl.read_database(
            query=query,
            connection=conn
        )

        output_path = EXPORT_DIR / f"{filename}.csv"

        df.write_csv(output_path)

        size_kb = output_path.stat().st_size / 1024

        export_results.append({
            "file": filename,
            "rows": df.height,
            "columns": df.width,
            "size_kb": round(size_kb, 2)
        })

        print(
            f"[OK] {filename}.csv | "
            f"{df.height:,} rows | "
            f"{df.width} columns | "
            f"{size_kb:.2f} KB"
        )


    # 5. Export report

    elapsed = perf_counter() - start_time

    print("\n" + "=" * 60)
    print("DASHBOARD DATA EXPORT REPORT")
    print("=" * 60)

    print(f"Exported files: {len(export_results)}")
    print(f"Total exported rows: "
          f"{sum(r['rows'] for r in export_results):,}")

    print(f"Total size: "
          f"{sum(r['size_kb'] for r in export_results):.2f} KB")

    print(f"Duration: {elapsed:.2f} seconds")
    print(f"Output directory: {EXPORT_DIR}")
    print("Status: SUCCESS")

except Exception as error:

    print(f"\nExport failed: {error}")
    raise

finally:

    if conn is not None:
        conn.close()
        print("\nDatabase connection closed.")
