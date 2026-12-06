CREATE TABLE IF NOT EXISTS raw.ingestion_log (
    batch_id BIGINT GENERATED ALWAYS AS IDENTITY
        PRIMARY KEY,

    dataset_name VARCHAR(100) NOT NULL,
    source_url TEXT NOT NULL,
    source_file TEXT NOT NULL,
    file_checksum VARCHAR(64) NOT NULL,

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



CREATE UNIQUE INDEX IF NOT EXISTS
    uq_completed_ingestion
ON raw.ingestion_log (
    dataset_name,
    file_checksum
)
WHERE status = 'COMPLETED';



CREATE TABLE IF NOT EXISTS raw.rasff_notifications (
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



CREATE TABLE IF NOT EXISTS raw.efsa_monitoring (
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



ALTER TABLE raw.ingestion_log
OWNER TO food_safety_user;

ALTER TABLE raw.rasff_notifications
OWNER TO food_safety_user;

ALTER TABLE raw.eurostat_trade
OWNER TO food_safety_user;

ALTER TABLE raw.efsa_monitoring
OWNER TO food_safety_user;

ALTER TABLE raw.faostat_pesticides
OWNER TO food_safety_user;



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