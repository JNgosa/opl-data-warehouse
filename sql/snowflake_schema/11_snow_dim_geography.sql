/*
Purpose : Build the location hierarchy for the snowflake schema:
          dim_country -> dim_state -> dim_town
Grain   : dim_country = one row per country (lifter or meet countries)
          dim_state   = one row per state within a country   (meet locations)
          dim_town    = one row per town within a state      (meet locations)
Gaps    : A missing state becomes "[No state]" and a missing town "[No town]",
          tied to their country/state, so every meet can still reach its
          country. A missing country becomes "[Unknown]" (key -1).
Source  : opl_staging.openipf
Run     : After 10_snow_dim_date.sql. Safe to re-run.
*/

USE opl_dw_snowflake;                             

-- 1. Drop old tables 

SET FOREIGN_KEY_CHECKS = 0;                         -- temporarily allow dropping referenced tables
DROP TABLE IF EXISTS dim_town;
DROP TABLE IF EXISTS dim_state;
DROP TABLE IF EXISTS dim_country;
SET FOREIGN_KEY_CHECKS = 1;                         -- switch the safety check back on

-- 2. Create tables 

CREATE TABLE dim_country (
    country_key    INT AUTO_INCREMENT PRIMARY KEY,  -- surrogate key
    country_name   VARCHAR(100) NOT NULL UNIQUE     -- e.g. England, USA
);

CREATE TABLE dim_state (
    state_key      INT AUTO_INCREMENT PRIMARY KEY,
    state_name     VARCHAR(100) NOT NULL,           -- e.g. NSW, or "[No state]"
    country_key    INT NOT NULL,                    -- -> dim_country
    UNIQUE KEY uq_state (state_name, country_key),  -- a state name is only unique within its country
    CONSTRAINT fk_state_country FOREIGN KEY (country_key) REFERENCES dim_country (country_key)
);

CREATE TABLE dim_town (
    town_key       INT AUTO_INCREMENT PRIMARY KEY,
    town_name      VARCHAR(255) NOT NULL,           -- e.g. Leeds, or "[No town]"
    state_key      INT NOT NULL,                    -- -> dim_state
    UNIQUE KEY uq_town (town_name, state_key),      -- a town name is only unique within its state
    CONSTRAINT fk_town_state FOREIGN KEY (state_key) REFERENCES dim_state (state_key)
);


-- 3. Fill dim_country: every country used by lifters OR meets

INSERT INTO dim_country (country_key, country_name)
VALUES (-1, '[Unknown]');                           -- unknown member for missing countries

INSERT INTO dim_country (country_name)
SELECT country FROM opl_staging.openipf WHERE country IS NOT NULL        -- lifters' countries
UNION                                                                    -- UNION (not UNION ALL) removes duplicates
SELECT meet_country FROM opl_staging.openipf WHERE meet_country IS NOT NULL;  -- meets' countries

-- 4. Fill dim_state: every (state, country) pair used by meets

INSERT INTO dim_state (state_name, country_key)
SELECT DISTINCT
    COALESCE(s.meet_state, '[No state]'),           -- missing state -> placeholder
    c.country_key                                   -- look up the parent country's key
FROM opl_staging.openipf AS s
JOIN dim_country AS c
  ON c.country_name = COALESCE(s.meet_country, '[Unknown]');  -- missing country -> the [Unknown] row

-- 5. Fill dim_town: every (town, state, country) used by meets

INSERT INTO dim_town (town_name, state_key)
SELECT DISTINCT
    COALESCE(s.meet_town, '[No town]'),             -- missing town -> placeholder
    st.state_key                                    -- look up the parent state's key
FROM opl_staging.openipf AS s
JOIN dim_country AS c
  ON c.country_name = COALESCE(s.meet_country, '[Unknown]')
JOIN dim_state AS st
  ON  st.state_name  = COALESCE(s.meet_state, '[No state]')   -- match the state...
  AND st.country_key = c.country_key;                         -- ...within the right country

-- 6. Check: row counts + every meet location reaches a town

SELECT
    (SELECT COUNT(*) FROM dim_country) AS countries,
    (SELECT COUNT(*) FROM dim_state)   AS states,
    (SELECT COUNT(*) FROM dim_town)    AS towns,
    (SELECT COUNT(*)                                            -- locations in staging with NO matching town
     FROM (SELECT DISTINCT meet_country, meet_state, meet_town
           FROM opl_staging.openipf) AS loc
     LEFT JOIN dim_country c
       ON c.country_name = COALESCE(loc.meet_country, '[Unknown]')
     LEFT JOIN dim_state st
       ON st.state_name = COALESCE(loc.meet_state, '[No state]') AND st.country_key = c.country_key
     LEFT JOIN dim_town t
       ON t.town_name = COALESCE(loc.meet_town, '[No town]') AND t.state_key = st.state_key
     WHERE t.town_key IS NULL)         AS unmatched_locations;  -- should be 0