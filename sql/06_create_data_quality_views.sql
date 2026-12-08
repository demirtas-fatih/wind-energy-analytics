
-- =====================================================
-- Wind Energy Analytics
-- 06 - Sensor Anomaly & Data Quality Analysis
-- =====================================================

BEGIN;


-- 1. Detailed Sensor Anomalies

CREATE OR REPLACE VIEW analytics.vw_sensor_anomalies AS

SELECT
    timestamps,
    date,
    year,
    month,
    hour,

    wind_speed,
    power,
    rotor_rpm,
    gen_rpm,

    gear_oil_temp,
    gear_bear_temp,
    gen_ph1_temp,
    gen_ph2_temp,
    gen_ph3_temp,
    gen_bear_temp,

    invalid_wind_speed,
    invalid_wind_std,
    invalid_power,
    invalid_wind_direction,
    invalid_relative_direction,
    power_range_inconsistent,
    temperature_anomaly,

    (
        invalid_wind_speed::integer
        + invalid_wind_std::integer
        + invalid_power::integer
        + invalid_wind_direction::integer
        + invalid_relative_direction::integer
        + power_range_inconsistent::integer
        + temperature_anomaly::integer
    ) AS issue_count

FROM analytics.fact_scada

WHERE has_quality_issue IS TRUE;


-- 2. Data Quality Issue Summary

CREATE OR REPLACE VIEW analytics.vw_data_quality_summary AS

SELECT
    q.issue_type,

    COUNT(*) AS total_records,

    COUNT(*) FILTER (
        WHERE q.is_flagged
    ) AS issue_count,

    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE q.is_flagged
        ) / NULLIF(COUNT(*), 0),
        4
    ) AS issue_rate_pct

FROM analytics.fact_scada f

CROSS JOIN LATERAL (
    VALUES
        ('Invalid Wind Speed', f.invalid_wind_speed),
        ('Invalid Wind StdDev', f.invalid_wind_std),
        ('Invalid Power', f.invalid_power),
        ('Invalid Wind Direction', f.invalid_wind_direction),
        ('Invalid Relative Direction', f.invalid_relative_direction),
        ('Inconsistent Power Range', f.power_range_inconsistent),
        ('Temperature Anomaly', f.temperature_anomaly)
) AS q(issue_type, is_flagged)

GROUP BY q.issue_type;


-- 3. Monthly Data Quality

CREATE OR REPLACE VIEW analytics.vw_monthly_data_quality AS

SELECT
    month_start,
    year,
    month,

    expected_records,
    total_records,
    missing_records,
    accepted_power_records,
    flagged_records,
    time_gap_events,

    ROUND(
        data_coverage_pct::numeric, 2
    ) AS data_coverage_pct,

    ROUND(
        100.0 * flagged_records
        / NULLIF(total_records, 0), 4
    ) AS anomaly_rate_pct,

    ROUND(
        100.0 * accepted_power_records
        / NULLIF(expected_records, 0), 2
    ) AS usable_power_coverage_pct

FROM analytics.vw_monthly_performance;


-- 4. Time Gap Analysis

CREATE OR REPLACE VIEW analytics.vw_time_gaps AS

SELECT
    timestamps
        - interval_minutes * INTERVAL '1 minute'
        AS previous_timestamp,

    timestamps AS next_timestamp,

    year,
    month,

    interval_minutes AS gap_minutes,

    ROUND(
        interval_minutes / 60.0, 2
    ) AS gap_hours,

    ROUND(
        interval_minutes / 1440.0, 2
    ) AS gap_days,

    interval_minutes / 10 - 1
        AS estimated_missing_records

FROM analytics.fact_scada

WHERE has_time_gap IS TRUE;


COMMIT;


-- 5. Validate Data Quality Summary

SELECT *
FROM analytics.vw_data_quality_summary
ORDER BY issue_count DESC;


-- 6. Validate Unique Anomaly Records

SELECT
    COUNT(*) AS unique_flagged_records,
    SUM(issue_count) AS total_quality_flags,

    COUNT(*) FILTER (
        WHERE issue_count > 1
    ) AS records_with_multiple_issues

FROM analytics.vw_sensor_anomalies;


-- 7. Largest Time Gaps

SELECT *
FROM analytics.vw_time_gaps
ORDER BY gap_minutes DESC
LIMIT 10;


-- 8. Validate Missing Records

SELECT
    COUNT(*) AS total_gap_events,
    SUM(estimated_missing_records) AS missing_records
FROM analytics.vw_time_gaps;


-- 9. Validate Timestamp Alignment

SELECT
    COUNT(*) FILTER (
        WHERE timestamps <> DATE_TRUNC('minute', timestamps)
           OR EXTRACT(MINUTE FROM timestamps)::integer % 10 <> 0
    ) AS off_grid_timestamps,

    COUNT(*) FILTER (
        WHERE interval_minutes % 10 <> 0
    ) AS off_grid_intervals

FROM analytics.fact_scada;
