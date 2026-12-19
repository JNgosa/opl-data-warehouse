/*
Purpose : Build the lifter dimension for the star schema.
Grain   : One row per lifter (OpenIPF names are unique; "#1", "#2" separate
          different people with the same name).
Note    : Names are compared with utf8mb4_bin (exact match) so that, e.g.,
          "José" and "Jose" stay as two different lifters. The default
          collation would treat them as the same person.
Source  : opl_staging.openipf
Run     : After 04_staging.sql.
*/
USE opl_dw_star;                                          

DROP TABLE IF EXISTS dim_lifter;                          
CREATE TABLE dim_lifter (
    lifter_key        INT AUTO_INCREMENT PRIMARY KEY,     -- surrogate key the fact table joins on
    lifter_name       VARCHAR(255)
                      CHARACTER SET utf8mb4
                      COLLATE utf8mb4_bin NOT NULL UNIQUE, -- exact-match name (accents and case matter)
    sex               VARCHAR(5),                         -- sex from the lifter's most recent meet
    country           VARCHAR(100),                       -- country from the lifter's most recent meet
    first_meet_date   DATE,                               -- first recorded meet
    last_meet_date    DATE,                               -- most recent recorded meet
    total_meets       INT                                 -- number of results recorded
);

INSERT INTO dim_lifter VALUES (-1, '[Unknown]', NULL, NULL, NULL, NULL, NULL);  -- unknown member

INSERT INTO dim_lifter (lifter_name, sex, country, first_meet_date, last_meet_date, total_meets)
WITH ranked AS (
    SELECT
        lifter_name COLLATE utf8mb4_bin AS lifter_name,   -- exact-match version of the name
        sex,
        country,
        meet_date,
        ROW_NUMBER() OVER (                               -- number each lifter's results...
            PARTITION BY lifter_name COLLATE utf8mb4_bin  -- ...separately for each lifter
            ORDER BY meet_date DESC, raw_id DESC          -- ...newest first, so row 1 = most recent
        ) AS rn,
        MIN(meet_date) OVER (PARTITION BY lifter_name COLLATE utf8mb4_bin) AS first_meet,  -- earliest meet
        MAX(meet_date) OVER (PARTITION BY lifter_name COLLATE utf8mb4_bin) AS last_meet,   -- latest meet
        COUNT(*)       OVER (PARTITION BY lifter_name COLLATE utf8mb4_bin) AS meets        -- number of results
    FROM opl_staging.openipf
)
SELECT lifter_name, sex, country, first_meet, last_meet, meets
FROM ranked
WHERE rn = 1;                                             -- keep one row per lifter: their most recent

-- Check: dim rows should be exactly 1 more than distinct names (the Unknown row)
SELECT
    (SELECT COUNT(*) FROM dim_lifter)                                          AS dim_rows,
    (SELECT COUNT(DISTINCT lifter_name COLLATE utf8mb4_bin)
     FROM opl_staging.openipf)                                                 AS distinct_names_exact,
    (SELECT COUNT(DISTINCT lifter_name) FROM opl_staging.openipf)              AS distinct_names_default;
    
-- How many results have no recorded lifter name?
SELECT COUNT(*) AS unknown_name_results
FROM opl_staging.openipf
WHERE lifter_name = 'Unknown';