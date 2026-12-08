CREATE SCHEMA IF NOT EXISTS integrated;

-- 1. Country Master Dimension
CREATE TABLE IF NOT EXISTS integrated.dim_country (
    iso2_code       VARCHAR(2) PRIMARY KEY,
    iso3_code       VARCHAR(3),
    country_name    TEXT NOT NULL,
    region          TEXT,
    is_eu_member    BOOLEAN NOT NULL DEFAULT FALSE
);

-- 2. Country Alias Lookup
CREATE TABLE IF NOT EXISTS integrated.dim_country_alias (
    raw_country_name    TEXT PRIMARY KEY,
    source_system       TEXT NOT NULL,
    iso2_code           VARCHAR(2) NOT NULL REFERENCES integrated.dim_country(iso2_code)
);

-- 3. Quarterly Time Spine
CREATE TABLE IF NOT EXISTS integrated.dim_time (
    year_quarter    VARCHAR(7) PRIMARY KEY,
    year            INT NOT NULL,
    quarter         INT NOT NULL CHECK (quarter BETWEEN 1 AND 4),
    quarter_start   DATE NOT NULL,
    quarter_end     DATE NOT NULL,
    dataset_split   VARCHAR(10) NOT NULL
);

-- 4. Commodity Dimension (HS Chapters 06-14)
CREATE TABLE IF NOT EXISTS integrated.dim_commodity (
    hs2_code        VARCHAR(2) PRIMARY KEY,
    hs_description  TEXT NOT NULL,
    section_code    VARCHAR(5),
    product_group   TEXT
);

-- 5. Food-to-HS Crosswalk
CREATE TABLE IF NOT EXISTS integrated.efsa_hs_crosswalk (
    crosswalk_id    SERIAL PRIMARY KEY,
    raw_food_label  TEXT NOT NULL,
    source_system   TEXT NOT NULL,
    hs2_code        VARCHAR(2) NOT NULL REFERENCES integrated.dim_commodity(hs2_code),
    hs4_code        VARCHAR(4),
    mapping_method  TEXT NOT NULL,
    UNIQUE (raw_food_label, source_system)
);

-- 1. Rebuild integrated.dim_commodity at hs4_code PK (Chapters 06-14 + is_nut_or_oilseed)
DROP TABLE IF EXISTS integrated.efsa_hs_crosswalk CASCADE;
DROP TABLE IF EXISTS integrated.dim_commodity CASCADE;

CREATE TABLE integrated.dim_commodity (
    hs4_code                VARCHAR(4) PRIMARY KEY,
    hs2_code                VARCHAR(2) NOT NULL,
    commodity_description   TEXT NOT NULL,
    is_nut_or_oilseed       BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE INDEX idx_dim_commodity_hs2 ON integrated.dim_commodity (hs2_code);

-- 2. Rebuild integrated.efsa_hs_crosswalk with reg396_code -> hs4_code / hs2_code
CREATE TABLE integrated.efsa_hs_crosswalk (
    crosswalk_id    SERIAL PRIMARY KEY,
    reg396_code     TEXT,
    raw_food_label  TEXT NOT NULL,
    source_system   TEXT NOT NULL,
    hs4_code        VARCHAR(4) NOT NULL REFERENCES integrated.dim_commodity(hs4_code),
    hs2_code        VARCHAR(2) NOT NULL,
    mapping_method  TEXT NOT NULL,
    UNIQUE (raw_food_label, source_system)
);

-- Check which EU27 member is missing (standard 27 ISO-2 codes)
SELECT iso2_code, country_name, is_eu_member
FROM integrated.dim_country
WHERE iso2_code IN (
    'AT','BE','BG','HR','CY','CZ','DK','EE','FI','FR','DE','GR','HU',
    'IE','IT','LV','LT','LU','MT','NL','PL','PT','RO','SK','SI','ES','SE'
)
AND is_eu_member = FALSE;

UPDATE integrated.dim_country
SET is_eu_member = TRUE
WHERE iso2_code = 'GR';

SELECT COUNT(*) AS eu27_count
FROM integrated.dim_country
WHERE is_eu_member = TRUE;