/*
Purpose : Build the lifter dimension for the snowflake schema.
Grain   : One row per lifter (exact-match names, as in the star schema).
Links   : country_key -> dim_country (the lifter's country at their most
          recent meet). dim_country is "role-playing": the same table also
          serves as the meet country via dim_town -> dim_state.
Source  : opl_staging.openipf + dim_country from script 11
Run     : After 11_snow_dim_geography.sql. Safe to re-run.
*/

USE opl_dw_snowflake;                                       

SET FOREIGN_KEY_CHECKS = 0;                                 
DROP TABLE IF EXISTS dim_lifter;
SET FOREIGN_KEY_CHECKS = 1;

CREATE TABLE dim_lifter (
    lifter_key        INT AUTO_INCREMENT PRIMARY KEY,       -- surrogate key
    lifter_name       VARCHAR(255)
                      CHARACTER SET utf8mb4
                      COLLATE utf8mb4_bin NOT NULL UNIQUE,   -- exact-match name (accents and case matter)
    sex               VARCHAR(5),                           -- sex at the most recent meet
    country_key       INT NOT NULL,                         -- -> dim_country (most recent country)
    first_meet_date   DATE,
    last_meet_date    DATE,
    total_meets       INT,
    CONSTRAINT fk_lifter_country FOREIGN KEY (country_key) REFERENCES dim_country (country_key)
);

INSERT INTO dim_lifter VALUES (-1, '[Unknown]', NULL, -1, NULL, NULL, NULL);  -- unknown member, unknown country

INSERT INTO dim_lifter (lifter_name, sex, country_key, first_meet_date, last_meet_date, total_meets)
WITH ranked AS (
    SELECT
        lifter_name COLLATE utf8mb4_bin AS lifter_name,     -- exact-match version of the name
        sex,
        country,
        ROW_NUMBER() OVER (
            PARTITION BY lifter_name COLLATE utf8mb4_bin    -- one group per lifter
            ORDER BY meet_date DESC, raw_id DESC            -- newest first: row 1 = most recent
        ) AS rn,
        MIN(meet_date) OVER (PARTITION BY lifter_name COLLATE utf8mb4_bin) AS first_meet,
        MAX(meet_date) OVER (PARTITION BY lifter_name COLLATE utf8mb4_bin) AS last_meet,
        COUNT(*)       OVER (PARTITION BY lifter_name COLLATE utf8mb4_bin) AS meets
    FROM opl_staging.openipf
)
SELECT
    r.lifter_name,
    r.sex,
    COALESCE(c.country_key, -1),                            -- no country recorded -> [Unknown]
    r.first_meet,
    r.last_meet,
    r.meets
FROM ranked AS r
LEFT JOIN dim_country AS c
  ON c.country_name = r.country                             -- look up the country's key
WHERE r.rn = 1;                                             -- one row per lifter: their most recent

-- Check: same lifter count as the star schema, and how many have no country
SELECT
    (SELECT COUNT(*) FROM dim_lifter)                       AS snowflake_lifters,
    (SELECT COUNT(*) FROM opl_dw_star.dim_lifter)           AS star_lifters,              -- should match
    (SELECT COUNT(*) FROM dim_lifter
     WHERE country_key = -1 AND lifter_key <> -1)           AS lifters_unknown_country,
    (SELECT COUNT(*) FROM opl_dw_star.dim_lifter
     WHERE country IS NULL AND lifter_key <> -1)            AS star_lifters_no_country;   -- should match the line above