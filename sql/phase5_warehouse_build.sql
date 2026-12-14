-- =============================================================================
-- Warehouse Fact Population & Analytics Feature Mart Build
-- Purpose:
--   1. Populate the 4 conformed fact tables in the 'integrated' schema
--      (fact_faostat_annual, fact_trade_quarterly, fact_efsa_annual, and
--      fact_alerts_quarterly) from standardised 'staging' tables.
--   2. Build analytics.mart_quarterly_risk at the (origin_country_iso, hs2_code,
--      year_quarter) grain with strictly lagged predictors to prevent leakage.
--   3. Verify split-role row counts, positive target prevalence, and lagged
--      border rejection totals across WARMUP, TRAIN, VAL, and BACKTEST splits.
-- =============================================================================

-- =========================================================================
-- 1. integrated.fact_faostat_annual (Pivots kg/ha & tonnes + LOCF + 3yr growth)
-- =========================================================================
TRUNCATE TABLE integrated.fact_faostat_annual;

WITH pivoted_fao AS (
    -- Pivot FAOSTAT elements 5159 (kg/ha) and 5157 (tonnes) onto one country-year row
    SELECT
        country_iso,
        year,
        MAX(CASE WHEN element_code = '5159' THEN value END) AS raw_kg_ha,
        MAX(CASE WHEN element_code = '5157' THEN value END) AS raw_tonnes
    FROM staging.faostat_pesticides
    GROUP BY country_iso, year
),
country_years AS (
    -- Build a dense 2016-2026 spine per country so trailing reporting gaps can be carried forward
    SELECT DISTINCT p.country_iso, y.year
    FROM pivoted_fao p
    CROSS JOIN generate_series(2016, 2026) AS y(year)
),
joined_fao AS (
    -- Assign running observation group counters to enable Last Observation Carried Forward (LOCF)
    SELECT
        cy.country_iso,
        cy.year,
        pf.raw_kg_ha,
        pf.raw_tonnes,
        COUNT(pf.raw_kg_ha) OVER (PARTITION BY cy.country_iso ORDER BY cy.year) AS grp_kg,
        COUNT(pf.raw_tonnes) OVER (PARTITION BY cy.country_iso ORDER BY cy.year) AS grp_tonnes
    FROM country_years cy
    LEFT JOIN pivoted_fao pf
        ON pf.country_iso = cy.country_iso AND pf.year = cy.year
),
locf_fao AS (
    -- Carry forward the most recent reported value within each partition and flag imputed rows
    SELECT
        country_iso,
        year,
        FIRST_VALUE(raw_kg_ha) OVER (PARTITION BY country_iso, grp_kg ORDER BY year) AS pesticide_kg_per_ha,
        FIRST_VALUE(raw_tonnes) OVER (PARTITION BY country_iso, grp_tonnes ORDER BY year) AS pesticide_total_tonnes,
        (raw_kg_ha IS NULL AND grp_kg > 0) AS is_imputed
    FROM joined_fao
    WHERE grp_kg > 0 OR grp_tonnes > 0
)
INSERT INTO integrated.fact_faostat_annual (
    country_iso, year, pesticide_kg_per_ha, pesticide_total_tonnes, pest_3yr_growth_pct, is_imputed
)
SELECT
    country_iso,
    year,
    ROUND(pesticide_kg_per_ha, 4),
    ROUND(pesticide_total_tonnes, 4),
    -- Compute 3-year percentage change in pesticide application intensity (kg/ha)
    CASE
        WHEN LAG(pesticide_kg_per_ha, 3) OVER (PARTITION BY country_iso ORDER BY year) > 0
        THEN ROUND(
            ((pesticide_kg_per_ha - LAG(pesticide_kg_per_ha, 3) OVER (PARTITION BY country_iso ORDER BY year))
             / LAG(pesticide_kg_per_ha, 3) OVER (PARTITION BY country_iso ORDER BY year)) * 100.0,
            4
        )
        ELSE NULL
    END,
    is_imputed
FROM locf_fao
WHERE year BETWEEN 2018 AND 2026;


-- =========================================================================
-- 2. integrated.fact_trade_quarterly (Active Route x Quarter Spine + 0 backfill)
-- =========================================================================
TRUNCATE TABLE integrated.fact_trade_quarterly;

