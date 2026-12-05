-- Scripts to create schema

CREATE SCHEMA IF NOT EXISTS raw
AUTHORIZATION food_safety_user;

CREATE SCHEMA IF NOT EXISTS staging
AUTHORIZATION food_safety_user;

CREATE SCHEMA IF NOT EXISTS integrated
AUTHORIZATION food_safety_user;

CREATE SCHEMA IF NOT EXISTS analytics
AUTHORIZATION food_safety_user;

-- Script to add comments to Schema

COMMENT ON SCHEMA raw IS
'Original source data before processing';

COMMENT ON SCHEMA staging IS
'Cleaned and standardised source datasets';

COMMENT ON SCHEMA integrated IS
'Integrated datasets and common dimensions';

COMMENT ON SCHEMA analytics IS
'AI features, predictions and evaluation';


-- Script to check schema

SELECT
    current_database() AS database_name,
    schema_name,
    schema_owner
FROM information_schema.schemata
WHERE schema_name IN (
    'raw',
    'staging',
    'integrated',
    'analytics'
)
ORDER BY schema_name;