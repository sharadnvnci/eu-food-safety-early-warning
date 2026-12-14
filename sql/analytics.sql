-- =============================================================================
-- Analytics Layer Schema Definition, Warehouse Row Audit & Active-Route Filter
-- Purpose:
--   1. Create the analytics schema tables (mart_quarterly_risk, model_risk_scores,
--      and backtest_evaluation) for downstream ML modelling and scoring.
--   2. Run a cross-layer row-count reconciliation across all 5 warehouse layers.
--   3. Remove inactive ("dead") trade routes with zero trailing 4-quarter import
--      volume (6,488 rows) and verify positive target rates across split roles.
-- =============================================================================

-- Drop dependent analytics tables first to allow a clean schema rebuild
DROP TABLE IF EXISTS analytics.backtest_evaluation CASCADE;
DROP TABLE IF EXISTS analytics.model_risk_scores CASCADE;
DROP TABLE IF EXISTS analytics.mart_quarterly_risk CASCADE;

-- 1. analytics.mart_quarterly_risk
-- Modelling feature mart at the (origin_country_iso, hs2_code, year_quarter) grain.
-- Combines binary/count alert targets with strictly lagged RASFF, Eurostat, EFSA,
-- and FAOSTAT predictors (using missingness flags where annual coverage is absent).
CREATE TABLE analytics.mart_quarterly_risk (
    origin_country_iso               TEXT NOT NULL REFERENCES integrated.dim_country(origin_country_iso),
    hs2_code                         VARCHAR(2) NOT NULL,
    year_quarter                     VARCHAR(7) NOT NULL REFERENCES integrated.dim_time(year_quarter),
    year                             INT NOT NULL,
    quarter                          INT NOT NULL,
    split_role                       VARCHAR(10) NOT NULL, -- WARMUP (2020), TRAIN (2021-2023), VALIDATION (2024), TEST (2025)
    target_pest_alert_flag           INT NOT NULL, -- Primary binary target: >= 1 pesticide alert in quarter t
    target_pest_alert_count          INT NOT NULL, -- Total pesticide alerts in quarter t
    target_all_alert_flag            INT NOT NULL, -- Secondary target: >= 1 alert of any hazard class in quarter t
    rasff_pest_alerts_lag1           INT NOT NULL DEFAULT 0,
    rasff_pest_alerts_lag4_sum       INT NOT NULL DEFAULT 0,
    rasff_all_alerts_lag4_sum        INT NOT NULL DEFAULT 0,
    rasff_border_rejections_lag4_sum INT NOT NULL DEFAULT 0,
    trade_qty_lag1                   NUMERIC(18, 2) NOT NULL DEFAULT 0.00,
    trade_qoq_surge_pct              NUMERIC(12, 4),
    trade_yoy_surge_pct              NUMERIC(12, 4),
    alerts_per_1000t_lag4            NUMERIC(12, 6) NOT NULL DEFAULT 0.000000,
    efsa_near_miss_rate_lag          NUMERIC(8, 4),
    efsa_non_compliant_rate_lag      NUMERIC(8, 4),
    efsa_border_freq_pct_lag         NUMERIC(5, 2) NOT NULL DEFAULT 0.00,
    efsa_is_missing                  INT NOT NULL DEFAULT 1, -- 1 when no prior-year EFSA samples exist for route
    faostat_pest_kg_per_ha_lag       NUMERIC(18, 4),
    faostat_pest_tonnes_lag          NUMERIC(18, 4),
    faostat_pest_3yr_growth_pct      NUMERIC(12, 4),
    faostat_is_missing               INT NOT NULL DEFAULT 1, -- 1 when no prior-year FAOSTAT records exist for country
    PRIMARY KEY (origin_country_iso, hs2_code, year_quarter)
);

-- 2. analytics.model_risk_scores
-- Stores out-of-sample predicted probabilities, quarterly rankings, risk tiers
-- (High / Medium / Low), and top SHAP feature attributions per model version.
CREATE TABLE analytics.model_risk_scores (
    model_version       VARCHAR(40) NOT NULL,
    origin_country_iso  TEXT NOT NULL,
    hs2_code            VARCHAR(2) NOT NULL,
    year_quarter        VARCHAR(7) NOT NULL,
    risk_probability    NUMERIC(8, 6) NOT NULL,
    quarterly_rank      INT NOT NULL,
    risk_tier           VARCHAR(10) NOT NULL,
    shap_top_drivers    JSONB,
    PRIMARY KEY (model_version, origin_country_iso, hs2_code, year_quarter),
    FOREIGN KEY (origin_country_iso, hs2_code, year_quarter)
        REFERENCES analytics.mart_quarterly_risk (origin_country_iso, hs2_code, year_quarter)
);

-- 3. analytics.backtest_evaluation
-- Stores rolling-origin validation and test evaluation metrics at top-K% inspection
-- capacity thresholds (recall@K, alert volume capture@K, lift, and High-tier alert rate).
CREATE TABLE analytics.backtest_evaluation (
    model_version               VARCHAR(40) NOT NULL,
    backtest_quarter            VARCHAR(10) NOT NULL,
    top_k_pct                   NUMERIC(4, 1) NOT NULL,
    route_recall_at_k           NUMERIC(6, 4) NOT NULL,
    alert_volume_capture_at_k   NUMERIC(6, 4) NOT NULL,
    lift_over_baseline          NUMERIC(6, 2) NOT NULL,
    high_tier_alert_rate        NUMERIC(6, 4) NOT NULL,
    PRIMARY KEY (model_version, backtest_quarter, top_k_pct)
);

