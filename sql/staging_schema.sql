CREATE SCHEMA IF NOT EXISTS staging;

-- 1. Harmonized Eurostat EU Import Trade (Monthly -> Quarterly Spine)
CREATE TABLE IF NOT EXISTS staging.stg_eurostat_trade (
    stg_trade_id        BIGSERIAL PRIMARY KEY,
    raw_id              BIGINT,
    origin_iso2         VARCHAR(2) NOT NULL REFERENCES integrated.dim_country(iso2_code),
    hs2_code            VARCHAR(2) NOT NULL REFERENCES integrated.dim_commodity(hs2_code),
    hs4_code            VARCHAR(4),
    raw_product_code    TEXT NOT NULL,
    year                INT NOT NULL,
    month               INT NOT NULL CHECK (month BETWEEN 1 AND 12),
    year_quarter        VARCHAR(7) NOT NULL REFERENCES integrated.dim_time(year_quarter),
    indicator           TEXT NOT NULL,          -- 'QUANTITY_IN_100KG' or 'VALUE_IN_EUROS'
    obs_value           NUMERIC(18, 4) NOT NULL,
    loaded_at           TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_stg_trade_key
    ON staging.stg_eurostat_trade (origin_iso2, hs2_code, year_quarter, indicator);

-- 2. Harmonized FAOSTAT Agricultural Pesticide Intensity (Annual t - 1 Feature)
CREATE TABLE IF NOT EXISTS staging.stg_faostat_pesticides (
    stg_faostat_id      BIGSERIAL PRIMARY KEY,
    raw_id              BIGINT,
    origin_iso2         VARCHAR(2) NOT NULL REFERENCES integrated.dim_country(iso2_code),
    year                INT NOT NULL,
    item_code           TEXT,
    item_name           TEXT NOT NULL,
    element_name        TEXT NOT NULL,
    unit                TEXT,
    obs_value           NUMERIC(18, 6) NOT NULL,
    loaded_at           TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_stg_faostat_key
    ON staging.stg_faostat_pesticides (origin_iso2, year);

-- 3. Harmonized EFSA Reg. 2019/1793 Increased Border Controls (Annual t - 1 Feature)
CREATE TABLE IF NOT EXISTS staging.stg_efsa_border_controls (
    stg_bc_id               BIGSERIAL PRIMARY KEY,
    raw_id                  BIGINT,
    report_year             INT NOT NULL,
    origin_iso2             VARCHAR(2) NOT NULL REFERENCES integrated.dim_country(iso2_code),
    raw_food_label          TEXT NOT NULL,
    hs2_code                VARCHAR(2) NOT NULL REFERENCES integrated.dim_commodity(hs2_code),
    hs4_code                VARCHAR(4),
    inspection_frequency_pct NUMERIC(6, 2),
    mapping_method          TEXT NOT NULL,
    loaded_at               TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_stg_bc_key
    ON staging.stg_efsa_border_controls (origin_iso2, hs2_code, report_year);

-- 4. Harmonized EFSA Sample Exceedances & Near-Miss Detections (Annual t - 1 Feature)
CREATE TABLE IF NOT EXISTS staging.stg_efsa_exceedances (
    stg_exc_id              BIGSERIAL PRIMARY KEY,
    raw_id                  BIGINT,
    source_table            TEXT NOT NULL,      -- 'GENERAL_EXCEEDANCES' or 'IMPORT_EXCEEDANCES'
    report_year             INT NOT NULL,
    sample_code             TEXT,
    origin_iso2             VARCHAR(2) NOT NULL REFERENCES integrated.dim_country(iso2_code),
    sampling_country_iso2   VARCHAR(2),
    raw_food_label          TEXT NOT NULL,
    hs2_code                VARCHAR(2) NOT NULL REFERENCES integrated.dim_commodity(hs2_code),
    hs4_code                VARCHAR(4),
    substance_name          TEXT,
    sampling_strategy       TEXT,
    result_mg_kg            NUMERIC(18, 6),
    loq_mg_kg               NUMERIC(18, 6),
    applicable_mrl          NUMERIC(18, 6),
    exceedance_ratio        NUMERIC(18, 6),
    is_legal_exceedance     BOOLEAN NOT NULL,
    is_numeric_above_mrl    BOOLEAN NOT NULL,
    is_loq_detection        BOOLEAN NOT NULL,
    mapping_method          TEXT NOT NULL,
    loaded_at               TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_stg_exc_key
    ON staging.stg_efsa_exceedances (origin_iso2, hs2_code, report_year);

-- 5. Harmonized RASFF Notifications (Pre-2021 Excel + Post-2021 JSON -> Quarterly Target & Lags)
CREATE TABLE IF NOT EXISTS staging.stg_rasff_alerts (
    stg_rasff_id            BIGSERIAL PRIMARY KEY,
    rasff_reference         TEXT NOT NULL,
    source_format           TEXT NOT NULL,      -- 'Excel' or 'JSON'
    notification_date       DATE NOT NULL,
    year                    INT NOT NULL,
    quarter                 INT NOT NULL CHECK (quarter BETWEEN 1 AND 4),
    year_quarter            VARCHAR(7) NOT NULL REFERENCES integrated.dim_time(year_quarter),
    origin_iso2             VARCHAR(2) NOT NULL REFERENCES integrated.dim_country(iso2_code),
    raw_product_name        TEXT NOT NULL,
    raw_product_category    TEXT,
    hs2_code                VARCHAR(2) NOT NULL REFERENCES integrated.dim_commodity(hs2_code),
    hs4_code                VARCHAR(4),
    hs_match_confidence     NUMERIC(5, 2),
    hs_match_method         TEXT NOT NULL,
    raw_hazard_category     TEXT,
    hazard_class            TEXT NOT NULL,
    is_pesticide_hazard     BOOLEAN NOT NULL,
    raw_notification_basis  TEXT,
    notification_basis      TEXT NOT NULL,
    risk_decision           TEXT,
    loaded_at               TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (rasff_reference, origin_iso2, raw_product_name, hazard_class)
);

CREATE INDEX IF NOT EXISTS idx_stg_rasff_key
    ON staging.stg_rasff_alerts (origin_iso2, hs2_code, year_quarter, is_pesticide_hazard);

CREATE SCHEMA IF NOT EXISTS staging;

-- 1. Harmonized Eurostat EU Import Trade (Monthly -> Quarterly Spine)
CREATE TABLE IF NOT EXISTS staging.stg_eurostat_trade (
    stg_trade_id        BIGSERIAL PRIMARY KEY,
    raw_id              BIGINT,
    origin_iso2         VARCHAR(2) NOT NULL REFERENCES integrated.dim_country(iso2_code),
    hs4_code            VARCHAR(4) NOT NULL REFERENCES integrated.dim_commodity(hs4_code),
    hs2_code            VARCHAR(2) NOT NULL,
    raw_product_code    TEXT NOT NULL,
    year                INT NOT NULL,
    month               INT NOT NULL CHECK (month BETWEEN 1 AND 12),
    year_quarter        VARCHAR(7) NOT NULL REFERENCES integrated.dim_time(year_quarter),
    indicator           TEXT NOT NULL,          -- 'QUANTITY_IN_100KG' or 'VALUE_IN_EUROS'
    obs_value           NUMERIC(18, 4) NOT NULL,
    loaded_at           TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_stg_trade_key
    ON staging.stg_eurostat_trade (origin_iso2, hs4_code, year_quarter, indicator);

-- 2. Harmonized FAOSTAT Agricultural Pesticide Intensity (Annual t - 1 Feature)
CREATE TABLE IF NOT EXISTS staging.stg_faostat_pesticides (
    stg_faostat_id      BIGSERIAL PRIMARY KEY,
    raw_id              BIGINT,
    origin_iso2         VARCHAR(2) NOT NULL REFERENCES integrated.dim_country(iso2_code),
    year                INT NOT NULL,
    item_code           TEXT,
    item_name           TEXT NOT NULL,
    element_name        TEXT NOT NULL,
    unit                TEXT,
    obs_value           NUMERIC(18, 6) NOT NULL,
    loaded_at           TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_stg_faostat_key
    ON staging.stg_faostat_pesticides (origin_iso2, year);

-- 3. Harmonized EFSA Reg. 2019/1793 Increased Border Controls (Annual t - 1 Feature)
CREATE TABLE IF NOT EXISTS staging.stg_efsa_border_controls (
    stg_bc_id                BIGSERIAL PRIMARY KEY,
    raw_id                   BIGINT,
    report_year              INT NOT NULL,
    origin_iso2              VARCHAR(2) NOT NULL REFERENCES integrated.dim_country(iso2_code),
    raw_food_label           TEXT NOT NULL,
    hs4_code                 VARCHAR(4) NOT NULL REFERENCES integrated.dim_commodity(hs4_code),
    hs2_code                 VARCHAR(2) NOT NULL,
    inspection_frequency_pct NUMERIC(6, 2),
    mapping_method           TEXT NOT NULL,
    loaded_at                TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_stg_bc_key
    ON staging.stg_efsa_border_controls (origin_iso2, hs4_code, report_year);

-- 4. Harmonized EFSA Sample Exceedances & Near-Miss Detections (Annual t - 1 Feature)
CREATE TABLE IF NOT EXISTS staging.stg_efsa_exceedances (
    stg_exc_id              BIGSERIAL PRIMARY KEY,
    raw_id                  BIGINT,
    source_table            TEXT NOT NULL,      -- 'GENERAL_EXCEEDANCES' or 'IMPORT_EXCEEDANCES'
    report_year             INT NOT NULL,
    sample_code             TEXT,
    origin_iso2             VARCHAR(2) NOT NULL REFERENCES integrated.dim_country(iso2_code),
    sampling_country_iso2   VARCHAR(2),
    raw_food_label          TEXT NOT NULL,
    hs4_code                VARCHAR(4) NOT NULL REFERENCES integrated.dim_commodity(hs4_code),
    hs2_code                VARCHAR(2) NOT NULL,
    substance_name          TEXT,
    sampling_strategy       TEXT,
    result_mg_kg            NUMERIC(18, 6),
    loq_mg_kg               NUMERIC(18, 6),
    applicable_mrl          NUMERIC(18, 6),
    exceedance_ratio        NUMERIC(18, 6),
    is_legal_exceedance     BOOLEAN NOT NULL,
    is_numeric_above_mrl    BOOLEAN NOT NULL,
    is_loq_detection        BOOLEAN NOT NULL,
    mapping_method          TEXT NOT NULL,
    loaded_at               TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_stg_exc_key
    ON staging.stg_efsa_exceedances (origin_iso2, hs4_code, report_year);

-- 5. Harmonized RASFF Notifications (Pre-2021 Excel + Post-2021 JSON -> Quarterly Target & Lags)
CREATE TABLE IF NOT EXISTS staging.stg_rasff_alerts (
    stg_rasff_id            BIGSERIAL PRIMARY KEY,
    rasff_reference         TEXT NOT NULL,
    source_format           TEXT NOT NULL,      -- 'Excel' or 'JSON'
    notification_date       DATE NOT NULL,
    year                    INT NOT NULL,
    quarter                 INT NOT NULL CHECK (quarter BETWEEN 1 AND 4),
    year_quarter            VARCHAR(7) NOT NULL REFERENCES integrated.dim_time(year_quarter),
    origin_iso2             VARCHAR(2) NOT NULL REFERENCES integrated.dim_country(iso2_code),
    raw_product_name        TEXT NOT NULL,
    raw_product_category    TEXT,
    hs4_code                VARCHAR(4) NOT NULL REFERENCES integrated.dim_commodity(hs4_code),
    hs2_code                VARCHAR(2) NOT NULL,
    hs_match_confidence     NUMERIC(5, 2),
    hs_match_method         TEXT NOT NULL,
    raw_hazard_category     TEXT,
    hazard_class            TEXT NOT NULL,
    is_pesticide_hazard     BOOLEAN NOT NULL,
    raw_notification_basis  TEXT,
    notification_basis      TEXT NOT NULL,
    risk_decision           TEXT,
    loaded_at               TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (rasff_reference, origin_iso2, raw_product_name, hazard_class)
);

CREATE INDEX IF NOT EXISTS idx_stg_rasff_key
    ON staging.stg_rasff_alerts (origin_iso2, hs4_code, year_quarter, is_pesticide_hazard);