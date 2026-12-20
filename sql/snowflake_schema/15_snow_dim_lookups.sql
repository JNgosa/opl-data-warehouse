/*
Purpose : Build the small dimensions for the snowflake schema:
          dim_equipment_category -> dim_equipment   (snowflaked)
          dim_event, dim_division, dim_weight_class (flat, as in the star)
Source  : opl_staging.openipf
Run     : After 04_staging.sql. Safe to re-run.
*/

USE opl_dw_snowflake;                                        -- work inside the snowflake schema

SET FOREIGN_KEY_CHECKS = 0;                                  -- allow dropping tables the fact table points to
DROP TABLE IF EXISTS dim_equipment;
DROP TABLE IF EXISTS dim_equipment_category;
DROP TABLE IF EXISTS dim_event;
DROP TABLE IF EXISTS dim_division;
DROP TABLE IF EXISTS dim_weight_class;
SET FOREIGN_KEY_CHECKS = 1;

-- dim_equipment_category -> dim_equipment

CREATE TABLE dim_equipment_category (
    category_key    INT AUTO_INCREMENT PRIMARY KEY,
    category_name   VARCHAR(20) NOT NULL UNIQUE              -- Raw-style or Equipped
);

INSERT INTO dim_equipment_category (category_key, category_name) VALUES
    (-1, '[Unknown]'),
    ( 1, 'Raw-style'),                                       -- no supportive suits or shirts
    ( 2, 'Equipped');                                        -- supportive suits/shirts allowed

CREATE TABLE dim_equipment (
    equipment_key   INT AUTO_INCREMENT PRIMARY KEY,
    equipment       VARCHAR(20) NOT NULL UNIQUE,             -- e.g. Raw, Single-ply
    category_key    INT NOT NULL,                            -- -> dim_equipment_category
    sort_order      TINYINT,                                 -- display order in Power BI
    CONSTRAINT fk_equipment_category FOREIGN KEY (category_key)
        REFERENCES dim_equipment_category (category_key)
);

INSERT INTO dim_equipment VALUES (-1, '[Unknown]', -1, 99);  -- unknown member

INSERT INTO dim_equipment (equipment, category_key, sort_order)
SELECT DISTINCT
    equipment,
    CASE WHEN equipment IN ('Single-ply', 'Multi-ply', 'Unlimited') THEN 2   -- Equipped
         WHEN equipment IN ('Raw', 'Wraps', 'Straps')               THEN 1   -- Raw-style
         ELSE -1 END,                                                        -- anything unexpected
    CASE equipment
        WHEN 'Raw' THEN 1 WHEN 'Wraps' THEN 2 WHEN 'Straps' THEN 3
        WHEN 'Single-ply' THEN 4 WHEN 'Multi-ply' THEN 5 WHEN 'Unlimited' THEN 6
        ELSE 98 END
FROM opl_staging.openipf
WHERE equipment IS NOT NULL;

-- dim_event (flat)

CREATE TABLE dim_event (
    event_key         INT AUTO_INCREMENT PRIMARY KEY,
    event_code        VARCHAR(5) NOT NULL UNIQUE,
    event_description VARCHAR(50)
);

INSERT INTO dim_event VALUES (-1, 'UNK', '[Unknown]');

INSERT INTO dim_event (event_code, event_description)
SELECT DISTINCT
    event,
    CASE event
        WHEN 'SBD' THEN 'Full power (squat, bench, deadlift)'
        WHEN 'BD'  THEN 'Push-pull (bench, deadlift)'
        WHEN 'SB'  THEN 'Squat and bench'
        WHEN 'SD'  THEN 'Squat and deadlift'
        WHEN 'S'   THEN 'Squat only'
        WHEN 'B'   THEN 'Bench only'
        WHEN 'D'   THEN 'Deadlift only'
        ELSE event END
FROM opl_staging.openipf
WHERE event IS NOT NULL;

-- dim_division (flat)

CREATE TABLE dim_division (
    division_key   INT AUTO_INCREMENT PRIMARY KEY,
    division       VARCHAR(100) NOT NULL UNIQUE
);

INSERT INTO dim_division VALUES (-1, '[Unknown]');

INSERT INTO dim_division (division)
SELECT DISTINCT division FROM opl_staging.openipf WHERE division IS NOT NULL;

-- dim_weight_class (flat)

CREATE TABLE dim_weight_class (
    weight_class_key     INT AUTO_INCREMENT PRIMARY KEY,
    weight_class_kg      VARCHAR(10) NOT NULL UNIQUE,        -- e.g. 93 or 120+
    weight_class_limit   DECIMAL(6,2),                       -- the number only
    is_open_ended        TINYINT(1),                         -- 1 = "+" class
    sort_order           DECIMAL(6,2)                        -- so 120 sorts before 120+
);

INSERT INTO dim_weight_class VALUES (-1, '[Unknown]', NULL, NULL, 9999);

INSERT INTO dim_weight_class (weight_class_kg, weight_class_limit, is_open_ended, sort_order)
SELECT DISTINCT
    weight_class_kg,
    CAST(NULLIF(REPLACE(weight_class_kg, '+', ''), '') AS DECIMAL(6,2)),     -- lone "+" -> NULL
    CASE WHEN weight_class_kg LIKE '%+' THEN 1 ELSE 0 END,
    COALESCE(
        CAST(NULLIF(REPLACE(weight_class_kg, '+', ''), '') AS DECIMAL(6,2))
          + CASE WHEN weight_class_kg LIKE '%+' THEN 0.01 ELSE 0 END,
        9998)
FROM opl_staging.openipf
WHERE weight_class_kg IS NOT NULL;

-- Check: snowflake vs star row counts, side by side
SELECT 'equipment_category' AS table_name, COUNT(*) AS snowflake_rows, NULL AS star_rows FROM dim_equipment_category
UNION ALL
SELECT 'equipment',    COUNT(*), (SELECT COUNT(*) FROM opl_dw_star.dim_equipment)    FROM dim_equipment
UNION ALL
SELECT 'event',        COUNT(*), (SELECT COUNT(*) FROM opl_dw_star.dim_event)        FROM dim_event
UNION ALL
SELECT 'division',     COUNT(*), (SELECT COUNT(*) FROM opl_dw_star.dim_division)     FROM dim_division
UNION ALL
SELECT 'weight_class', COUNT(*), (SELECT COUNT(*) FROM opl_dw_star.dim_weight_class) FROM dim_weight_class;