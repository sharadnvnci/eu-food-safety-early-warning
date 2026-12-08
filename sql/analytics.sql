DROP TABLE IF EXISTS analytics.backtest_evaluation CASCADE;
DROP TABLE IF EXISTS analytics.model_risk_scores CASCADE;
DROP TABLE IF EXISTS analytics.mart_quarterly_risk CASCADE;

-- 1. analytics.mart_quarterly_risk
CREATE TABLE analytics.mart_quarterly_risk (
    origin_country_iso               TEXT NOT NULL REFERENCES integrated.dim_country(origin_country_iso),
    hs2_code                         VARCHAR(2) NOT NULL,
    year_quarter                     VARCHAR(7) NOT NULL REFERENCES integrated.dim_time(year_quarter),
    year                             INT NOT NULL,
    quarter                          INT NOT NULL,
    split_role                       VARCHAR(10) NOT NULL,
    target_pest_alert_flag           INT NOT NULL,
    target_pest_alert_count          INT NOT NULL,
    target_all_alert_flag            INT NOT NULL,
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
    efsa_is_missing                  INT NOT NULL DEFAULT 1,
    faostat_pest_kg_per_ha_lag       NUMERIC(18, 4),
    faostat_pest_tonnes_lag          NUMERIC(18, 4),
    faostat_pest_3yr_growth_pct      NUMERIC(12, 4),
    faostat_is_missing               INT NOT NULL DEFAULT 1,
    PRIMARY KEY (origin_country_iso, hs2_code, year_quarter)
);

-- 2. analytics.model_risk_scores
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

-- Ownership
ALTER TABLE analytics.mart_quarterly_risk OWNER TO food_safety_user;
ALTER TABLE analytics.model_risk_scores OWNER TO food_safety_user;
ALTER TABLE analytics.backtest_evaluation OWNER TO food_safety_user;
