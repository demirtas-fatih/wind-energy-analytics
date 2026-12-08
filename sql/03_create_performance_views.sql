
-- =====================================================
-- Wind Energy Analytics
-- 03 - Performance Views
-- =====================================================

BEGIN;


-- 1. Daily Performance

CREATE OR REPLACE VIEW analytics.vw_daily_performance AS

WITH bounds AS (
    SELECT
        MIN(timestamps) AS first_ts,
        MAX(timestamps) AS last_ts
    FROM analytics.fact_scada
),

daily AS (
    SELECT
        date,

        COUNT(*) AS total_records,

        COUNT(*) FILTER (
            WHERE power IS NOT NULL
              AND power_range_inconsistent IS FALSE
        ) AS accepted_power_records,

        COUNT(wind_speed) AS valid_wind_records,

        SUM(wind_speed) AS wind_speed_sum,

        SUM(power) FILTER (
            WHERE power_range_inconsistent IS FALSE
        ) AS power_sum,

        MAX(power) FILTER (
            WHERE power_range_inconsistent IS FALSE
        ) AS peak_power_kw,

        SUM(energy_production_kwh) FILTER (
            WHERE power_range_inconsistent IS FALSE
        ) AS production_kwh,

        SUM(energy_consumption_kwh) FILTER (
            WHERE power_range_inconsistent IS FALSE
        ) AS consumption_kwh,

        SUM(net_energy_kwh) FILTER (
            WHERE power_range_inconsistent IS FALSE
        ) AS net_energy_kwh,

        COUNT(*) FILTER (
            WHERE has_quality_issue
        ) AS flagged_records,

        COUNT(*) FILTER (
            WHERE has_time_gap
        ) AS time_gap_events

    FROM analytics.fact_scada

    GROUP BY date
),

calendar AS (
    SELECT
        d.date,
        d.year,
        d.month,
        d.month_name,

        (
            EXTRACT(EPOCH FROM (
                LEAST(
                    d.date::timestamp
                    + INTERVAL '1 day',
                    b.last_ts + INTERVAL '10 minutes'
                )
                -
                GREATEST(
                    d.date::timestamp,
                    b.first_ts
                )
            )) / 600
        )::bigint AS expected_records

    FROM analytics.dim_date d

    CROSS JOIN bounds b

    WHERE d.date BETWEEN
        b.first_ts::date AND b.last_ts::date
)

SELECT
    c.date,
    c.year,
    c.month,
    c.month_name,

    c.expected_records,

    COALESCE(d.total_records, 0)
        AS total_records,

    c.expected_records
        - COALESCE(d.total_records, 0)
        AS missing_records,

    COALESCE(d.accepted_power_records, 0)
        AS accepted_power_records,

    COALESCE(d.valid_wind_records, 0)
        AS valid_wind_records,

    d.wind_speed_sum,
    d.power_sum,

    d.production_kwh / 1000.0
        AS production_mwh,

    d.consumption_kwh / 1000.0
        AS consumption_mwh,

    d.net_energy_kwh / 1000.0
        AS net_energy_mwh,

    d.wind_speed_sum
        / NULLIF(d.valid_wind_records, 0)
        AS avg_wind_speed_ms,

    d.power_sum
        / NULLIF(d.accepted_power_records, 0)
        AS avg_power_kw,

    d.peak_power_kw,

    100.0 * COALESCE(d.total_records, 0)
        / NULLIF(c.expected_records, 0)
        AS data_coverage_pct,

    100.0 * d.production_kwh
        / NULLIF(
            850.0 * d.accepted_power_records / 6.0,
            0
        )
        AS observed_capacity_factor_pct,

    COALESCE(d.flagged_records, 0)
        AS flagged_records,

    COALESCE(d.time_gap_events, 0)
        AS time_gap_events

FROM calendar c

LEFT JOIN daily d
    ON c.date = d.date;


-- 2. Monthly Performance

