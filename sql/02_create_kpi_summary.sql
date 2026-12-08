
-- =====================================================
-- Wind Energy Analytics
-- 02 - KPI Summary
-- =====================================================

CREATE OR REPLACE VIEW analytics.vw_kpi_summary AS

WITH metrics AS (

    SELECT
        MIN(timestamps) AS first_timestamp,
        MAX(timestamps) AS last_timestamp,

        COUNT(*) AS total_records,

        COUNT(power) AS valid_power_records,

        COUNT(*) FILTER (
            WHERE power IS NOT NULL
              AND power_range_inconsistent IS FALSE
        ) AS accepted_power_records,

        COUNT(*) FILTER (
            WHERE has_quality_issue
        ) AS flagged_records,

        COUNT(*) FILTER (
            WHERE has_time_gap
        ) AS time_gap_events,

        AVG(wind_speed) AS avg_wind_speed,

        AVG(power) FILTER (
            WHERE power_range_inconsistent IS FALSE
        ) AS avg_power,

        MAX(power) FILTER (
            WHERE power_range_inconsistent IS FALSE
        ) AS peak_power,

        SUM(energy_production_kwh) FILTER (
            WHERE power_range_inconsistent IS FALSE
        ) AS production_kwh,

        SUM(energy_consumption_kwh) FILTER (
            WHERE power_range_inconsistent IS FALSE
        ) AS consumption_kwh,

        SUM(net_energy_kwh) FILTER (
            WHERE power_range_inconsistent IS FALSE
        ) AS net_energy_kwh

    FROM analytics.fact_scada

),

coverage AS (

    SELECT
        *,

        (
            EXTRACT(EPOCH FROM
                (last_timestamp - first_timestamp)
            ) / 600
        )::bigint + 1 AS expected_records

    FROM metrics

)

SELECT
    first_timestamp,
    last_timestamp,

    total_records,
    expected_records,
    expected_records - total_records AS missing_records,

    valid_power_records,
    accepted_power_records,
    flagged_records,
    time_gap_events,

    850 AS rated_capacity_kw,

    ROUND(
        (production_kwh / 1000)::numeric, 2
    ) AS production_mwh,

    ROUND(
        (consumption_kwh / 1000)::numeric, 2
    ) AS consumption_mwh,

    ROUND(
        (net_energy_kwh / 1000)::numeric, 2
    ) AS net_energy_mwh,

    ROUND(avg_wind_speed::numeric, 2)
        AS avg_wind_speed_ms,

    ROUND(avg_power::numeric, 2)
        AS avg_power_kw,

    ROUND(peak_power::numeric, 2)
        AS peak_power_kw,

    ROUND(
        100.0 * total_records
        / NULLIF(expected_records, 0), 2
    ) AS data_coverage_pct,

    ROUND(
        100.0 * accepted_power_records
        / NULLIF(expected_records, 0), 2
    ) AS usable_power_coverage_pct,

    ROUND(
        100.0 * flagged_records
        / NULLIF(total_records, 0), 4
    ) AS anomaly_rate_pct,

    ROUND(
        (
            100.0 * production_kwh
            / NULLIF(
                850.0 * accepted_power_records / 6.0,
                0
            )
        )::numeric, 2
    ) AS observed_capacity_factor_pct,

    ROUND(
        (
            100.0 * production_kwh
            / NULLIF(
                850.0 * expected_records / 6.0,
                0
            )
        )::numeric, 2
    ) AS period_capacity_factor_lower_bound_pct

FROM coverage;


-- Validate KPI Summary

SELECT *
FROM analytics.vw_kpi_summary;
