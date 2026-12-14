-- =============================================================================
-- Staging Layer Schema Definition (Cleaned & Standardised Source Tables)
-- Purpose:
--   1. Create the 5 standardised staging tables (faostat_pesticides,
--      eurostat_monthly, efsa_exceedances, efsa_border_controls, and
--      rasff_alerts) with typed columns and composite primary keys.
--   2. Enforce referential integrity against canonical dimensions in the
--      'integrated' schema (dim_country, dim_commodity, dim_time, zenodo_crosswalk).
--   3. Assign table ownership to food_safety_user and ensure notification_type
--      is present on staging.rasff_alerts for border-rejection filtering.
-- =============================================================================

-- Drop legacy stg_* prototype tables and current staging tables for a clean rebuild
DROP TABLE IF EXISTS staging.stg_eurostat_trade CASCADE;
DROP TABLE IF EXISTS staging.stg_faostat_pesticides CASCADE;
DROP TABLE IF EXISTS staging.stg_efsa_border_controls CASCADE;
DROP TABLE IF EXISTS staging.stg_efsa_exceedances CASCADE;
DROP TABLE IF EXISTS staging.stg_rasff_alerts CASCADE;

DROP TABLE IF EXISTS staging.faostat_pesticides CASCADE;
DROP TABLE IF EXISTS staging.eurostat_monthly CASCADE;
DROP TABLE IF EXISTS staging.efsa_exceedances CASCADE;
DROP TABLE IF EXISTS staging.efsa_border_controls CASCADE;
DROP TABLE IF EXISTS staging.rasff_alerts CASCADE;

-- 1. staging.faostat_pesticides
-- Standardised annual pesticide application records for non-EU countries
-- (Item 1357: Total Pesticides; Elements 5157 = tonnes, 5159 = kg/ha).
CREATE TABLE staging.faostat_pesticides (
    country_iso         TEXT NOT NULL REFERENCES integrated.dim_country(origin_country_iso),
    year                INT NOT NULL,
    item_code           VARCHAR(20) NOT NULL,
    element_code        VARCHAR(20) NOT NULL,
    unit                VARCHAR(30),
    value               NUMERIC(18, 6) NOT NULL,
    PRIMARY KEY (country_iso, year, item_code, element_code)
);

-- 2. staging.eurostat_monthly
-- Monthly EU-27 import flows pivoted wide so mass (100 kg) and euro value
-- sit on one row per (partner_country_iso, hs4_code, year_month).
CREATE TABLE staging.eurostat_monthly (
    partner_country_iso TEXT NOT NULL REFERENCES integrated.dim_country(origin_country_iso),
    hs4_code            VARCHAR(4) NOT NULL REFERENCES integrated.dim_commodity(hs4_code),
    hs2_code            VARCHAR(2) NOT NULL,
    year_month          VARCHAR(7) NOT NULL,
    year_quarter        VARCHAR(7) NOT NULL REFERENCES integrated.dim_time(year_quarter),
    import_qty_100kg    NUMERIC(18, 4) NOT NULL DEFAULT 0,
    import_val_eur      NUMERIC(18, 4) NOT NULL DEFAULT 0,
    PRIMARY KEY (partner_country_iso, hs4_code, year_month)
);

-- 3. staging.efsa_exceedances
-- Standardised EFSA sample-level residue exceedances combining general
-- monitoring and import-control tables (+1,000,000 ID offset on import rows).
CREATE TABLE staging.efsa_exceedances (
    sample_record_id    BIGINT PRIMARY KEY,
    origin_country_iso  TEXT NOT NULL REFERENCES integrated.dim_country(origin_country_iso),
    matrix_code         VARCHAR(64) NOT NULL REFERENCES integrated.zenodo_crosswalk(matrix_code),
    report_year         INT NOT NULL,
    sampling_strategy   TEXT,
    above_mrl           INT NOT NULL DEFAULT 0,
    non_compliant       INT NOT NULL DEFAULT 0
);

-- 4. staging.efsa_border_controls
-- Standardised Regulation (EU) 2019/1793 border check frequencies (%) by
-- origin country, EFSA food matrix code, and report year.
CREATE TABLE staging.efsa_border_controls (
    origin_country_iso  TEXT NOT NULL REFERENCES integrated.dim_country(origin_country_iso),
    matrix_code         VARCHAR(64) NOT NULL REFERENCES integrated.zenodo_crosswalk(matrix_code),
    report_year         INT NOT NULL,
    frequency1_pct      NUMERIC(6, 2),
    PRIMARY KEY (origin_country_iso, matrix_code, report_year)
);

-- 5. staging.rasff_alerts
-- Deduplicated plant-food RASFF notifications (HS chapters 06-14) keyed by
-- string reference identifier, with canonical hazard class and pesticide flag.
CREATE TABLE staging.rasff_alerts (
    reference           VARCHAR(50) PRIMARY KEY,
    origin_country_iso  TEXT NOT NULL REFERENCES integrated.dim_country(origin_country_iso),
    hs4_code            VARCHAR(4) NOT NULL REFERENCES integrated.dim_commodity(hs4_code),
    hs2_code            VARCHAR(2) NOT NULL,
    year_quarter        VARCHAR(7) NOT NULL REFERENCES integrated.dim_time(year_quarter),
    hazard_group        VARCHAR(100) NOT NULL,
    is_pesticide_hazard BOOLEAN NOT NULL DEFAULT FALSE
);

-- Assign ownership of all staging tables to the pipeline application role
ALTER TABLE staging.faostat_pesticides OWNER TO food_safety_user;
ALTER TABLE staging.eurostat_monthly OWNER TO food_safety_user;
ALTER TABLE staging.efsa_exceedances OWNER TO food_safety_user;
ALTER TABLE staging.efsa_border_controls OWNER TO food_safety_user;
ALTER TABLE staging.rasff_alerts OWNER TO food_safety_user;

-- Add notification classification (e.g. 'border rejection notification') for downstream count metrics
ALTER TABLE staging.rasff_alerts ADD COLUMN IF NOT EXISTS notification_type VARCHAR(50);