WITH agg_trade AS (
    -- Roll up monthly Eurostat trade flows to the 2-digit HS chapter and calendar quarter
    SELECT
        partner_country_iso AS origin_country_iso,
        hs2_code,
        year_quarter,
        SUM(import_qty_100kg) AS qty_100kg,
        SUM(import_val_eur) AS val_eur
    FROM staging.eurostat_monthly
    GROUP BY partner_country_iso, hs2_code, year_quarter
),
active_routes AS (
    -- Identify all (origin_country_iso, hs2_code) pairs with at least one positive EU import flow
    SELECT DISTINCT origin_country_iso, hs2_code
    FROM agg_trade
    WHERE qty_100kg > 0 OR val_eur > 0
)
INSERT INTO integrated.fact_trade_quarterly (
    origin_country_iso, hs2_code, year_quarter, import_qty_100kg, import_val_eur, is_active_route
)
-- Cross-join active routes with all 24 quarters (2020-Q1..2025-Q4), backfilling off-season quarters with 0
SELECT
    ar.origin_country_iso,
    ar.hs2_code,
    dt.year_quarter,
    COALESCE(ROUND(at.qty_100kg, 2), 0.00),
    COALESCE(ROUND(at.val_eur, 2), 0.00),
    (COALESCE(at.qty_100kg, 0) > 0 OR COALESCE(at.val_eur, 0) > 0)
FROM active_routes ar
CROSS JOIN integrated.dim_time dt
LEFT JOIN agg_trade at
    ON at.origin_country_iso = ar.origin_country_iso
   AND at.hs2_code = ar.hs2_code
   AND at.year_quarter = dt.year_quarter
WHERE dt.year BETWEEN 2020 AND 2025;

-- =========================================================================
-- 3. integrated.fact_efsa_annual (MRL rates + Border Control Frequency %)
-- =========================================================================
TRUNCATE TABLE integrated.fact_efsa_annual;

WITH efsa_exc_agg AS (
    -- Aggregate EFSA sample counts, near-miss rates, and legal non-compliance rates by HS-2 chapter
    SELECT
        e.origin_country_iso,
        zc.hs2_code,
        e.report_year,
        COUNT(*) AS objective_samples,
        ROUND(AVG(CASE WHEN e.above_mrl = 1 AND e.non_compliant = 0 THEN 1.0 ELSE 0.0 END), 4) AS near_miss_rate,
        ROUND(AVG(CASE WHEN e.non_compliant = 1 THEN 1.0 ELSE 0.0 END), 4) AS non_compliant_rate
    FROM staging.efsa_exceedances e
    JOIN integrated.zenodo_crosswalk zc ON zc.matrix_code = e.matrix_code
    GROUP BY e.origin_country_iso, zc.hs2_code, e.report_year
),
efsa_bc_agg AS (
    -- Extract the maximum Reg. (EU) 2019/1793 border check frequency (%) per route and year
    SELECT
        bc.origin_country_iso,
        zc.hs2_code,
        bc.report_year,
        MAX(bc.frequency1_pct) AS max_border_freq_pct
    FROM staging.efsa_border_controls bc
    JOIN integrated.zenodo_crosswalk zc ON zc.matrix_code = bc.matrix_code
    GROUP BY bc.origin_country_iso, zc.hs2_code, bc.report_year
)
INSERT INTO integrated.fact_efsa_annual (
    origin_country_iso, hs2_code, report_year, objective_samples, near_miss_rate, non_compliant_rate, max_border_freq_pct
)
-- Full outer join ensures routes with border controls but zero exceeded samples (and vice versa) are retained
SELECT
    COALESCE(ex.origin_country_iso, bc.origin_country_iso),
    COALESCE(ex.hs2_code, bc.hs2_code),
    COALESCE(ex.report_year, bc.report_year),
    COALESCE(ex.objective_samples, 0),
    ex.near_miss_rate,
    ex.non_compliant_rate,
    COALESCE(bc.max_border_freq_pct, 0.00)
FROM efsa_exc_agg ex
FULL OUTER JOIN efsa_bc_agg bc
    ON ex.origin_country_iso = bc.origin_country_iso
   AND ex.hs2_code = bc.hs2_code
   AND ex.report_year = bc.report_year;

-- =========================================================================
-- 4. integrated.fact_alerts_quarterly (Quarterly RASFF Alert Counts)
-- =========================================================================
TRUNCATE TABLE integrated.fact_alerts_quarterly;

INSERT INTO integrated.fact_alerts_quarterly (
    origin_country_iso, hs2_code, year_quarter, pest_alert_count, all_alert_count, border_rejection_count
)
SELECT
    origin_country_iso,
    hs2_code,
    year_quarter,
    COUNT(*) FILTER (WHERE is_pesticide_hazard = TRUE),
    COUNT(*),
    COUNT(*) FILTER (WHERE notification_type ILIKE '%border rejection%')
FROM staging.rasff_alerts
GROUP BY origin_country_iso, hs2_code, year_quarter;

-- =========================================================================
-- 5. analytics.mart_quarterly_risk (Lagged Multi-Source Modelling Panel)
-- =========================================================================
TRUNCATE TABLE analytics.mart_quarterly_risk CASCADE;

