
-- =====================================================
-- Wind Energy Analytics
-- 04 - Wind Turbine Power Curve
-- =====================================================

CREATE OR REPLACE VIEW analytics.vw_power_curve AS

WITH wind_bins AS (

    SELECT
        FLOOR(wind_speed * 2) / 2.0
            AS wind_speed_bin,

        power,
        rotor_rpm,
        gen_rpm

    FROM analytics.fact_scada

    WHERE wind_speed IS NOT NULL
      AND power IS NOT NULL
      AND invalid_wind_speed IS FALSE
      AND invalid_power IS FALSE
      AND power_range_inconsistent IS FALSE

)

SELECT
    wind_speed_bin,

    wind_speed_bin + 0.5
        AS wind_speed_bin_upper,

    COUNT(*) AS sample_count,

    ROUND(AVG(power)::numeric, 2)
        AS avg_power_kw,

    ROUND(
        PERCENTILE_CONT(0.5)
        WITHIN GROUP (ORDER BY power)::numeric,
        2
    ) AS median_power_kw,

    ROUND(MIN(power)::numeric, 2)
        AS min_power_kw,

    ROUND(MAX(power)::numeric, 2)
        AS max_power_kw,

    ROUND(
        PERCENTILE_CONT(0.1)
        WITHIN GROUP (ORDER BY power)::numeric,
        2
    ) AS p10_power_kw,

    ROUND(
        PERCENTILE_CONT(0.9)
        WITHIN GROUP (ORDER BY power)::numeric,
        2
    ) AS p90_power_kw,

    ROUND(STDDEV_SAMP(power)::numeric, 2)
        AS std_power_kw,

    ROUND(AVG(rotor_rpm)::numeric, 2)
        AS avg_rotor_rpm,

    ROUND(AVG(gen_rpm)::numeric, 2)
        AS avg_generator_rpm,

    ROUND(
        (AVG(power) / 850.0 * 100)::numeric,
        2
    ) AS rated_power_utilization_pct,

    COUNT(*) >= 30 AS sufficient_samples

FROM wind_bins

GROUP BY wind_speed_bin;


-- Validate Power Curve

SELECT
    wind_speed_bin,
    sample_count,
    avg_power_kw,
    median_power_kw,
    p10_power_kw,
    p90_power_kw,
    max_power_kw

FROM analytics.vw_power_curve

WHERE sufficient_samples

ORDER BY wind_speed_bin;


-- Validate Total Samples

SELECT
    COUNT(*) AS total_wind_bins,
    SUM(sample_count) AS total_samples,

    COUNT(*) FILTER (
        WHERE sufficient_samples
    ) AS sufficient_sample_bins

FROM analytics.vw_power_curve;

