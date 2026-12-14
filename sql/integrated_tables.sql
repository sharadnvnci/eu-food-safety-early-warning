-- =============================================================================
-- Integrated Layer Schema Definition (Conformed Dimensions & Fact Tables)
-- Purpose:
--   1. Create the 5 shared dimension and crosswalk tables (dim_country,
--      dim_country_alias, dim_time, dim_commodity, and zenodo_crosswalk).
--   2. Create the 4 conformed fact tables (fact_faostat_annual,
--      fact_trade_quarterly, fact_efsa_annual, and fact_alerts_quarterly).
--   3. Assign table ownership to food_safety_user and populate chapter-level
--      commodity_group_name labels on dim_commodity.
-- =============================================================================

-- Drop existing integrated fact, crosswalk, and dimension tables in dependency order
DROP TABLE IF EXISTS integrated.fact_faostat_annual CASCADE;
DROP TABLE IF EXISTS integrated.fact_trade_quarterly CASCADE;
DROP TABLE IF EXISTS integrated.fact_efsa_annual CASCADE;
DROP TABLE IF EXISTS integrated.fact_alerts_quarterly CASCADE;
DROP TABLE IF EXISTS integrated.efsa_hs_crosswalk CASCADE;
DROP TABLE IF EXISTS integrated.zenodo_crosswalk CASCADE;
DROP TABLE IF EXISTS integrated.dim_commodity CASCADE;
DROP TABLE IF EXISTS integrated.dim_time CASCADE;
DROP TABLE IF EXISTS integrated.dim_country_alias CASCADE;
DROP TABLE IF EXISTS integrated.dim_country CASCADE;

-- =============================================================================
-- Part A: Shared Dimensions & Crosswalks
-- =============================================================================

-- 1. integrated.dim_country
-- Canonical ISO-3 country lookup table linking ISO-2, 3-digit UN M49 codes,
-- English names, continents, and EU-27 membership flags (250 countries).
CREATE TABLE integrated.dim_country (
    origin_country_iso  TEXT PRIMARY KEY,
    iso2_code           TEXT,
    m49_code            TEXT,
    country_name_en     TEXT,
    continent           TEXT,
    is_eu_member        BOOLEAN NOT NULL DEFAULT FALSE
);

-- 2. integrated.dim_country_alias
-- Maps raw country strings and parenthesised codes from RASFF, EFSA, Eurostat,
-- and FAOSTAT to canonical ISO-3 country codes (1,143 variants).
CREATE TABLE integrated.dim_country_alias (
    raw_origin          TEXT PRIMARY KEY,
    origin_country_iso  TEXT NOT NULL REFERENCES integrated.dim_country(origin_country_iso)
);

-- 3. integrated.dim_time
-- Calendar quarter spine covering 2019-Q1 through 2026-Q4 (32 quarters).
CREATE TABLE integrated.dim_time (
    year_quarter        VARCHAR(7) PRIMARY KEY,
    year                INT NOT NULL,
    quarter             INT NOT NULL CHECK (quarter BETWEEN 1 AND 4)
);

-- 4. integrated.dim_commodity
-- Harmonized System (HS) plant chapters 06-14 at the 4-digit heading level,
-- including chapter-level sentinels ('0600'..'1400') and nut/oilseed flags.
CREATE TABLE integrated.dim_commodity (
    hs4_code                VARCHAR(4) PRIMARY KEY,
    hs2_code                VARCHAR(2) NOT NULL,
    commodity_description   TEXT NOT NULL,
    is_nut_or_oilseed       BOOLEAN NOT NULL DEFAULT FALSE
);
CREATE INDEX idx_dim_commodity_hs2 ON integrated.dim_commodity (hs2_code);

-- 5. integrated.zenodo_crosswalk
-- Maps EFSA Reg. (EC) No. 396 food matrix codes to 4-digit and 2-digit HS plant
-- chapters (206 plant-origin food matrices).
CREATE TABLE integrated.zenodo_crosswalk (
    matrix_code         VARCHAR(64) PRIMARY KEY,
    hs4_code            VARCHAR(4) NOT NULL REFERENCES integrated.dim_commodity(hs4_code),
    hs2_code            VARCHAR(2) NOT NULL
);

-- Assign dimension and crosswalk ownership to the application pipeline role
ALTER TABLE integrated.dim_country OWNER TO food_safety_user;
ALTER TABLE integrated.dim_country_alias OWNER TO food_safety_user;
ALTER TABLE integrated.dim_time OWNER TO food_safety_user;
ALTER TABLE integrated.dim_commodity OWNER TO food_safety_user;
ALTER TABLE integrated.zenodo_crosswalk OWNER TO food_safety_user;

-- =============================================================================
-- Part B: Conformed Fact Tables
-- =============================================================================