WITH base_spine AS (
    -- Join quarterly trade spine with contemporaneous RASFF alert counts and assign temporal split roles
    SELECT
        ft.origin_country_iso,
        ft.hs2_code,
        ft.year_quarter,
        dt.year,
        dt.quarter,
        CASE
            WHEN dt.year = 2020 THEN 'WARMUP'
            WHEN dt.year BETWEEN 2021 AND 2023 THEN 'TRAIN'
            WHEN dt.year = 2024 THEN 'VAL'
            WHEN dt.year >= 2025 THEN 'BACKTEST'
        END AS split_role,
        ft.import_qty_100kg,
        COALESCE(fa.pest_alert_count, 0) AS pest_alert_count,
        COALESCE(fa.all_alert_count, 0) AS all_alert_count,
        COALESCE(fa.border_rejection_count, 0) AS border_rejection_count
    FROM integrated.fact_trade_quarterly ft
    JOIN integrated.dim_time dt ON dt.year_quarter = ft.year_quarter
    LEFT JOIN integrated.fact_alerts_quarterly fa
        ON fa.origin_country_iso = ft.origin_country_iso
       AND fa.hs2_code = ft.hs2_code
       AND fa.year_quarter = ft.year_quarter
),
windowed_features AS (
    -- Compute strictly lagged quarterly RASFF and trade features (t-1 and rolling t-4..t-1 windows)
    SELECT
        b.*,
        COALESCE(LAG(b.pest_alert_count, 1) OVER w, 0) AS rasff_pest_alerts_lag1,
        COALESCE(SUM(b.pest_alert_count) OVER (PARTITION BY b.origin_country_iso, b.hs2_code ORDER BY b.year, b.quarter ROWS BETWEEN 4 PRECEDING AND 1 PRECEDING), 0) AS rasff_pest_alerts_lag4_sum,
        COALESCE(SUM(b.all_alert_count) OVER (PARTITION BY b.origin_country_iso, b.hs2_code ORDER BY b.year, b.quarter ROWS BETWEEN 4 PRECEDING AND 1 PRECEDING), 0) AS rasff_all_alerts_lag4_sum,
        COALESCE(SUM(b.border_rejection_count) OVER (PARTITION BY b.origin_country_iso, b.hs2_code ORDER BY b.year, b.quarter ROWS BETWEEN 4 PRECEDING AND 1 PRECEDING), 0) AS rasff_border_rejections_lag4_sum,
        COALESCE(LAG(b.import_qty_100kg, 1) OVER w, 0.00) AS trade_qty_lag1,
        LAG(b.import_qty_100kg, 2) OVER w AS trade_qty_lag2,
        LAG(b.import_qty_100kg, 5) OVER w AS trade_qty_lag5,
        COALESCE(SUM(b.import_qty_100kg) OVER (PARTITION BY b.origin_country_iso, b.hs2_code ORDER BY b.year, b.quarter ROWS BETWEEN 4 PRECEDING AND 1 PRECEDING), 0.00) AS trade_qty_lag4_sum
    FROM base_spine b
    WINDOW w AS (PARTITION BY b.origin_country_iso, b.hs2_code ORDER BY b.year, b.quarter)
)
INSERT INTO analytics.mart_quarterly_risk (
    origin_country_iso, hs2_code, year_quarter, year, quarter, split_role,
    target_pest_alert_flag, target_pest_alert_count, target_all_alert_flag,
    rasff_pest_alerts_lag1, rasff_pest_alerts_lag4_sum, rasff_all_alerts_lag4_sum, rasff_border_rejections_lag4_sum,
    trade_qty_lag1, trade_qoq_surge_pct, trade_yoy_surge_pct, alerts_per_1000t_lag4,
    efsa_near_miss_rate_lag, efsa_non_compliant_rate_lag, efsa_border_freq_pct_lag, efsa_is_missing,
    faostat_pest_kg_per_ha_lag, faostat_pest_tonnes_lag, faostat_pest_3yr_growth_pct, faostat_is_missing
)
SELECT
    wf.origin_country_iso,
    wf.hs2_code,
    wf.year_quarter,
    wf.year,
    wf.quarter,
    wf.split_role,
    CASE WHEN wf.pest_alert_count >= 1 THEN 1 ELSE 0 END,
    wf.pest_alert_count,
    CASE WHEN wf.all_alert_count >= 1 THEN 1 ELSE 0 END,
    wf.rasff_pest_alerts_lag1,
    wf.rasff_pest_alerts_lag4_sum,
    wf.rasff_all_alerts_lag4_sum,
    wf.rasff_border_rejections_lag4_sum,
    wf.trade_qty_lag1,
    -- Quarter-over-quarter (t-1 vs t-2) and year-over-year (t-1 vs t-5) import volume surge (%)
    CASE WHEN wf.trade_qty_lag2 > 0 THEN ROUND(((wf.trade_qty_lag1 - wf.trade_qty_lag2) / wf.trade_qty_lag2) * 100.0, 4) ELSE NULL END,
    CASE WHEN wf.trade_qty_lag5 > 0 THEN ROUND(((wf.trade_qty_lag1 - wf.trade_qty_lag5) / wf.trade_qty_lag5) * 100.0, 4) ELSE NULL END,
    -- Volume-normalised alert rate: trailing 4-quarter pesticide alerts per 1,000 tonnes
    CASE WHEN (wf.trade_qty_lag4_sum / 10000.0) > 0 THEN ROUND(wf.rasff_pest_alerts_lag4_sum / (wf.trade_qty_lag4_sum / 10000.0), 6) ELSE 0.000000 END,
    efsa_lag.near_miss_rate,
    efsa_lag.non_compliant_rate,
    COALESCE(efsa_lag.max_border_freq_pct, 0.00),
    CASE WHEN efsa_lag.near_miss_rate IS NULL AND efsa_lag.non_compliant_rate IS NULL THEN 1 ELSE 0 END,
    fao_lag.pesticide_kg_per_ha,
    fao_lag.pesticide_total_tonnes,
    fao_lag.pest_3yr_growth_pct,
    CASE WHEN fao_lag.pesticide_kg_per_ha IS NULL AND fao_lag.pesticide_total_tonnes IS NULL THEN 1 ELSE 0 END
