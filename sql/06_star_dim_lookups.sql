/*
Purpose : Build the small lookup dimensions for the star schema:
          dim_equipment, dim_event, dim_division, dim_weight_class
Pattern : Each table gets an "Unknown" row with key -1, so fact rows with
          a missing value still join to something instead of being lost.
Source  : opl_staging.openipf
Run     : After 04_staging.sql. 
*/

USE opl_dw_star;                                       
-- dim_equipment: what gear the lifter used
DROP TABLE IF EXISTS dim_equipment;                      

CREATE TABLE dim_equipment (
    equipment_key   INT AUTO_INCREMENT PRIMARY KEY,      -- surrogate key the fact table joins on
    equipment       VARCHAR(20) NOT NULL UNIQUE,         -- e.g. Raw, Single-ply
    is_equipped     TINYINT(1),                          -- 1 = supportive suits/shirts, 0 = raw-style
    sort_order      TINYINT                              -- controls display order in Power BI
);

INSERT INTO dim_equipment VALUES (-1, 'Unknown', NULL, 99);   -- unknown member

INSERT INTO dim_equipment (equipment, is_equipped, sort_order)
SELECT DISTINCT
    equipment,                                           -- every distinct equipment value in the data
    CASE WHEN equipment IN ('Single-ply', 'Multi-ply', 'Unlimited')
         THEN 1 ELSE 0 END,                              -- equipped categories
    CASE equipment                                       -- least to most supportive
        WHEN 'Raw'        THEN 1
        WHEN 'Wraps'      THEN 2
        WHEN 'Straps'     THEN 3
        WHEN 'Single-ply' THEN 4
        WHEN 'Multi-ply'  THEN 5
        WHEN 'Unlimited'  THEN 6
        ELSE 98                                          -- anything unexpected goes near the end
    END
FROM opl_staging.openipf
WHERE equipment IS NOT NULL;                             -- NULLs are covered by the Unknown row

-- dim_event: which lifts were contested

DROP TABLE IF EXISTS dim_event;

CREATE TABLE dim_event (
    event_key         INT AUTO_INCREMENT PRIMARY KEY,
    event_code        VARCHAR(5) NOT NULL UNIQUE,        -- e.g. SBD, B
    event_description VARCHAR(50)                        -- readable name for reports
);

INSERT INTO dim_event VALUES (-1, 'UNK', 'Unknown');

INSERT INTO dim_event (event_code, event_description)
SELECT DISTINCT
    event,
    CASE event                                           -- translate codes into plain English
        WHEN 'SBD' THEN 'Full power (squat, bench, deadlift)'
        WHEN 'BD'  THEN 'Push-pull (bench, deadlift)'
        WHEN 'SB'  THEN 'Squat and bench'
        WHEN 'SD'  THEN 'Squat and deadlift'
        WHEN 'S'   THEN 'Squat only'
        WHEN 'B'   THEN 'Bench only'
        WHEN 'D'   THEN 'Deadlift only'
        ELSE event                                       -- fall back to the code itself
    END
FROM opl_staging.openipf
WHERE event IS NOT NULL;

-- dim_division: the federation's competition division

DROP TABLE IF EXISTS dim_division;

CREATE TABLE dim_division (
    division_key   INT AUTO_INCREMENT PRIMARY KEY,
    division       VARCHAR(100) NOT NULL UNIQUE          -- e.g. Open, Juniors, Masters 1
);

INSERT INTO dim_division VALUES (-1, 'Unknown');

INSERT INTO dim_division (division)
SELECT DISTINCT division
FROM opl_staging.openipf
WHERE division IS NOT NULL;

-- dim_weight_class: the weight class entered

DROP TABLE IF EXISTS dim_weight_class;

CREATE TABLE dim_weight_class (
    weight_class_key     INT AUTO_INCREMENT PRIMARY KEY,
    weight_class_kg      VARCHAR(10) NOT NULL UNIQUE,    -- as shown in the data, e.g. 93 or 120+
    weight_class_limit   DECIMAL(6,2),                   -- the number only, e.g. 120.00
    is_open_ended        TINYINT(1),                     -- 1 = "+" class with no upper limit
    sort_order           DECIMAL(6,2)                    -- so 120 sorts before 120+
);

INSERT INTO dim_weight_class VALUES (-1, 'Unknown', NULL, NULL, 9999);

INSERT INTO dim_weight_class (weight_class_kg, weight_class_limit, is_open_ended, sort_order)
SELECT DISTINCT
    weight_class_kg,
    CAST(NULLIF(REPLACE(weight_class_kg, '+', ''), '') AS DECIMAL(6,2)),      -- strip "+"; a lone "+" becomes NULL (no limit)
    CASE WHEN weight_class_kg LIKE '%+' THEN 1 ELSE 0 END,                    -- flag "+" classes as open-ended
    COALESCE(
        CAST(NULLIF(REPLACE(weight_class_kg, '+', ''), '') AS DECIMAL(6,2))
          + CASE WHEN weight_class_kg LIKE '%+' THEN 0.01 ELSE 0 END,         -- nudge "+" classes after the plain number
        9998)                                                                 -- lone "+" sorts just before Unknown
FROM opl_staging.openipf
WHERE weight_class_kg IS NOT NULL;

-- Check: row count of each table (one result, one row per table)

SELECT 'dim_equipment'    AS table_name, COUNT(*) AS row_count FROM dim_equipment
UNION ALL
SELECT 'dim_event',                       COUNT(*)              FROM dim_event
UNION ALL
SELECT 'dim_division',                    COUNT(*)              FROM dim_division
UNION ALL
SELECT 'dim_weight_class',                COUNT(*)              FROM dim_weight_class;
