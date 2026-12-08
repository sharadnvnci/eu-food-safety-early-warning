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