CREATE OR REPLACE VIEW analytics.vw_monthly_performance AS

SELECT
    DATE_TRUNC('month', date)::date AS month_start,

    year,
    month,
    month_name,

    SUM(expected_records) AS expected_records,
    SUM(total_records) AS total_records,
    SUM(missing_records) AS missing_records,
    SUM(accepted_power_records) AS accepted_power_records,

    SUM(production_mwh) AS production_mwh,
    SUM(consumption_mwh) AS consumption_mwh,
    SUM(net_energy_mwh) AS net_energy_mwh,

    SUM(wind_speed_sum)
        / NULLIF(SUM(valid_wind_records), 0)
        AS avg_wind_speed_ms,

    SUM(power_sum)
        / NULLIF(SUM(accepted_power_records), 0)
        AS avg_power_kw,

    MAX(peak_power_kw) AS peak_power_kw,

    100.0 * SUM(total_records)
        / NULLIF(SUM(expected_records), 0)
        AS data_coverage_pct,

    100.0 * SUM(production_mwh) * 1000
        / NULLIF(
            850.0 * SUM(accepted_power_records) / 6.0,
            0
        )
        AS observed_capacity_factor_pct,

    SUM(flagged_records) AS flagged_records,
    SUM(time_gap_events) AS time_gap_events

FROM analytics.vw_daily_performance

GROUP BY
    DATE_TRUNC('month', date)::date,
    year,
    month,
    month_name;


-- 3. Yearly Performance

CREATE OR REPLACE VIEW analytics.vw_yearly_performance AS

SELECT
    year,

    SUM(expected_records) AS expected_records,
    SUM(total_records) AS total_records,
    SUM(missing_records) AS missing_records,
    SUM(accepted_power_records) AS accepted_power_records,

    SUM(production_mwh) AS production_mwh,
    SUM(consumption_mwh) AS consumption_mwh,
    SUM(net_energy_mwh) AS net_energy_mwh,

    SUM(wind_speed_sum)
        / NULLIF(SUM(valid_wind_records), 0)
        AS avg_wind_speed_ms,

    SUM(power_sum)
        / NULLIF(SUM(accepted_power_records), 0)
        AS avg_power_kw,

    MAX(peak_power_kw) AS peak_power_kw,

    100.0 * SUM(total_records)
        / NULLIF(SUM(expected_records), 0)
        AS data_coverage_pct,

    100.0 * SUM(production_mwh) * 1000
        / NULLIF(
            850.0 * SUM(accepted_power_records) / 6.0,
            0
        )
        AS observed_capacity_factor_pct,

    SUM(flagged_records) AS flagged_records,
    SUM(time_gap_events) AS time_gap_events

FROM analytics.vw_daily_performance

GROUP BY year;


COMMIT;


-- 4. Validate Views

SELECT
    'Daily' AS view_name,
    COUNT(*) AS records
FROM analytics.vw_daily_performance

UNION ALL

SELECT
    'Monthly',
    COUNT(*)
FROM analytics.vw_monthly_performance

UNION ALL

SELECT
    'Yearly',
    COUNT(*)
FROM analytics.vw_yearly_performance;


-- 5. Validate Yearly Production

SELECT
    year,
    total_records,
    missing_records,
    ROUND(production_mwh::numeric, 2)
        AS production_mwh,
    ROUND(data_coverage_pct::numeric, 2)
        AS coverage_pct,
    ROUND(observed_capacity_factor_pct::numeric, 2)
        AS capacity_factor_pct

FROM analytics.vw_yearly_performance

ORDER BY year;


-- 6. Reconcile Energy and Coverage

SELECT
    SUM(total_records) AS total_records,
    SUM(expected_records) AS expected_records,
    SUM(missing_records) AS missing_records,
    ROUND(SUM(production_mwh)::numeric, 2)
        AS production_mwh

FROM analytics.vw_daily_performance;
