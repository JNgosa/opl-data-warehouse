/*
Purpose : Build the date dimension for the star schema.
Grain   : One row per calendar day, from 1 Jan of the earliest meet year
          to 31 Dec of the latest meet year (no gaps - Power BI needs a
          continuous date table for time-based calculations).
Source  : opl_staging.openipf (only used to find the date range)
Run     : After 04_staging.sql.
*/
USE opl_dw_star;    

DROP TABLE IF EXISTS dim_date;                    

CREATE TABLE dim_date (
    date_key          INT PRIMARY KEY,            -- e.g. 20240518 (YYYYMMDD) - the fact table joins on this
    full_date         DATE NOT NULL UNIQUE,       -- the actual date
    calendar_year     SMALLINT,                   -- e.g. 2024
    calendar_quarter  TINYINT,                    -- 1 to 4
    month_number      TINYINT,                    -- 1 to 12
    month_name        VARCHAR(10),                -- e.g. May
    month_short       CHAR(3),                    -- e.g. May, Jun (for chart labels)
    year_month_label  CHAR(7),                    -- e.g. 2024-05 (sorts correctly as text)
    day_of_month      TINYINT,                    -- 1 to 31
    day_of_week       TINYINT,                    -- 1 = Monday ... 7 = Sunday (UK convention)
    day_name          VARCHAR(10),                -- e.g. Saturday
    is_weekend        TINYINT(1)                  -- 1 = Saturday or Sunday
);

-- Work out the date range from the data
SET @start_date = (SELECT MAKEDATE(YEAR(MIN(meet_date)), 1)                   -- 1 Jan of earliest year
                   FROM opl_staging.openipf);
SET @end_date   = (SELECT STR_TO_DATE(CONCAT(YEAR(MAX(meet_date)), '-12-31'), '%Y-%m-%d')  -- 31 Dec of latest year
                   FROM opl_staging.openipf);

-- A recursive CTE generates one row per day; allow enough loops for ~100 years
SET SESSION cte_max_recursion_depth = 50000;

INSERT INTO dim_date
WITH RECURSIVE dates AS (
    SELECT CAST(@start_date AS DATE) AS d          -- starting point: the first date
    UNION ALL
    SELECT d + INTERVAL 1 DAY                      -- add one day each loop
    FROM dates
    WHERE d < @end_date                            -- stop at the last date
)
SELECT
    DATE_FORMAT(d, '%Y%m%d') + 0,                  -- date_key: format as YYYYMMDD, +0 turns it into a number
    d,                                             -- full_date
    YEAR(d),                                       -- calendar_year
    QUARTER(d),                                    -- calendar_quarter
    MONTH(d),                                      -- month_number
    MONTHNAME(d),                                  -- month_name
    LEFT(MONTHNAME(d), 3),                         -- month_short
    DATE_FORMAT(d, '%Y-%m'),                       -- year_month_label
    DAY(d),                                        -- day_of_month
    WEEKDAY(d) + 1,                                -- day_of_week (WEEKDAY gives Mon = 0, so +1)
    DAYNAME(d),                                    -- day_name
    CASE WHEN WEEKDAY(d) >= 5 THEN 1 ELSE 0 END    -- is_weekend (5 = Sat, 6 = Sun)
FROM dates;

-- Check: one row back - number of days and the range covered
SELECT COUNT(*) AS total_days, MIN(full_date) AS first_date, MAX(full_date) AS last_date
FROM dim_date;