
-- =====================================================
-- Wind Energy Analytics
-- 05 - Temperature Monitoring
-- =====================================================

BEGIN;

-- 1. Daily Temperature Monitoring

CREATE OR REPLACE VIEW analytics.vw_temperature_monitoring AS

SELECT
    date,
    year,
    month,

    COUNT(*) AS sample_count,

    AVG(envir_temp) AS avg_environment_temp,
    AVG(nacel_temp) AS avg_nacelle_temp,

    AVG(gear_oil_temp) FILTER (
        WHERE gear_oil_temp BETWEEN -40 AND 150
    ) AS avg_gear_oil_temp,

    AVG(gear_bear_temp) FILTER (
        WHERE gear_bear_temp BETWEEN -40 AND 150
    ) AS avg_gear_bearing_temp,

    AVG(gen_ph1_temp) FILTER (
        WHERE gen_ph1_temp BETWEEN -40 AND 150
    ) AS avg_generator_phase1_temp,

    AVG(gen_ph2_temp) FILTER (
        WHERE gen_ph2_temp BETWEEN -40 AND 150
    ) AS avg_generator_phase2_temp,

    AVG(gen_ph3_temp) FILTER (
        WHERE gen_ph3_temp BETWEEN -40 AND 150
    ) AS avg_generator_phase3_temp,

    AVG(gen_bear_temp) FILTER (
        WHERE gen_bear_temp BETWEEN -40 AND 150
    ) AS avg_generator_bearing_temp,

    MAX(gear_oil_temp) AS max_raw_gear_oil_temp,

    MAX(gear_bear_temp) AS max_raw_gear_bearing_temp,

    MAX(gen_bear_temp) AS max_raw_generator_bearing_temp,

    AVG(gear_bear_temp - envir_temp) FILTER (
        WHERE gear_bear_temp BETWEEN -40 AND 150
    ) AS avg_gear_bearing_temp_delta,

    AVG(power) FILTER (
        WHERE power_range_inconsistent IS FALSE
    ) AS avg_power_kw,

    COUNT(*) FILTER (
        WHERE temperature_anomaly
    ) AS temperature_anomaly_count

FROM analytics.fact_scada

GROUP BY date, year, month;


-- 2. Sensor Temperature Summary

CREATE OR REPLACE VIEW analytics.vw_temperature_summary AS

SELECT
    s.sensor_name,

    COUNT(s.temperature) AS sample_count,

    MIN(s.temperature) AS raw_min_temp,

    MAX(s.temperature) AS raw_max_temp,

    ROUND(
        AVG(s.temperature) FILTER (
            WHERE s.temperature BETWEEN -40 AND 150
        )::numeric, 2
    ) AS screened_avg_temp,

    ROUND(
        (
            PERCENTILE_CONT(0.95)
            WITHIN GROUP (ORDER BY s.temperature)
            FILTER (
                WHERE s.temperature BETWEEN -40 AND 150
            )
        )::numeric, 2
    ) AS screened_p95_temp,

    COUNT(*) FILTER (
        WHERE s.temperature NOT BETWEEN -40 AND 150
    ) AS out_of_range_count

FROM analytics.fact_scada f

CROSS JOIN LATERAL (
    VALUES
        ('Gearbox Oil', f.gear_oil_temp),
        ('Gearbox Bearing', f.gear_bear_temp),
        ('Generator Phase 1', f.gen_ph1_temp),
        ('Generator Phase 2', f.gen_ph2_temp),
        ('Generator Phase 3', f.gen_ph3_temp),
        ('Generator Bearing', f.gen_bear_temp)
) AS s(sensor_name, temperature)

GROUP BY s.sensor_name;


COMMIT;


-- 3. Validate Sensor Summary

SELECT *
FROM analytics.vw_temperature_summary
ORDER BY sensor_name;


-- 4. Validate Annual Temperature Trends

SELECT
    year,

    ROUND(
        AVG(gear_oil_temp) FILTER (
            WHERE gear_oil_temp BETWEEN -40 AND 150
        )::numeric, 2
    ) AS avg_gear_oil_temp,

    ROUND(
        AVG(gear_bear_temp) FILTER (
            WHERE gear_bear_temp BETWEEN -40 AND 150
        )::numeric, 2
    ) AS avg_gear_bearing_temp,

    ROUND(
        AVG(gen_bear_temp) FILTER (
            WHERE gen_bear_temp BETWEEN -40 AND 150
        )::numeric, 2
    ) AS avg_generator_bearing_temp,

    COUNT(*) FILTER (
        WHERE temperature_anomaly
    ) AS temperature_anomalies

FROM analytics.fact_scada

GROUP BY year

ORDER BY year;
