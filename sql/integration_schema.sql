-- Drop old / mismatched tables in integrated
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

-- 1. integrated.dim_country
CREATE TABLE integrated.dim_country (
    origin_country_iso  TEXT PRIMARY KEY,
    iso2_code           TEXT,
    m49_code            TEXT,
    country_name_en     TEXT,
    continent           TEXT,
    is_eu_member        BOOLEAN NOT NULL DEFAULT FALSE
);

-- 2. integrated.dim_country_alias
CREATE TABLE integrated.dim_country_alias (
    raw_origin          TEXT PRIMARY KEY,
    origin_country_iso  TEXT NOT NULL REFERENCES integrated.dim_country(origin_country_iso)
);

-- 3. integrated.dim_time
CREATE TABLE integrated.dim_time (
    year_quarter        VARCHAR(7) PRIMARY KEY,
    year                INT NOT NULL,
    quarter             INT NOT NULL CHECK (quarter BETWEEN 1 AND 4)
);

-- 4. integrated.dim_commodity
CREATE TABLE integrated.dim_commodity (
    hs4_code                VARCHAR(4) PRIMARY KEY,
    hs2_code                VARCHAR(2) NOT NULL,
    commodity_description   TEXT NOT NULL,
    is_nut_or_oilseed       BOOLEAN NOT NULL DEFAULT FALSE
);
CREATE INDEX idx_dim_commodity_hs2 ON integrated.dim_commodity (hs2_code);

-- 5. integrated.zenodo_crosswalk
CREATE TABLE integrated.zenodo_crosswalk (
    matrix_code         VARCHAR(64) PRIMARY KEY,
    hs4_code            VARCHAR(4) NOT NULL REFERENCES integrated.dim_commodity(hs4_code),
    hs2_code            VARCHAR(2) NOT NULL
);

-- Ownership
ALTER TABLE integrated.dim_country OWNER TO food_safety_user;
ALTER TABLE integrated.dim_country_alias OWNER TO food_safety_user;
ALTER TABLE integrated.dim_time OWNER TO food_safety_user;
ALTER TABLE integrated.dim_commodity OWNER TO food_safety_user;
ALTER TABLE integrated.zenodo_crosswalk OWNER TO food_safety_user;

DROP TABLE IF EXISTS integrated.fact_faostat_annual CASCADE;
DROP TABLE IF EXISTS integrated.fact_trade_quarterly CASCADE;
DROP TABLE IF EXISTS integrated.fact_efsa_annual CASCADE;
DROP TABLE IF EXISTS integrated.fact_alerts_quarterly CASCADE;

-- 1. integrated.fact_faostat_annual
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
CREATE TABLE integrated.fact_alerts_quarterly (
    origin_country_iso      TEXT NOT NULL REFERENCES integrated.dim_country(origin_country_iso),
    hs2_code                VARCHAR(2) NOT NULL,
    year_quarter            VARCHAR(7) NOT NULL REFERENCES integrated.dim_time(year_quarter),
    pest_alert_count        INT NOT NULL DEFAULT 0,
    all_alert_count         INT NOT NULL DEFAULT 0,
    border_rejection_count  INT NOT NULL DEFAULT 0,
    PRIMARY KEY (origin_country_iso, hs2_code, year_quarter)
);

-- Ownership
ALTER TABLE integrated.fact_faostat_annual OWNER TO food_safety_user;
ALTER TABLE integrated.fact_trade_quarterly OWNER TO food_safety_user;
ALTER TABLE integrated.fact_efsa_annual OWNER TO food_safety_user;
ALTER TABLE integrated.fact_alerts_quarterly OWNER TO food_safety_user;

ALTER TABLE integrated.dim_commodity ADD COLUMN IF NOT EXISTS commodity_group_name TEXT;
UPDATE integrated.dim_commodity c
SET commodity_group_name = ch.commodity_description
FROM integrated.dim_commodity ch
WHERE ch.hs4_code = c.hs2_code || '00';
