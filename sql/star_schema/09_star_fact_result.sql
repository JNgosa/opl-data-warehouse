/*
Purpose : Build the central fact table of the star schema.
Grain   : One row per lifter per meet entry (same as staging).
Keys    : Each row links to every dimension. If no match is found the key
          is set to -1 (the "Unknown" row) so no results are lost.
Source  : opl_staging.openipf + all opl_dw_star dimensions
Run     : After 05-08. Safe to re-run. Can take a few minutes.
*/

USE opl_dw_star;                                           

DROP TABLE IF EXISTS fact_result;                          

CREATE TABLE fact_result (
    result_key         INT PRIMARY KEY,                    -- = raw_id, so every result traces back to the CSV

    -- Dimension keys
    date_key           INT NOT NULL,                       -- -> dim_date
    lifter_key         INT NOT NULL,                       -- -> dim_lifter
    meet_key           INT NOT NULL,                       -- -> dim_meet
    equipment_key      INT NOT NULL,                       -- -> dim_equipment
    event_key          INT NOT NULL,                       -- -> dim_event
    division_key       INT NOT NULL,                       -- -> dim_division
    weight_class_key   INT NOT NULL,                       -- -> dim_weight_class

    -- Lifter details at the time of this meet (can change between meets)
    age                DECIMAL(4,1),
    age_class          VARCHAR(10),
    birth_year_class   VARCHAR(10),
    lifter_country     VARCHAR(100),
    lifter_state       VARCHAR(100),
    bodyweight_kg      DECIMAL(6,2),

    -- Attempts (negative = failed)
    squat1_kg DECIMAL(6,2),  squat2_kg DECIMAL(6,2),  squat3_kg DECIMAL(6,2),  squat4_kg DECIMAL(6,2),
    bench1_kg DECIMAL(6,2),  bench2_kg DECIMAL(6,2),  bench3_kg DECIMAL(6,2),  bench4_kg DECIMAL(6,2),
    deadlift1_kg DECIMAL(6,2), deadlift2_kg DECIMAL(6,2), deadlift3_kg DECIMAL(6,2), deadlift4_kg DECIMAL(6,2),

    -- Results
    best3_squat_kg     DECIMAL(6,2),
    best3_bench_kg     DECIMAL(6,2),
    best3_deadlift_kg  DECIMAL(6,2),
    total_kg           DECIMAL(6,2),
    place              VARCHAR(5),                         -- original value: number or code
    place_number       SMALLINT,                           -- numeric place only; NULL if not placed
    result_status      VARCHAR(20),                        -- Placed, DQ, Doping DQ, Guest, No-show

    -- Scores
    dots               DECIMAL(7,2),
    wilks              DECIMAL(7,2),
    glossbrenner       DECIMAL(7,2),
    goodlift           DECIMAL(7,2),
    is_tested          TINYINT(1),

    -- Foreign keys: MySQL rejects any key that doesn't exist in its dimension
    CONSTRAINT fk_result_date         FOREIGN KEY (date_key)         REFERENCES dim_date (date_key),
    CONSTRAINT fk_result_lifter       FOREIGN KEY (lifter_key)       REFERENCES dim_lifter (lifter_key),
    CONSTRAINT fk_result_meet         FOREIGN KEY (meet_key)         REFERENCES dim_meet (meet_key),
    CONSTRAINT fk_result_equipment    FOREIGN KEY (equipment_key)    REFERENCES dim_equipment (equipment_key),
    CONSTRAINT fk_result_event        FOREIGN KEY (event_key)        REFERENCES dim_event (event_key),
    CONSTRAINT fk_result_division     FOREIGN KEY (division_key)     REFERENCES dim_division (division_key),
    CONSTRAINT fk_result_weight_class FOREIGN KEY (weight_class_key) REFERENCES dim_weight_class (weight_class_key)
);

INSERT INTO fact_result
SELECT
    s.raw_id,                                              -- result_key

    DATE_FORMAT(s.meet_date, '%Y%m%d') + 0,                -- date_key in YYYYMMDD format (staging has no missing dates)
    COALESCE(l.lifter_key,       -1),                      -- no match -> Unknown row
    COALESCE(m.meet_key,         -1),
    COALESCE(eq.equipment_key,   -1),
    COALESCE(ev.event_key,       -1),
    COALESCE(dv.division_key,    -1),
    COALESCE(wc.weight_class_key, -1),

    s.age, s.age_class, s.birth_year_class, s.country, s.state, s.bodyweight_kg,

    s.squat1_kg, s.squat2_kg, s.squat3_kg, s.squat4_kg,
    s.bench1_kg, s.bench2_kg, s.bench3_kg, s.bench4_kg,
    s.deadlift1_kg, s.deadlift2_kg, s.deadlift3_kg, s.deadlift4_kg,

    s.best3_squat_kg, s.best3_bench_kg, s.best3_deadlift_kg, s.total_kg,
    s.place,
    CASE WHEN s.place REGEXP '^[0-9]+$'                    -- only digits = a real placing
         THEN CAST(s.place AS UNSIGNED) END,               -- place_number (NULL otherwise)
    CASE                                                   -- result_status in plain English
        WHEN s.place REGEXP '^[0-9]+$' THEN 'Placed'
        WHEN s.place = 'DQ'            THEN 'DQ'
        WHEN s.place = 'DD'            THEN 'Doping DQ'
        WHEN s.place = 'G'             THEN 'Guest'
        WHEN s.place = 'NS'            THEN 'No-show'
        ELSE 'Unknown'
    END,

    s.dots, s.wilks, s.glossbrenner, s.goodlift, s.is_tested
FROM (
    SELECT st.*,
           SHA2(CONCAT_WS('|',                             -- rebuild the same meet hash as 08_star_dim_meet.sql
               COALESCE(federation,   ''),
               COALESCE(meet_date,    ''),
               COALESCE(meet_name,    ''),
               COALESCE(meet_country, ''),
               COALESCE(meet_state,   ''),
               COALESCE(meet_town,    '')
           ), 256) AS meet_hash
    FROM opl_staging.openipf AS st
) AS s
LEFT JOIN dim_lifter       l  ON l.lifter_name      = s.lifter_name COLLATE utf8mb4_bin  -- exact name match
LEFT JOIN dim_meet         m  ON m.meet_hash        = s.meet_hash
LEFT JOIN dim_equipment    eq ON eq.equipment       = s.equipment
LEFT JOIN dim_event        ev ON ev.event_code      = s.event
LEFT JOIN dim_division     dv ON dv.division        = s.division
LEFT JOIN dim_weight_class wc ON wc.weight_class_kg = s.weight_class_kg;

-- Check: row count should match staging, and count how many rows fell back to Unknown (-1)
SELECT
    (SELECT COUNT(*) FROM opl_staging.openipf)  AS staging_rows,
    COUNT(*)                                    AS fact_rows,
    SUM(lifter_key = -1)                        AS unknown_lifter,
    SUM(meet_key = -1)                          AS unknown_meet,
    SUM(equipment_key = -1)                     AS unknown_equipment,
    SUM(event_key = -1)                         AS unknown_event,
    SUM(division_key = -1)                      AS unknown_division,
    SUM(weight_class_key = -1)                  AS unknown_weight_class
FROM fact_result;

-- Should match unknown_division (1209) and unknown_weight_class (17339)
SELECT
    SUM(division IS NULL)        AS null_division,
    SUM(weight_class_kg IS NULL) AS null_weight_class
FROM opl_staging.openipf;