-- Assign table ownership to the application pipeline role
ALTER TABLE analytics.mart_quarterly_risk OWNER TO food_safety_user;
ALTER TABLE analytics.model_risk_scores OWNER TO food_safety_user;
ALTER TABLE analytics.backtest_evaluation OWNER TO food_safety_user;

-- =============================================================================
-- Cross-Layer Warehouse Reconciliation Audit
-- Verifies expected record counts across Raw, Integrated Dimensions, Staging,
-- Integrated Facts, and Analytics layers in a single unified summary view.
-- =============================================================================
SELECT '1_raw' AS layer, 'raw.ingestion_log' AS table_name, COUNT(*) AS row_count FROM raw.ingestion_log
UNION ALL SELECT '1_raw', 'raw.dim_country', COUNT(*) FROM raw.dim_country
UNION ALL SELECT '1_raw', 'raw.dim_country_alias', COUNT(*) FROM raw.dim_country_alias
UNION ALL SELECT '1_raw', 'raw.eurostat_trade', COUNT(*) FROM raw.eurostat_trade
UNION ALL SELECT '1_raw', 'raw.faostat_pesticides', COUNT(*) FROM raw.faostat_pesticides
UNION ALL SELECT '1_raw', 'raw.raw_efsa_border_controls', COUNT(*) FROM raw.raw_efsa_border_controls
UNION ALL SELECT '1_raw', 'raw.raw_efsa_general_exceedances', COUNT(*) FROM raw.raw_efsa_general_exceedances
UNION ALL SELECT '1_raw', 'raw.raw_efsa_import_exceedances', COUNT(*) FROM raw.raw_efsa_import_exceedances

UNION ALL SELECT '2_integrated_dim', 'integrated.dim_country', COUNT(*) FROM integrated.dim_country
UNION ALL SELECT '2_integrated_dim', 'integrated.dim_country_alias', COUNT(*) FROM integrated.dim_country_alias
UNION ALL SELECT '2_integrated_dim', 'integrated.dim_time', COUNT(*) FROM integrated.dim_time
UNION ALL SELECT '2_integrated_dim', 'integrated.dim_commodity', COUNT(*) FROM integrated.dim_commodity
UNION ALL SELECT '2_integrated_dim', 'integrated.zenodo_crosswalk', COUNT(*) FROM integrated.zenodo_crosswalk

UNION ALL SELECT '3_staging', 'staging.faostat_pesticides', COUNT(*) FROM staging.faostat_pesticides
UNION ALL SELECT '3_staging', 'staging.eurostat_monthly', COUNT(*) FROM staging.eurostat_monthly
UNION ALL SELECT '3_staging', 'staging.efsa_exceedances', COUNT(*) FROM staging.efsa_exceedances
UNION ALL SELECT '3_staging', 'staging.efsa_border_controls', COUNT(*) FROM staging.efsa_border_controls
UNION ALL SELECT '3_staging', 'staging.rasff_alerts', COUNT(*) FROM staging.rasff_alerts

UNION ALL SELECT '4_integrated_fact', 'integrated.fact_faostat_annual', COUNT(*) FROM integrated.fact_faostat_annual
UNION ALL SELECT '4_integrated_fact', 'integrated.fact_trade_quarterly', COUNT(*) FROM integrated.fact_trade_quarterly
UNION ALL SELECT '4_integrated_fact', 'integrated.fact_efsa_annual', COUNT(*) FROM integrated.fact_efsa_annual
UNION ALL SELECT '4_integrated_fact', 'integrated.fact_alerts_quarterly', COUNT(*) FROM integrated.fact_alerts_quarterly

UNION ALL SELECT '5_analytics', 'analytics.mart_quarterly_risk', COUNT(*) FROM analytics.mart_quarterly_risk
UNION ALL SELECT '5_analytics', 'analytics.model_risk_scores', COUNT(*) FROM analytics.model_risk_scores
UNION ALL SELECT '5_analytics', 'analytics.backtest_evaluation', COUNT(*) FROM analytics.backtest_evaluation
ORDER BY layer, table_name;

-- =============================================================================
-- Active-Route Filtering ("Dead" Trade Routes Removal)
-- Excludes 6,488 non-warmup route-quarters where cumulative EU import volume
-- over the preceding 4 quarters (t-4 to t-1) is zero, preventing inactive
-- country-commodity pairs from artificially inflating negative class counts.
-- =============================================================================
WITH trailing_trade AS (
    SELECT
        origin_country_iso,
        hs2_code,
        year_quarter,
        COALESCE(
            SUM(import_qty_100kg) OVER (
                PARTITION BY origin_country_iso, hs2_code
                ORDER BY year_quarter
                ROWS BETWEEN 4 PRECEDING AND 1 PRECEDING
            ),
            0
        ) AS trade_qty_lag4_sum
    FROM integrated.fact_trade_quarterly
)
DELETE FROM analytics.mart_quarterly_risk m
USING trailing_trade tt
WHERE m.origin_country_iso = tt.origin_country_iso
  AND m.hs2_code = tt.hs2_code
  AND m.year_quarter = tt.year_quarter
  AND m.split_role <> 'WARMUP'
  AND tt.trade_qty_lag4_sum <= 0;

-- Verify final active route counts, positive alert counts, and prevalence rates by split role
SELECT
    split_role,
    COUNT(*) AS total_rows,
    COUNT(DISTINCT (origin_country_iso, hs2_code)) AS active_routes,
    SUM(target_pest_alert_flag) AS positive_routes,
    ROUND(AVG(target_pest_alert_flag) * 100, 2) AS positive_rate_pct
FROM analytics.mart_quarterly_risk
GROUP BY split_role
ORDER BY MIN(year);
