# Wind Turbine SCADA & Performance Analytics

End-to-end analytics project on **real historical SCADA data** from a Vestas V52 wind turbine (850 kW) at Dundalk Institute of Technology, Ireland, covering 2006–2020 at 10-minute resolution.

> **Independent portfolio project.** This project is not affiliated with any employer, turbine manufacturer or operator, and it uses no proprietary data. It analyses a publicly released historical dataset. There is **no live turbine connection and no real-time ingestion**.

**Live dashboard:** https://demirtas-fatih.github.io/wind-energy-analytics/

---

## Key results (full period)

| KPI | Value |
|---|---:|
| SCADA records (after cleaning) | 653,063 |
| Expected 10-minute intervals | 742,272 |
| Data coverage | 87.98% |
| Gross energy production | 18,062.42 MWh |
| Net energy (production − consumption) | 18,022.39 MWh |
| Observed capacity factor | 19.53% |
| Average wind speed | 5.88 m/s |
| Records flagged by quality rules | 497 (0.0761%) |
| Time gaps > 10 minutes | 290 |

## Architecture

```
Mendeley Data (Excel, 653,103 rows)
        │
        ▼
Python / Polars  ──  profiling, quality rules, cleaning     (src/01–03)
        │
        ▼
PostgreSQL       ──  staging.scada_clean (bulk COPY load)   (src/04)
        │
        ▼
SQL analytics    ──  dim_date, fact_scada, KPI and          (sql/01–06)
                     performance views
        │
        ▼
CSV snapshots    ──  11 read-only exports                    (src/05)
        │
        ▼
HTML / Plotly dashboard (static, 4 pages, 15 charts)         (dashboard/)
```

In a real wind farm, data would flow from sensors through the turbine controller and SCADA system into a historian. This project starts from an exported historical file; that industrial chain is context only and is not implemented here.

## Dashboard pages

- **Executive Overview:** production, capacity factor, coverage, wind speed, net energy and peak power, with annual and monthly trends.
- **Turbine Performance:** observed power curve (mean, median, P10–P90), wind speed distribution, rotor/generator speed and the monthly wind/power trend.
- **Condition Monitoring:** gearbox and generator temperature trends, component temperature summary and temperature anomalies.
- **Data Quality:** recorded, missing and flagged intervals, issue categories, annual and monthly coverage and the largest data gaps.

A global year filter applies to KPIs and trends. Power curve, wind distribution, RPM, component temperature summary and largest gaps always show the full period and are labelled that way.

## Methodology

**Cleaning (Python / Polars)**
- Exact duplicates: none found. 20 timestamps had two conflicting records each; all 40 records were quarantined rather than choosing one arbitrarily.
- `GenTemp` dropped: the sensor is inactive (constant placeholder value).
- Seven screening flags: wind speed outside 0–60 m/s, wind speed std outside 0–60, power outside −100–1,000 kW, absolute wind direction outside 0–360°, relative direction beyond ±360°, `MinPower > Power` or `Power > MaxPower`, and gearbox/generator temperatures outside −40–150 °C.
- These thresholds are **provisional data quality rules, not manufacturer alarm limits**. Invalid wind, power and direction values are set to null; flagged temperatures are kept for analysis.
- Energy per interval: `Power / 6` kWh, split into production (positive) and consumption (negative). Gaps are never filled or multiplied out.

**KPI definitions (SQL)**
- *Accepted power:* non-null power with a consistent min/max range.
- *Expected intervals:* every 10-minute slot between the first and last timestamp.
- *Observed capacity factor:* positive production ÷ (850 kW × accepted interval hours). It is **not** availability.
- *Period capacity factor lower bound* (17.18%): the same production over all expected intervals, assuming no production in missing intervals.
- *Peak power* is the maximum 10-minute average, not an instantaneous value.
- Period figures are recomputed from sums and counts, not averaged from daily or monthly percentages.

## Limitations

- 2006 (from 30 Jan) and 2020 (to 12 Mar) are partial years. The 2020 capacity factor reflects winter months only.
- 2010–2011 have low coverage. The largest single gap (28 May 2010 – 6 Apr 2011, ~312 days) accounts for about half of all missing intervals.
- Missing data is not proof of downtime, and zero or negative power is not proof of a fault.
- The dataset publisher reports a gearbox changeout from 4 Oct 2018 to 27 Jul 2019 with no positive power output. This is consistent with the low capacity factors in 2018 and 2019. This project makes no further fault diagnosis.
- The power curve covers all operating conditions and is not a manufacturer or IEC 61400-12 power curve.
- Wind speed comes from the nacelle anemometer, which is affected by the rotor.
- Timestamps have no documented time zone.

## Project structure

```
wind-energy-analytics/
├── src/          Python ETL scripts (01_profiling → 05_export)
├── sql/          PostgreSQL analytics layer (01 → 06)
├── dashboard/    Static HTML/CSS/JS dashboard and 11 CSV snapshots
├── docs/         Data quality log
├── data/raw/     Source Excel (not in repo – download below)
└── data/processed/  Cleaned outputs (not in repo – regenerated by src/03)
```

## How to run

**View the dashboard only** (no database needed):

```bash
python -m http.server 8000 --directory dashboard
# open http://localhost:8000
```

An internet connection is needed for Plotly and Papa Parse (loaded from CDN).

**Rebuild the full pipeline:**

1. Download the Excel file from the source below and save it as `data/raw/scada_raw.xlsx`.
2. Create an environment: `python3 -m venv .venv && source .venv/bin/activate && pip install -r requirements.txt`
3. Run `src/01_data_profiling.py`, `02_data_quality.py` and `03_data_cleaning.py`.
4. Create a PostgreSQL database `wind_energy_db` and run `src/04_load_to_postgresql.py`. The password is asked interactively and never stored.
5. Run the SQL files in order, for example:
   `psql -h localhost -U postgres -d wind_energy_db -v ON_ERROR_STOP=1 -f sql/01_create_analytics_layer.sql`
6. Run `src/05_export_dashboard_data.py` to refresh the dashboard CSVs.

## Data source and licence

Byrne, R. & MacArtain, P. (2022). *Vestas V52 Wind Turbine, 10-minute SCADA Data, 2006–2020 – Dundalk Institute of Technology, Ireland* (Version 2). Mendeley Data. https://doi.org/10.17632/tm988rs48k.2

Data article: Byrne, R. & MacArtain, P. (2023). Multi-annual time series operational data for a Vestas V52 wind turbine located in a coastal peri-urban environment in Ireland. *Data in Brief*, 48, 109227. https://doi.org/10.1016/j.dib.2023.109227

The dataset is licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The CSV files in `dashboard/data/` are aggregated and cleaned derivatives of that dataset, created by this project.

## Tech stack

Python 3.9 · Polars · PostgreSQL 18 · SQL · psycopg2 · JavaScript · Plotly.js · Papa Parse

## Author

Fatih Demirtas – Data Analyst & BI Specialist
