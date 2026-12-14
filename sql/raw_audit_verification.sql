-- =============================================================================
-- Raw Layer Coverage & Temporal Span Verification
-- Purpose:
--   1. Verify annual row counts across all three raw EFSA enforcement tables
--      (border controls, general exceedances, and import exceedances) for
--      report years 2021-2024.
--   2. Confirm total row counts and min/max observation years for the raw
--      JSONB Eurostat trade (2020-2025) and FAOSTAT pesticide (1990-2024) tables.
-- =============================================================================

-- 1. Check EFSA row counts grouped by target raw table and report year
SELECT 'raw.raw_efsa_border_controls' AS table_name, report_year, COUNT(*) AS rows
FROM raw.raw_efsa_border_controls GROUP BY report_year
UNION ALL
SELECT 'raw.raw_efsa_general_exceedances', report_year, COUNT(*)
FROM raw.raw_efsa_general_exceedances GROUP BY report_year
UNION ALL
SELECT 'raw.raw_efsa_import_exceedances', report_year, COUNT(*)
FROM raw.raw_efsa_import_exceedances GROUP BY report_year
ORDER BY table_name, report_year;

-- 2. Check total row counts and earliest/latest years in raw JSONB trade and pesticide tables
SELECT 'raw.eurostat_trade' AS table_name,
       MIN(LEFT(source_record ->> 'TIME_PERIOD', 4)::INT) AS min_year,
       MAX(LEFT(source_record ->> 'TIME_PERIOD', 4)::INT) AS max_year,
       COUNT(*) AS rows
FROM raw.eurostat_trade
UNION ALL
SELECT 'raw.faostat_pesticides',
       MIN((source_record ->> 'Year')::INT),
       MAX((source_record ->> 'Year')::INT),
       COUNT(*)
FROM raw.faostat_pesticides
ORDER BY table_name;