-- Ensure clean fact table recreation if re-running Part B standalone
DROP TABLE IF EXISTS integrated.fact_faostat_annual CASCADE;
DROP TABLE IF EXISTS integrated.fact_trade_quarterly CASCADE;
DROP TABLE IF EXISTS integrated.fact_efsa_annual CASCADE;
DROP TABLE IF EXISTS integrated.fact_alerts_quarterly CASCADE;

-- 1. integrated.fact_faostat_annual
-- Country-year pesticide application intensity (kg/ha), total agricultural use
-- (tonnes), and 3-year percentage growth rate for non-EU origins.
CREATE TABLE integrated.fact_faostat_annual (
    country_iso             TEXT NOT NULL REFERENCES integrated.dim_country(origin_country_iso),
    year                    INT NOT NULL,
    pesticide_kg_per_ha     NUMERIC(18, 4),
    pesticide_total_tonnes  NUMERIC(18, 4),
    pest_3yr_growth_pct     NUMERIC(12, 4),
    is_imputed              BOOLEAN NOT NULL DEFAULT FALSE,
    PRIMARY KEY (country_iso, year)
);

-- 2. integrated.fact_trade_quarterly
-- Quarterly EU-27 import mass (100 kg) and value (EUR) aggregated to the
-- (origin_country_iso, hs2_code, year_quarter) route-quarter grain.
CREATE TABLE integrated.fact_trade_quarterly (
    origin_country_iso  TEXT NOT NULL REFERENCES integrated.dim_country(origin_country_iso),
    hs2_code            VARCHAR(2) NOT NULL,
    year_quarter        VARCHAR(7) NOT NULL REFERENCES integrated.dim_time(year_quarter),
    import_qty_100kg    NUMERIC(18, 2) NOT NULL DEFAULT 0,
    import_val_eur      NUMERIC(18, 2) NOT NULL DEFAULT 0,
    is_active_route     BOOLEAN NOT NULL DEFAULT TRUE,
    PRIMARY KEY (origin_country_iso, hs2_code, year_quarter)
);

-- 3. integrated.fact_efsa_annual
-- Annual EFSA enforcement sample counts, near-miss rates, legal non-compliance
-- rates, and maximum Reg. 2019/1793 border control frequencies by route and year.
CREATE TABLE integrated.fact_efsa_annual (
    origin_country_iso  TEXT NOT NULL REFERENCES integrated.dim_country(origin_country_iso),
    hs2_code            VARCHAR(2) NOT NULL,
    report_year         INT NOT NULL,
    objective_samples   INT NOT NULL DEFAULT 0,
    near_miss_rate      NUMERIC(8, 4),
    non_compliant_rate  NUMERIC(8, 4),
    max_border_freq_pct NUMERIC(5, 2) NOT NULL DEFAULT 0.00,
    PRIMARY KEY (origin_country_iso, hs2_code, report_year)
);

-- 4. integrated.fact_alerts_quarterly
-- Quarterly RASFF notification counts (pesticide-specific alerts, all food
-- alerts, and border rejections) aggregated to the route-quarter grain.
CREATE TABLE integrated.fact_alerts_quarterly (
    origin_country_iso      TEXT NOT NULL REFERENCES integrated.dim_country(origin_country_iso),
    hs2_code                VARCHAR(2) NOT NULL,
    year_quarter            VARCHAR(7) NOT NULL REFERENCES integrated.dim_time(year_quarter),
    pest_alert_count        INT NOT NULL DEFAULT 0,
    all_alert_count         INT NOT NULL DEFAULT 0,
    border_rejection_count  INT NOT NULL DEFAULT 0,
    PRIMARY KEY (origin_country_iso, hs2_code, year_quarter)
);

-- Assign fact table ownership to the application pipeline role
ALTER TABLE integrated.fact_faostat_annual OWNER TO food_safety_user;
ALTER TABLE integrated.fact_trade_quarterly OWNER TO food_safety_user;
ALTER TABLE integrated.fact_efsa_annual OWNER TO food_safety_user;
ALTER TABLE integrated.fact_alerts_quarterly OWNER TO food_safety_user;

-- =============================================================================
-- Part C: Chapter-Level Commodity Group Label Backfill
-- Copies the 2-digit chapter description from sentinel rows ('0600'..'1400')
-- onto all 4-digit headings within the same HS chapter for clean roll-ups.
-- =============================================================================
ALTER TABLE integrated.dim_commodity ADD COLUMN IF NOT EXISTS commodity_group_name TEXT;
UPDATE integrated.dim_commodity c
SET commodity_group_name = ch.commodity_description
FROM integrated.dim_commodity ch
WHERE ch.hs4_code = c.hs2_code || '00';
