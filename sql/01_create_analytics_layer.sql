
-- =====================================================
-- Wind Energy Analytics
-- 01 - Create Analytics Layer
-- =====================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS analytics;


-- 1. Create Date Dimension

CREATE TABLE IF NOT EXISTS analytics.dim_date (
    date DATE PRIMARY KEY,
    year INTEGER NOT NULL,
    quarter INTEGER NOT NULL,
    month INTEGER NOT NULL,
    month_name VARCHAR(20),
    day INTEGER NOT NULL,
    day_of_week INTEGER NOT NULL,
    day_name VARCHAR(20),
    week_of_year INTEGER,
    is_weekend BOOLEAN
);


-- 2. Populate Date Dimension

INSERT INTO analytics.dim_date
SELECT
    d::date,
    EXTRACT(YEAR FROM d)::integer,
    EXTRACT(QUARTER FROM d)::integer,
    EXTRACT(MONTH FROM d)::integer,
    TO_CHAR(d, 'FMMonth'),
    EXTRACT(DAY FROM d)::integer,
    EXTRACT(ISODOW FROM d)::integer,
    TO_CHAR(d, 'FMDay'),
    EXTRACT(WEEK FROM d)::integer,
    EXTRACT(ISODOW FROM d) IN (6, 7)

FROM generate_series(
    (SELECT MIN(date) FROM staging.scada_clean)::timestamp,
    (SELECT MAX(date) FROM staging.scada_clean)::timestamp,
    INTERVAL '1 day'
) AS g(d)

ON CONFLICT (date) DO NOTHING;


-- 3. Create SCADA Fact Table

CREATE TABLE IF NOT EXISTS analytics.fact_scada (
    LIKE staging.scada_clean INCLUDING DEFAULTS,

    PRIMARY KEY (timestamps),

    FOREIGN KEY (date)
        REFERENCES analytics.dim_date(date)
);


-- 4. Load Fact Table

TRUNCATE TABLE analytics.fact_scada;

INSERT INTO analytics.fact_scada
SELECT *
FROM staging.scada_clean;


-- 5. Create Performance Indexes

CREATE INDEX IF NOT EXISTS idx_scada_date
ON analytics.fact_scada(date);

CREATE INDEX IF NOT EXISTS idx_scada_year_month
ON analytics.fact_scada(year, month);

CREATE INDEX IF NOT EXISTS idx_scada_wind_speed
ON analytics.fact_scada(wind_speed);

CREATE INDEX IF NOT EXISTS idx_scada_quality
ON analytics.fact_scada(timestamps)
WHERE has_quality_issue = TRUE;


-- 6. Update Database Statistics

ANALYZE analytics.fact_scada;
ANALYZE analytics.dim_date;


-- 7. Validate Data Model

SELECT
    'fact_scada' AS table_name,
    COUNT(*) AS total_records
FROM analytics.fact_scada

UNION ALL

SELECT
    'dim_date',
    COUNT(*)
FROM analytics.dim_date;


-- 8. Validate Relationships

SELECT
    COUNT(*) AS unmatched_dates
FROM analytics.fact_scada f
LEFT JOIN analytics.dim_date d
    ON f.date = d.date
WHERE d.date IS NULL;


COMMIT;
