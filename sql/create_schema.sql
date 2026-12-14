-- =============================================================================
-- Four-Layer PostgreSQL Warehouse Schema Initialisation
-- Purpose:
--   1. Create the four medallion schemas (raw, staging, integrated, analytics)
--      in food_safety_ai with ownership assigned to food_safety_user.
--   2. Attach descriptive PostgreSQL catalog comments to each schema.
--   3. Verify schema creation and ownership via information_schema.schemata.
-- =============================================================================

-- 1. Create warehouse schemas and assign ownership to the pipeline role
CREATE SCHEMA IF NOT EXISTS raw
AUTHORIZATION food_safety_user;

CREATE SCHEMA IF NOT EXISTS staging
AUTHORIZATION food_safety_user;

CREATE SCHEMA IF NOT EXISTS integrated
AUTHORIZATION food_safety_user;

CREATE SCHEMA IF NOT EXISTS analytics
AUTHORIZATION food_safety_user;

-- 2. Register human-readable descriptions in the PostgreSQL system catalog
COMMENT ON SCHEMA raw IS
'Original source data before processing';

COMMENT ON SCHEMA staging IS
'Cleaned and standardised source datasets';

COMMENT ON SCHEMA integrated IS
'Integrated datasets and common dimensions';

COMMENT ON SCHEMA analytics IS
'AI features, predictions and evaluation';


-- 3. Verify that all four schemas exist and are owned by food_safety_user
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