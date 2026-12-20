/*
Purpose : Build the federation hierarchy for the snowflake schema:
          dim_parent_federation -> dim_federation
Grain   : dim_parent_federation = one row per governing body (e.g. IPF)
          dim_federation        = one row per federation (e.g. BP)
Rule    : Each federation gets ONE parent: the one recorded at its most
          recent meet. Federations that changed parent over time are counted
          in the check below.
Source  : opl_staging.openipf
Run     : After 11_snow_dim_geography.sql. Safe to re-run.
*/

USE opl_dw_snowflake;                                   

-- 1. Drop old tables 

SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS dim_federation;
DROP TABLE IF EXISTS dim_parent_federation;
SET FOREIGN_KEY_CHECKS = 1;

-- 2. Create tables 

CREATE TABLE dim_parent_federation (
    parent_federation_key   INT AUTO_INCREMENT PRIMARY KEY,
    parent_federation_code  VARCHAR(50) NOT NULL UNIQUE  -- e.g. IPF
);

CREATE TABLE dim_federation (
    federation_key          INT AUTO_INCREMENT PRIMARY KEY,
    federation_code         VARCHAR(50) NOT NULL UNIQUE, -- e.g. BP, USAPL
    parent_federation_key   INT NOT NULL,                -- -> dim_parent_federation
    CONSTRAINT fk_federation_parent FOREIGN KEY (parent_federation_key)
        REFERENCES dim_parent_federation (parent_federation_key)
);

-- 3. Fill dim_parent_federation

INSERT INTO dim_parent_federation (parent_federation_key, parent_federation_code)
VALUES (-1, '[Unknown]');                                -- for federations with no recorded parent

INSERT INTO dim_parent_federation (parent_federation_code)
SELECT DISTINCT parent_federation
FROM opl_staging.openipf
WHERE parent_federation IS NOT NULL;

-- 4. Fill dim_federation: one row per federation, parent from its latest meet

INSERT INTO dim_federation (federation_key, federation_code, parent_federation_key)
VALUES (-1, '[Unknown]', -1);                            -- for meets with no recorded federation

INSERT INTO dim_federation (federation_code, parent_federation_key)
WITH ranked AS (
    SELECT
        federation,
        parent_federation,
        ROW_NUMBER() OVER (                              -- number each federation's rows...
            PARTITION BY federation                      -- ...separately for each federation
            ORDER BY meet_date DESC, raw_id DESC         -- ...newest first, so row 1 = latest meet
        ) AS rn
    FROM opl_staging.openipf
    WHERE federation IS NOT NULL
)
SELECT
    r.federation,
    COALESCE(p.parent_federation_key, -1)                -- no parent recorded -> [Unknown]
FROM ranked AS r
LEFT JOIN dim_parent_federation AS p
  ON p.parent_federation_code = r.parent_federation      -- look up the parent's key
WHERE r.rn = 1;                                          -- keep only each federation's latest row

-- 5. Check: row counts + how many federations changed parent over time

SELECT
    (SELECT COUNT(*) FROM dim_parent_federation) AS parent_federations,
    (SELECT COUNT(*) FROM dim_federation)        AS federations,
    (SELECT COUNT(*) FROM (
        SELECT federation
        FROM opl_staging.openipf
        WHERE federation IS NOT NULL
        GROUP BY federation
        HAVING COUNT(DISTINCT COALESCE(parent_federation, '[none]')) > 1   -- more than one parent seen
     ) AS changed)                               AS feds_with_multiple_parents;