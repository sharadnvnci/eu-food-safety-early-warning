-- =============================================================================
-- Raw Layer Schema Definition & Ingestion Audit Tables
-- Purpose:
--   1. Create raw.ingestion_log to track source URLs, SHA-256 file checksums,
--      acquisition timestamps, and batch completion status.
--   2. Create append-only raw JSONB storage tables (raw.eurostat_trade and
--      raw.faostat_pesticides) preserving unmodified source records and row order.
--   3. Assign table ownership to food_safety_user and verify raw schema metadata.
-- =============================================================================

-- 1. Ingestion batch audit log
-- Tracks every file or API extract loaded into the warehouse, recording its
-- SHA-256 checksum and status ('STARTED', 'COMPLETED', 'FAILED') for traceability.
CREATE TABLE IF NOT EXISTS raw.ingestion_log (
    batch_id BIGINT GENERATED ALWAYS AS IDENTITY
        PRIMARY KEY,

    dataset_name VARCHAR(100) NOT NULL,
    source_url TEXT NOT NULL,
    source_file TEXT NOT NULL,
    file_checksum VARCHAR(64) NOT NULL, -- SHA-256 hex digest of the raw source file

    acquired_at TIMESTAMPTZ NOT NULL,
    ingested_at TIMESTAMPTZ,

    record_count BIGINT DEFAULT 0
        CHECK (record_count >= 0),

    status VARCHAR(20) NOT NULL DEFAULT 'STARTED'
        CHECK (
            status IN ('STARTED', 'COMPLETED', 'FAILED')
        ),

    error_message TEXT
);

-- Partial unique index preventing duplicate COMPLETED loads of the exact same
-- file checksum for a given dataset, while still allowing retries after FAILED runs.
CREATE UNIQUE INDEX IF NOT EXISTS
    uq_completed_ingestion
ON raw.ingestion_log (
    dataset_name,
    file_checksum
)
WHERE status = 'COMPLETED';

-- 2. Raw Eurostat Comext trade storage
-- Stores each monthly EU-27 import observation as an unmodified JSONB payload
-- tied to its parent ingestion batch and 1-based source row number.
CREATE TABLE IF NOT EXISTS raw.eurostat_trade (
    raw_id BIGINT GENERATED ALWAYS AS IDENTITY
        PRIMARY KEY,

    batch_id BIGINT NOT NULL
        REFERENCES raw.ingestion_log(batch_id),

    source_row_number BIGINT NOT NULL
        CHECK (source_row_number > 0),

    source_record JSONB NOT NULL,

    loaded_at TIMESTAMPTZ NOT NULL
        DEFAULT CURRENT_TIMESTAMP,

    UNIQUE (batch_id, source_row_number)
);

-- 3. Raw FAOSTAT pesticide use storage
-- Stores each FAOSTAT row as an unmodified JSONB payload so leading zeros and
-- apostrophe prefixes in M49 country codes (e.g. '008) remain intact prior to staging.
CREATE TABLE IF NOT EXISTS raw.faostat_pesticides (
    raw_id BIGINT GENERATED ALWAYS AS IDENTITY
        PRIMARY KEY,

    batch_id BIGINT NOT NULL
        REFERENCES raw.ingestion_log(batch_id),

    source_row_number BIGINT NOT NULL
        CHECK (source_row_number > 0),

    source_record JSONB NOT NULL,

    loaded_at TIMESTAMPTZ NOT NULL
        DEFAULT CURRENT_TIMESTAMP,

    UNIQUE (batch_id, source_row_number)
);

-- Assign ownership of all raw tables to the pipeline application role
ALTER TABLE raw.ingestion_log
OWNER TO food_safety_user;

ALTER TABLE raw.rasff_notifications
OWNER TO food_safety_user;

ALTER TABLE raw.eurostat_trade
OWNER TO food_safety_user;

ALTER TABLE raw.faostat_pesticides
OWNER TO food_safety_user;

-- =============================================================================
-- Schema Verification Queries
-- Confirm all base tables and column definitions exist in the 'raw' schema.
-- =============================================================================
SELECT
    table_schema,
    table_name
FROM information_schema.tables
WHERE table_schema = 'raw'
    AND table_type = 'BASE TABLE'
ORDER BY table_name;

SELECT
    table_name,
    column_name,
    data_type,
    is_nullable
FROM information_schema.columns
WHERE table_schema = 'raw'
ORDER BY table_name, ordinal_position;