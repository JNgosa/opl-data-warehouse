/*
Purpose : Build the date hierarchy for the snowflake schema:
          dim_year -> dim_month -> dim_date
Grain   : dim_year  = one row per year
          dim_month = one row per month   (links to its year)
          dim_date  = one row per day     (links to its month)
Range   : 1 Jan of the earliest meet year to 31 Dec of the latest (no gaps).
Source  : opl_staging.openipf (only used to find the date range)
Run     : First of the snowflake scripts. Safe to re-run.
*/

USE opl_dw_snowflake;                               -- work inside the snowflake schema

-- 1. Drop old tables

SET FOREIGN_KEY_CHECKS = 0;                         -- temporarily allow dropping tables other tables point to
DROP TABLE IF EXISTS dim_date;                      -- dim_month
DROP TABLE IF EXISTS dim_month;                     -- dim_year
DROP TABLE IF EXISTS dim_year;                      -- top of the hierarchy
SET FOREIGN_KEY_CHECKS = 1;                         -- switch the safety check back on

-- 2. Create tables 

CREATE TABLE dim_year (
    year_key          SMALLINT PRIMARY KEY,         -- the year itself, e.g. 2024 (a smart key)
    decade_label      CHAR(5)                       -- e.g. 2020s, for grouping long trends
);

CREATE TABLE dim_month (
    month_key         INT PRIMARY KEY,              -- YYYYMM, e.g. 202405
    year_key          SMALLINT NOT NULL,            -- -> dim_year
    month_number      TINYINT,                      -- 1 to 12
    month_name        VARCHAR(10),                  -- e.g. May
    month_short       CHAR(3),                      -- e.g. May, Jun
    calendar_quarter  TINYINT,                      -- 1 to 4
    year_month_label  CHAR(7),                      -- e.g. 2024-05 (sorts correctly as text)
    CONSTRAINT fk_month_year FOREIGN KEY (year_key) REFERENCES dim_year (year_key)
);

CREATE TABLE dim_date (
    date_key          INT PRIMARY KEY,              -- YYYYMMDD, e.g. 20240518 (same as the star schema)
    full_date         DATE NOT NULL UNIQUE,         -- the actual date
    month_key         INT NOT NULL,                 -- -> dim_month
    day_of_month      TINYINT,                      -- 1 to 31
    day_of_week       TINYINT,                      -- 1 = Monday ... 7 = Sunday
    day_name          VARCHAR(10),                  -- e.g. Saturday
    is_weekend        TINYINT(1),                   -- 1 = Saturday or Sunday
    CONSTRAINT fk_date_month FOREIGN KEY (month_key) REFERENCES dim_month (month_key)
);

-- 3. Generate every date once into a temporary table

SET @start_date = (SELECT MAKEDATE(YEAR(MIN(meet_date)), 1)                       -- 1 Jan of earliest year
                   FROM opl_staging.openipf);
SET @end_date   = (SELECT STR_TO_DATE(CONCAT(YEAR(MAX(meet_date)), '-12-31'), '%Y-%m-%d')  -- 31 Dec of latest year
                   FROM opl_staging.openipf);

SET SESSION cte_max_recursion_depth = 50000;        -- allow enough loops for ~100 years of days

DROP TEMPORARY TABLE IF EXISTS tmp_dates;           -- clear any leftover from an earlier run
CREATE TEMPORARY TABLE tmp_dates (d DATE PRIMARY KEY);  -- scratch table, vanishes when you disconnect

INSERT INTO tmp_dates
WITH RECURSIVE dates AS (
    SELECT CAST(@start_date AS DATE) AS d           -- first date
    UNION ALL
    SELECT d + INTERVAL 1 DAY FROM dates            -- add one day each loop
    WHERE d < @end_date                             -- until the last date
)
SELECT d FROM dates;

-- 4. Fill the tables, top of the hierarchy first

INSERT INTO dim_year (year_key, decade_label)
SELECT DISTINCT
    YEAR(d),                                        -- year_key
    CONCAT(FLOOR(YEAR(d) / 10) * 10, 's')           -- e.g. 1987 -> 1980s
FROM tmp_dates;

INSERT INTO dim_month (month_key, year_key, month_number, month_name,
                       month_short, calendar_quarter, year_month_label)
SELECT DISTINCT
    DATE_FORMAT(d, '%Y%m') + 0,                     -- month_key: YYYYMM as a number
    YEAR(d),                                        -- link to dim_year
    MONTH(d),
    MONTHNAME(d),
    LEFT(MONTHNAME(d), 3),
    QUARTER(d),
    DATE_FORMAT(d, '%Y-%m')
FROM tmp_dates;

INSERT INTO dim_date (date_key, full_date, month_key, day_of_month,
                      day_of_week, day_name, is_weekend)
SELECT
    DATE_FORMAT(d, '%Y%m%d') + 0,                   -- date_key: YYYYMMDD as a number
    d,
    DATE_FORMAT(d, '%Y%m') + 0,                     -- link to dim_month
    DAY(d),
    WEEKDAY(d) + 1,                                 -- WEEKDAY gives Mon = 0, so +1
    DAYNAME(d),
    CASE WHEN WEEKDAY(d) >= 5 THEN 1 ELSE 0 END     -- 5 = Sat, 6 = Sun
FROM tmp_dates;

DROP TEMPORARY TABLE tmp_dates;                     -- tidy up

-- 5. Check: row counts at each level + every day reaches a year

SELECT
    (SELECT COUNT(*) FROM dim_year)   AS years,          -- expect 61  (1966-2026)
    (SELECT COUNT(*) FROM dim_month)  AS months,         -- expect 732 (61 x 12)
    (SELECT COUNT(*) FROM dim_date)   AS days,           -- expect 22280 (same as the star)
    (SELECT COUNT(*)
     FROM dim_date d
     JOIN dim_month m ON m.month_key = d.month_key       -- walk up the hierarchy:
     JOIN dim_year  y ON y.year_key  = m.year_key)       -- day -> month -> year
                                      AS days_linked_to_year;  -- should equal days