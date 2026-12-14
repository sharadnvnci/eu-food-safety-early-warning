SELECT '1_efsa_flag_vs_rates' AS rule_name, COUNT(*) AS bad_rows
FROM analytics.mart_quarterly_risk
WHERE efsa_is_missing <> CASE
    WHEN efsa_near_miss_rate_lag IS NULL AND efsa_non_compliant_rate_lag IS NULL THEN 1
    ELSE 0
END
UNION ALL
SELECT '2_efsa_rates_half_null', COUNT(*)
FROM analytics.mart_quarterly_risk
WHERE (efsa_near_miss_rate_lag IS NULL) <> (efsa_non_compliant_rate_lag IS NULL)
UNION ALL
SELECT '3_faostat_flag_vs_values', COUNT(*)
FROM analytics.mart_quarterly_risk
WHERE faostat_is_missing <> CASE
    WHEN faostat_pest_kg_per_ha_lag IS NULL AND faostat_pest_tonnes_lag IS NULL THEN 1
    ELSE 0
END
UNION ALL
SELECT '4_target_flag_vs_count', COUNT(*)
FROM analytics.mart_quarterly_risk
WHERE target_pest_alert_flag <> CASE WHEN target_pest_alert_count >= 1 THEN 1 ELSE 0 END
UNION ALL
SELECT '5_target_pest_gt_all', COUNT(*)
FROM analytics.mart_quarterly_risk
WHERE target_pest_alert_flag > target_all_alert_flag
UNION ALL
SELECT '6_rasff_lag1_gt_lag4', COUNT(*)
FROM analytics.mart_quarterly_risk
WHERE rasff_pest_alerts_lag1 > rasff_pest_alerts_lag4_sum
UNION ALL
SELECT '7_rasff_pest_gt_all_lag4', COUNT(*)
FROM analytics.mart_quarterly_risk
WHERE rasff_pest_alerts_lag4_sum > rasff_all_alerts_lag4_sum
UNION ALL
SELECT '8_rasff_rej_gt_all_lag4', COUNT(*)
FROM analytics.mart_quarterly_risk
WHERE rasff_border_rejections_lag4_sum > rasff_all_alerts_lag4_sum
UNION ALL
SELECT '9_ratio_pos_when_alerts_zero', COUNT(*)
FROM analytics.mart_quarterly_risk
WHERE rasff_pest_alerts_lag4_sum = 0 AND alerts_per_1000t_lag4 <> 0;

--missing-country raw_fao_rows output
WITH missing_iso AS (
    SELECT DISTINCT m.origin_country_iso, dc.country_name_en, dc.m49_code
    FROM analytics.mart_quarterly_risk m
    JOIN integrated.dim_country dc ON dc.origin_country_iso = m.origin_country_iso
    WHERE m.faostat_is_missing = 1
)
SELECT
    mi.origin_country_iso,
    mi.country_name_en,
    mi.m49_code,
    COUNT(r.raw_id) AS raw_fao_rows
FROM missing_iso mi
LEFT JOIN raw.faostat_pesticides r
    ON LPAD(REGEXP_REPLACE(TRIM(r.source_record ->> 'Area Code (M49)'), '[^0-9]', '', 'g'), 3, '0') = mi.m49_code
    OR LOWER(TRIM(r.source_record ->> 'Area')) ILIKE '%' || LOWER(SPLIT_PART(mi.country_name_en, ',', 1)) || '%'
GROUP BY mi.origin_country_iso, mi.country_name_en, mi.m49_code
ORDER BY raw_fao_rows DESC, mi.origin_country_iso;

--DMA, TWN, and PRK actually have for Item Code = '1357'
SELECT
    TRIM(source_record ->> 'Area') AS area_name,
    TRIM(source_record ->> 'Area Code (M49)') AS raw_m49,
    TRIM(source_record ->> 'Item Code') AS item_code,
    TRIM(source_record ->> 'Element Code') AS element_code,
    MIN((source_record ->> 'Year')::INT) AS min_yr,
    MAX((source_record ->> 'Year')::INT) AS max_yr,
    COUNT(*) AS rows
FROM raw.faostat_pesticides
WHERE TRIM(source_record ->> 'Item Code') = '1357'
  AND TRIM(source_record ->> 'Element Code') IN ('5157', '5159')
  AND (
      LPAD(REGEXP_REPLACE(TRIM(source_record ->> 'Area Code (M49)'), '[^0-9]', '', 'g'), 3, '0') IN ('158', '212', '408')
      OR TRIM(source_record ->> 'Area') ILIKE '%Taiwan%'
      OR TRIM(source_record ->> 'Area') ILIKE '%Dominica%'
      OR TRIM(source_record ->> 'Area') ILIKE '%Korea%'
  )