FROM windowed_features wf
-- Strictly lag annual EFSA metrics to prior completed report years (report_year <= year - 1)
LEFT JOIN LATERAL (
    SELECT near_miss_rate, non_compliant_rate, max_border_freq_pct
    FROM integrated.fact_efsa_annual fe
    WHERE fe.origin_country_iso = wf.origin_country_iso
      AND fe.hs2_code = wf.hs2_code
      AND fe.report_year <= wf.year - 1
    ORDER BY fe.report_year DESC
    LIMIT 1
) efsa_lag ON TRUE
-- Strictly lag annual FAOSTAT metrics to prior completed years (year <= year - 1)
LEFT JOIN LATERAL (
    SELECT pesticide_kg_per_ha, pesticide_total_tonnes, pest_3yr_growth_pct
    FROM integrated.fact_faostat_annual ff
    WHERE ff.country_iso = wf.origin_country_iso
      AND ff.year <= wf.year - 1
    ORDER BY ff.year DESC
    LIMIT 1
) fao_lag ON TRUE
-- Retain 2020 warmup rows plus active modelling routes with positive trailing 4-quarter trade
WHERE wf.split_role = 'WARMUP' OR wf.trade_qty_lag4_sum > 0;

-- =========================================================================
-- 6. Verification & Border-Rejection Refresh Checks
-- =========================================================================

-- Initial split-role summary audit
SELECT
    split_role,
    COUNT(*) AS total_rows,
    SUM(target_pest_alert_flag) AS positive_routes,
    ROUND(AVG(target_pest_alert_flag) * 100, 2) AS positive_rate_pct,
    SUM(target_pest_alert_count) AS total_pest_alerts
FROM analytics.mart_quarterly_risk
GROUP BY split_role
ORDER BY MIN(year);

-- Standalone refresh of integrated.fact_alerts_quarterly (verifying border_rejection_count)
TRUNCATE TABLE integrated.fact_alerts_quarterly;

INSERT INTO integrated.fact_alerts_quarterly (
    origin_country_iso, hs2_code, year_quarter, pest_alert_count, all_alert_count, border_rejection_count
)
SELECT
    origin_country_iso,
    hs2_code,
    year_quarter,
    COUNT(*) FILTER (WHERE is_pesticide_hazard = TRUE) AS pest_alert_count,
    COUNT(*) AS all_alert_count,
    COUNT(*) FILTER (WHERE notification_type ILIKE '%border rejection%') AS border_rejection_count
FROM staging.rasff_alerts
GROUP BY origin_country_iso, hs2_code, year_quarter;

-- Final split-role summary including trailing 4-quarter border rejections
SELECT
    split_role,
    COUNT(*) AS total_rows,
    SUM(target_pest_alert_flag) AS positive_routes,
    ROUND(AVG(target_pest_alert_flag) * 100, 2) AS positive_rate_pct,
    SUM(target_pest_alert_count) AS total_pest_alerts,
    SUM(rasff_border_rejections_lag4_sum) AS total_border_rej_lag4
FROM analytics.mart_quarterly_risk
GROUP BY split_role
ORDER BY MIN(year);

