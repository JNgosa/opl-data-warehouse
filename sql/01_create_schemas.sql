/*01_create_schemas.sql
Purpose :   Create the layers of the OpenIPF data warehouse.
Layers  :   raw          -> exact copy of the source CSV, no changes
            staging      -> cleaned, typed and standardised data
            dw_star      -> star schema (denormalised dimensions)
            dw_snowflake -> snowflake schema (normalised dimensions)
Run     : Once, before any other script. Safe to re-run. */

/*
RAW layer: 
holds the CSV exactly as downloaded, so i always have an untouched copy of the source to rebuild from
*/
CREATE DATABASE IF NOT EXISTS opl_raw          
  CHARACTER SET utf8mb4                    -- utf8mb4 supports all characters (accents, non-Latin names)
  COLLATE utf8mb4_unicode_ci;              
/*
STAGING layer: 
where data types are fixed, blanks become NULLs and values are standardised before going into either warehouse model.
*/
CREATE DATABASE IF NOT EXISTS opl_staging
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;
/*
STAR schema: 
one fact table joined directly to flat dimension tables. Fewer joins, so it's faster and simpler for Power BI.
*/
CREATE DATABASE IF NOT EXISTS opl_dw_star
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;
/*
SNOWFLAKE schema: 
same fact table, but dimensions are split into sub-dimensions (e.g. meet -> federation -> country).
Less duplicated data, but more joins needed to query.
*/
CREATE DATABASE IF NOT EXISTS opl_dw_snowflake
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

-- list the schemas to confirm all four were created
SHOW DATABASES;