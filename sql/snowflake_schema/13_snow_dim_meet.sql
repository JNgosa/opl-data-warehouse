/*
Purpose : Build the meet dimension for the snowflake schema.
Grain   : One row per meet.
Links   : town_key       -> dim_town       (-> state -> country)
          federation_key -> dim_federation (-> parent federation)
          date_key       -> dim_date       (-> month -> year)
Key     : Same SHA-256 meet_hash as the star schema (federation + date +
          name + country + state + town), so both models agree on what a meet is.
Source  : opl_staging.openipf + snowflake dims from scripts 10-12
Run     : After 10, 11 and 12. Safe to re-run.
*/

USE opl_dw_snowflake;                                      -- work inside the snowflake schema

SET FOREIGN_KEY_CHECKS = 0;                                -- allow dropping even if the fact table points here
DROP TABLE IF EXISTS dim_meet;
SET FOREIGN_KEY_CHECKS = 1;

CREATE TABLE dim_meet (
    meet_key        INT AUTO_INCREMENT PRIMARY KEY,        -- surrogate key
    meet_hash       CHAR(64) NOT NULL UNIQUE,              -- fingerprint of the six identifying columns
    meet_name       VARCHAR(255),
    date_key        INT NOT NULL,                          -- -> dim_date
    town_key        INT NOT NULL,                          -- -> dim_town
    federation_key  INT NOT NULL,                          -- -> dim_federation
    is_sanctioned   TINYINT(1),
    lifter_entries  INT,                                   -- number of results at this meet
    CONSTRAINT fk_meet_date       FOREIGN KEY (date_key)       REFERENCES dim_date (date_key),
    CONSTRAINT fk_meet_town       FOREIGN KEY (town_key)       REFERENCES dim_town (town_key),
    CONSTRAINT fk_meet_federation FOREIGN KEY (federation_key) REFERENCES dim_federation (federation_key)
);
-- The fact table needs an Unknown meet to fall back to.
-- It still needs valid parents, so it points at the first date, an [Unknown] town and the [Unknown] federation.
-- Step 1: make sure the [Unknown] country has a [No state] row (no real meet creates one)
INSERT INTO dim_state (state_name, country_key)
SELECT '[No state]', -1
WHERE NOT EXISTS (SELECT 1 FROM dim_state WHERE state_name = '[No state]' AND country_key = -1);

-- Step 2: make sure that state has a [No town] row
INSERT INTO dim_town (town_name, state_key)
SELECT '[No town]', st.state_key
FROM dim_state st
WHERE st.country_key = -1 AND st.state_name = '[No state]'
  AND NOT EXISTS (SELECT 1 FROM dim_town t WHERE t.town_name = '[No town]' AND t.state_key = st.state_key);

INSERT INTO dim_meet (meet_key, meet_hash, meet_name, date_key, town_key, federation_key, is_sanctioned, lifter_entries)
SELECT -1, REPEAT('0', 64), '[Unknown]',
       (SELECT MIN(date_key) FROM dim_date),               -- earliest date as a placeholder
       t.town_key, -1, NULL, NULL
FROM dim_town t
JOIN dim_state st  ON st.state_key  = t.state_key
WHERE st.country_key = -1 AND st.state_name = '[No state]' AND t.town_name = '[No town]';

-- Fill: group staging rows into meets, then look up each parent key

INSERT INTO dim_meet (meet_hash, meet_name, date_key, town_key, federation_key, is_sanctioned, lifter_entries)
SELECT
    m.meet_hash,
    m.meet_name,
    DATE_FORMAT(m.meet_date, '%Y%m%d') + 0,                -- date_key in YYYYMMDD format
    t.town_key,                                            -- looked up through country -> state -> town
    COALESCE(f.federation_key, -1),                        -- no federation -> [Unknown]
    m.is_sanctioned,
    m.lifter_entries
FROM (
    SELECT                                                 -- one row per meet
        SHA2(CONCAT_WS('|',
            COALESCE(federation,   ''),
            COALESCE(meet_date,    ''),
            COALESCE(meet_name,    ''),
            COALESCE(meet_country, ''),
            COALESCE(meet_state,   ''),
            COALESCE(meet_town,    '')
        ), 256)              AS meet_hash,                 -- same hash as 08_star_dim_meet.sql
        MAX(meet_name)       AS meet_name,
        MAX(meet_date)       AS meet_date,
        MAX(meet_country)    AS meet_country,
        MAX(meet_state)      AS meet_state,
        MAX(meet_town)       AS meet_town,
        MAX(federation)      AS federation,
        MAX(is_sanctioned)   AS is_sanctioned,
        COUNT(*)             AS lifter_entries
    FROM opl_staging.openipf
    GROUP BY meet_hash
) AS m
JOIN dim_country c                                         -- walk down the location hierarchy
  ON c.country_name = COALESCE(m.meet_country, '[Unknown]')
JOIN dim_state st
  ON st.state_name = COALESCE(m.meet_state, '[No state]') AND st.country_key = c.country_key
JOIN dim_town t
  ON t.town_name = COALESCE(m.meet_town, '[No town]') AND t.state_key = st.state_key
LEFT JOIN dim_federation f
  ON f.federation_code = m.federation;
  
-- Check: same meet count as the star schema, and every meet reaches a country

SELECT
    (SELECT COUNT(*) FROM dim_meet)                  AS snowflake_meets,
    (SELECT COUNT(*) FROM opl_dw_star.dim_meet)      AS star_meets,          -- should match
    (SELECT COUNT(*)
     FROM dim_meet m
     JOIN dim_town    t  ON t.town_key     = m.town_key          -- meet -> town
     JOIN dim_state   st ON st.state_key   = t.state_key         -- town -> state
     JOIN dim_country c  ON c.country_key  = st.country_key)     -- state -> country
                                                     AS meets_reaching_country, -- should equal snowflake_meets
    (SELECT COUNT(*) FROM dim_meet WHERE federation_key = -1 AND meet_key <> -1)
                                                     AS meets_unknown_federation;