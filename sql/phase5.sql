-- =========================================================================
-- 1. integrated.fact_faostat_annual (Pivots kg/ha & tonnes + LOCF + 3yr growth)
-- =========================================================================
TRUNCATE TABLE integrated.fact_faostat_annual;

WITH pivoted_fao AS (
    SELECT
        country_iso,
        year,
        MAX(CASE WHEN element_code = '5159' THEN value END) AS raw_kg_ha,
        MAX(CASE WHEN element_code = '5157' THEN value END) AS raw_tonnes
    FROM staging.faostat_pesticides
    GROUP BY country_iso, year
),
country_years AS (
    SELECT DISTINCT p.country_iso, y.year
    FROM pivoted_fao p
    CROSS JOIN generate_series(2016, 2026) AS y(year)
),
joined_fao AS (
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
    CASE
        WHEN LAG(pesticide_kg_per_ha, 3) OVER (PARTITION BY country_iso ORDER BY year) > 0
        THEN ROUND(
            ((pesticide_kg_per_ha - LAG(pesticide_kg_per_ha, 3) OVER (PARTITION BY country_iso ORDER BY year))
             / LAG(pesticide_kg_per_ha, 3) OVER (PARTITION BY country_iso ORDER BY year)) * 100.0,
            4
        )
        ELSE NULL
    END AS pest_3yr_growth_pct,
    is_imputed
FROM locf_fao
WHERE year BETWEEN 2018 AND 2026;

-- =========================================================================
-- 2. integrated.fact_trade_quarterly (Active Route x Quarter Spine + 0 backfill)
-- =========================================================================
TRUNCATE TABLE integrated.fact_trade_quarterly;

WITH agg_trade AS (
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
    SELECT DISTINCT origin_country_iso, hs2_code
    FROM agg_trade
    WHERE qty_100kg > 0 OR val_eur > 0
)
INSERT INTO integrated.fact_trade_quarterly (
    origin_country_iso, hs2_code, year_quarter, import_qty_100kg, import_val_eur, is_active_route
)
SELECT
    ar.origin_country_iso,
    ar.hs2_code,
    dt.year_quarter,
    COALESCE(ROUND(at.qty_100kg, 2), 0.00) AS import_qty_100kg,
    COALESCE(ROUND(at.val_eur, 2), 0.00) AS import_val_eur,
    (COALESCE(at.qty_100kg, 0) > 0 OR COALESCE(at.val_eur, 0) > 0) AS is_active_route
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
SELECT
    COALESCE(ex.origin_country_iso, bc.origin_country_iso) AS origin_country_iso,
    COALESCE(ex.hs2_code, bc.hs2_code) AS hs2_code,
    COALESCE(ex.report_year, bc.report_year) AS report_year,
    COALESCE(ex.objective_samples, 0) AS objective_samples,
    ex.near_miss_rate,
    ex.non_compliant_rate,
    COALESCE(bc.max_border_freq_pct, 0.00) AS max_border_freq_pct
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
    COUNT(*) FILTER (WHERE is_pesticide_hazard = TRUE) AS pest_alert_count,
    COUNT(*) AS all_alert_count,
    0 AS border_rejection_count
FROM staging.rasff_alerts
GROUP BY origin_country_iso, hs2_code, year_quarter;

TRUNCATE TABLE analytics.mart_quarterly_risk CASCADE;

WITH base_spine AS (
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
    SELECT
        b.*,
        -- X1: RASFF Lags (t-1 and trailing 4 quarters t-1..t-4)
        COALESCE(LAG(b.pest_alert_count, 1) OVER w, 0) AS rasff_pest_alerts_lag1,
        COALESCE(SUM(b.pest_alert_count) OVER (PARTITION BY b.origin_country_iso, b.hs2_code ORDER BY b.year, b.quarter ROWS BETWEEN 4 PRECEDING AND 1 PRECEDING), 0) AS rasff_pest_alerts_lag4_sum,
        COALESCE(SUM(b.all_alert_count) OVER (PARTITION BY b.origin_country_iso, b.hs2_code ORDER BY b.year, b.quarter ROWS BETWEEN 4 PRECEDING AND 1 PRECEDING), 0) AS rasff_all_alerts_lag4_sum,
        COALESCE(SUM(b.border_rejection_count) OVER (PARTITION BY b.origin_country_iso, b.hs2_code ORDER BY b.year, b.quarter ROWS BETWEEN 4 PRECEDING AND 1 PRECEDING), 0) AS rasff_border_rejections_lag4_sum,

        -- X2: Eurostat Trade Lags & Surges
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
    CASE WHEN wf.pest_alert_count >= 1 THEN 1 ELSE 0 END AS target_pest_alert_flag,
    wf.pest_alert_count AS target_pest_alert_count,
    CASE WHEN wf.all_alert_count >= 1 THEN 1 ELSE 0 END AS target_all_alert_flag,
    wf.rasff_pest_alerts_lag1,
    wf.rasff_pest_alerts_lag4_sum,
    wf.rasff_all_alerts_lag4_sum,
    wf.rasff_border_rejections_lag4_sum,
    wf.trade_qty_lag1,
    CASE
        WHEN wf.trade_qty_lag2 > 0
        THEN ROUND(((wf.trade_qty_lag1 - wf.trade_qty_lag2) / wf.trade_qty_lag2) * 100.0, 4)
        ELSE NULL
    END AS trade_qoq_surge_pct,
    CASE
        WHEN wf.trade_qty_lag5 > 0
        THEN ROUND(((wf.trade_qty_lag1 - wf.trade_qty_lag5) / wf.trade_qty_lag5) * 100.0, 4)
        ELSE NULL
    END AS trade_yoy_surge_pct,
    -- 100kg units / 10 = tonnes -> / 10000 = 1,000 tonnes
    CASE
        WHEN (wf.trade_qty_lag4_sum / 10000.0) > 0
        THEN ROUND(wf.rasff_pest_alerts_lag4_sum / (wf.trade_qty_lag4_sum / 10000.0), 6)
        ELSE 0.000000
    END AS alerts_per_1000t_lag4,

    -- X3: EFSA Structural (latest report_year <= wf.year - 1)
    efsa_lag.near_miss_rate AS efsa_near_miss_rate_lag,
    efsa_lag.non_compliant_rate AS efsa_non_compliant_rate_lag,
    COALESCE(efsa_lag.max_border_freq_pct, 0.00) AS efsa_border_freq_pct_lag,
    CASE WHEN efsa_lag.report_year IS NULL THEN 1 ELSE 0 END AS efsa_is_missing,

    -- X4: FAOSTAT Upstream (latest year <= wf.year - 1)
    fao_lag.pesticide_kg_per_ha AS faostat_pest_kg_per_ha_lag,
    fao_lag.pesticide_total_tonnes AS faostat_pest_tonnes_lag,
    fao_lag.pest_3yr_growth_pct AS faostat_pest_3yr_growth_pct,
    CASE WHEN fao_lag.year IS NULL THEN 1 ELSE 0 END AS faostat_is_missing
FROM windowed_features wf
LEFT JOIN LATERAL (
    SELECT report_year, near_miss_rate, non_compliant_rate, max_border_freq_pct
    FROM integrated.fact_efsa_annual fe
    WHERE fe.origin_country_iso = wf.origin_country_iso
      AND fe.hs2_code = wf.hs2_code
      AND fe.report_year <= wf.year - 1
    ORDER BY fe.report_year DESC
    LIMIT 1
) efsa_lag ON TRUE
LEFT JOIN LATERAL (
    SELECT year, pesticide_kg_per_ha, pesticide_total_tonnes, pest_3yr_growth_pct
    FROM integrated.fact_faostat_annual ff
    WHERE ff.country_iso = wf.origin_country_iso
      AND ff.year <= wf.year - 1
    ORDER BY ff.year DESC
    LIMIT 1
) fao_lag ON TRUE;

-- Phase 5 Verification Query
SELECT
    split_role,
    COUNT(*) AS total_rows,
    SUM(target_pest_alert_flag) AS positive_routes,
    ROUND(AVG(target_pest_alert_flag) * 100, 2) AS positive_rate_pct,
    SUM(target_pest_alert_count) AS total_pest_alerts
FROM analytics.mart_quarterly_risk
GROUP BY split_role
ORDER BY MIN(year);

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

-- 1. Refresh integrated.fact_alerts_quarterly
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

-- 2. Re-run analytics.mart_quarterly_risk
TRUNCATE TABLE analytics.mart_quarterly_risk CASCADE;

WITH base_spine AS (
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
    CASE WHEN wf.trade_qty_lag2 > 0 THEN ROUND(((wf.trade_qty_lag1 - wf.trade_qty_lag2) / wf.trade_qty_lag2) * 100.0, 4) ELSE NULL END,
    CASE WHEN wf.trade_qty_lag5 > 0 THEN ROUND(((wf.trade_qty_lag1 - wf.trade_qty_lag5) / wf.trade_qty_lag5) * 100.0, 4) ELSE NULL END,
    CASE WHEN (wf.trade_qty_lag4_sum / 10000.0) > 0 THEN ROUND(wf.rasff_pest_alerts_lag4_sum / (wf.trade_qty_lag4_sum / 10000.0), 6) ELSE 0.000000 END,
    efsa_lag.near_miss_rate,
    efsa_lag.non_compliant_rate,
    COALESCE(efsa_lag.max_border_freq_pct, 0.00),
    CASE WHEN efsa_lag.report_year IS NULL THEN 1 ELSE 0 END,
    fao_lag.pesticide_kg_per_ha,
    fao_lag.pesticide_total_tonnes,
    fao_lag.pest_3yr_growth_pct,
    CASE WHEN fao_lag.year IS NULL THEN 1 ELSE 0 END
FROM windowed_features wf
LEFT JOIN LATERAL (
    SELECT report_year, near_miss_rate, non_compliant_rate, max_border_freq_pct
    FROM integrated.fact_efsa_annual fe
    WHERE fe.origin_country_iso = wf.origin_country_iso
      AND fe.hs2_code = wf.hs2_code
      AND fe.report_year <= wf.year - 1
    ORDER BY fe.report_year DESC
    LIMIT 1
) efsa_lag ON TRUE
LEFT JOIN LATERAL (
    SELECT year, pesticide_kg_per_ha, pesticide_total_tonnes, pest_3yr_growth_pct
    FROM integrated.fact_faostat_annual ff
    WHERE ff.country_iso = wf.origin_country_iso
      AND ff.year <= wf.year - 1
    ORDER BY ff.year DESC
    LIMIT 1
) fao_lag ON TRUE;

-- 3. Verify non-zero total_border_rej_lag4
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

