/*
Purpose : Build the meet dimension for the star schema.
Grain   : One row per meet.
Key     : The CSV has no meet ID, so a meet is identified by
          federation + date + name + country + state + town.
          These are combined into a SHA-256 hash (meet_hash) so the fact
          table can join on one indexed column instead of six.
Source  : opl_staging.openipf
Run     : After 04_staging.sql.
*/
USE opl_dw_star;                                         

DROP TABLE IF EXISTS dim_meet;                            

CREATE TABLE dim_meet (
    meet_key           INT AUTO_INCREMENT PRIMARY KEY,     -- surrogate key the fact table joins on
    meet_hash          CHAR(64) NOT NULL UNIQUE,           -- fingerprint of the six identifying columns
    meet_name          VARCHAR(255),
    meet_date          DATE,                               -- meet start date
    meet_town          VARCHAR(255),
    meet_state         VARCHAR(100),
    meet_country       VARCHAR(100),
    federation         VARCHAR(50),                        -- e.g. BP, USAPL
    parent_federation  VARCHAR(50),                        -- e.g. IPF
    is_sanctioned      TINYINT(1),                         -- 1 = officially sanctioned
    lifter_entries     INT                                 -- number of results recorded at this meet
);

-- Unknown member: 64 zeros can't be produced by real data
INSERT INTO dim_meet VALUES (-1, REPEAT('0', 64), '[Unknown]', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);

INSERT INTO dim_meet (meet_hash, meet_name, meet_date, meet_town, meet_state,
                      meet_country, federation, parent_federation, is_sanctioned, lifter_entries)
SELECT
    meet_hash,
    MAX(meet_name),                                        -- all rows in a group share these values,
    MAX(meet_date),                                        -- so MAX just picks that single value
    MAX(meet_town),
    MAX(meet_state),
    MAX(meet_country),
    MAX(federation),
    MAX(parent_federation),                                -- could differ slightly between rows; MAX picks one
    MAX(is_sanctioned),                                    -- 1 if any row says sanctioned
    COUNT(*)                                               -- how many results at this meet
FROM (
    SELECT
        SHA2(CONCAT_WS('|',                                -- join the six columns with "|" between them...
            COALESCE(federation,   ''),                    -- ...COALESCE turns NULL into '' so it isn't skipped
            COALESCE(meet_date,    ''),
            COALESCE(meet_name,    ''),
            COALESCE(meet_country, ''),
            COALESCE(meet_state,   ''),
            COALESCE(meet_town,    '')
        ), 256) AS meet_hash,                              -- ...then hash into a 64-character fingerprint
        meet_name, meet_date, meet_town, meet_state, meet_country,
        federation, parent_federation, is_sanctioned
    FROM opl_staging.openipf
) AS hashed
GROUP BY meet_hash;                                        -- one row per unique meet

-- Check: number of meets, date range, and the biggest meet (sanity check)
SELECT
    COUNT(*) - 1                                           AS total_meets,      -- minus the Unknown row
    MIN(meet_date)                                         AS first_meet,
    MAX(meet_date)                                         AS last_meet,
    MAX(lifter_entries)                                    AS biggest_meet_entries
FROM dim_meet;