GROUP BY 1, 2, 3, 4
ORDER BY 1, 4;

-- 1. Fix Taiwan M49 in integrated.dim_country
UPDATE integrated.dim_country
SET m49_code = '158'
WHERE origin_country_iso = 'TWN';

-- 2. Insert Taiwan into staging.faostat_pesticides
UPDATE integrated.dim_country
SET m49_code = '158'
WHERE origin_country_iso = 'TWN';

INSERT INTO staging.faostat_pesticides (country_iso, year, item_code, element_code, unit, value)
SELECT DISTINCT ON ((source_record ->> 'Year')::INT, TRIM(source_record ->> 'Item Code'), TRIM(source_record ->> 'Element Code'))
    'TWN',
    (source_record ->> 'Year')::INT,
    TRIM(source_record ->> 'Item Code'),
    TRIM(source_record ->> 'Element Code'),
    TRIM(source_record ->> 'Unit'),
    (source_record ->> 'Value')::NUMERIC(18, 6)
FROM raw.faostat_pesticides
WHERE LPAD(REGEXP_REPLACE(TRIM(source_record ->> 'Area Code (M49)'), '[^0-9]', '', 'g'), 3, '0') = '158'
  AND TRIM(source_record ->> 'Item Code') = '1357'
  AND TRIM(source_record ->> 'Element Code') IN ('5157', '5159')
  AND source_record ->> 'Value' ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND (source_record ->> 'Year')::INT >= 2016
ORDER BY (source_record ->> 'Year')::INT, TRIM(source_record ->> 'Item Code'), TRIM(source_record ->> 'Element Code'), raw_id DESC
ON CONFLICT (country_iso, year, item_code, element_code) DO NOTHING;

--Taiwan's pesticide numbers show up, did the border-check numbers stay clean, and did that Madagascar missing-flag mismatch drop to zero?
SELECT 'dead_routes_outside_warmup' AS check_name, COUNT(*) AS val
FROM analytics.mart_quarterly_risk m
WHERE m.split_role <> 'WARMUP'
  AND NOT EXISTS (
      SELECT 1
      FROM integrated.fact_trade_quarterly ft
      WHERE ft.origin_country_iso = m.origin_country_iso
        AND ft.hs2_code = m.hs2_code
        AND ft.year_quarter < m.year_quarter
        AND ft.import_qty_100kg > 0
  )
UNION ALL
SELECT 'weird_border_freqs', COUNT(*)
FROM analytics.mart_quarterly_risk
WHERE efsa_border_freq_pct_lag NOT IN (0, 5, 10, 20, 30, 50)
UNION ALL
SELECT 'efsa_flag_mismatch', COUNT(*)
FROM analytics.mart_quarterly_risk
WHERE efsa_is_missing <> CASE
    WHEN efsa_near_miss_rate_lag IS NULL AND efsa_non_compliant_rate_lag IS NULL THEN 1
    ELSE 0
END
UNION ALL
SELECT 'taiwan_rows_with_pesticide_data', COUNT(*)
FROM analytics.mart_quarterly_risk
WHERE origin_country_iso = 'TWN'
  AND faostat_is_missing = 0
UNION ALL
SELECT 'border_rejections_kept', COUNT(*)
FROM analytics.mart_quarterly_risk
WHERE rasff_border_rejections_lag4_sum > 0;

-- Count how many raw border-control rows loaded for each year.
SELECT
    report_year,
    COUNT(*) AS raw_rows
FROM raw.raw_efsa_border_controls
GROUP BY report_year
ORDER BY report_year;

-- Show the exact 2024 border-check text for Brazil, Turkey, and India.
SELECT
    report_year,
    "Country of origin" AS country,
    "Food name (code) in food classification under Reg. (EC) No. 396" AS food,
    "Frequency1 (%)" AS raw_freq
FROM raw.raw_efsa_border_controls
WHERE report_year = 2024
  AND (
      "Country of origin" ILIKE '%Brazil%'
      OR "Country of origin" ILIKE '%Tur%'
      OR "Country of origin" ILIKE '%India%'
  )
ORDER BY 2, 3;

-- Show all 2022 rows (to check empty %) plus 2024 Turkey (spelled Türkiye).
SELECT
    report_year,
    "Country of origin" AS country,
    "Food name (code) in food classification under Reg. (EC) No. 396" AS food,
    "Frequency1 (%)" AS raw_freq
FROM raw.raw_efsa_border_controls
WHERE report_year = 2022
   OR (report_year = 2024 AND "Country of origin" ILIKE '%T%rk%')
ORDER BY 1, 2, 3;
