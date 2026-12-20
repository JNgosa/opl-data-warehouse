/*
Purpose : Clean and type the raw OpenIPF data into opl_staging.openipf.
Changes : - Text columns converted to proper data types (DECIMAL, DATE, TINYINT)
          - Empty strings converted to NULL
          - Leading/trailing spaces removed
          - Column names converted to snake_case
          - Yes/blank flags converted to 1/0
          - Weight classes wirtten as "-74" standerdised to "74"
Source  : opl_raw.openipf
*/

USE opl_staging;                                -- work inside the staging schema

DROP TABLE IF EXISTS openipf;                   

-- 1. Create the staging table with proper data types

CREATE TABLE openipf (
    raw_id              INT PRIMARY KEY,        -- links back to opl_raw.openipf for traceability

    -- Lifter details
    lifter_name         VARCHAR(255) NOT NULL,  -- every result must have a lifter
    sex                 VARCHAR(5),             -- M, F or Mx
    event               VARCHAR(5),             -- SBD, B, D, etc.
    equipment           VARCHAR(20),            -- Raw, Single-ply, etc.
    age                 DECIMAL(4,1),           -- one decimal place, as some ages are estimates like 23.5
    age_class           VARCHAR(10),            -- e.g. 24-34
    birth_year_class    VARCHAR(10),            -- e.g. 24-39
    division            VARCHAR(100),           -- e.g. Open, Juniors, Masters 1
    bodyweight_kg       DECIMAL(6,2),           -- up to 9999.99, two decimal places
    weight_class_kg     VARCHAR(10),            -- stays as text because of values like "120+"

    -- Squat (negative = failed attempt)
    squat1_kg           DECIMAL(6,2),
    squat2_kg           DECIMAL(6,2),
    squat3_kg           DECIMAL(6,2),
    squat4_kg           DECIMAL(6,2),
    best3_squat_kg      DECIMAL(6,2),

    -- Bench
    bench1_kg           DECIMAL(6,2),
    bench2_kg           DECIMAL(6,2),
    bench3_kg           DECIMAL(6,2),
    bench4_kg           DECIMAL(6,2),
    best3_bench_kg      DECIMAL(6,2),

    -- Deadlift
    deadlift1_kg        DECIMAL(6,2),
    deadlift2_kg        DECIMAL(6,2),
    deadlift3_kg        DECIMAL(6,2),
    deadlift4_kg        DECIMAL(6,2),
    best3_deadlift_kg   DECIMAL(6,2),

    -- Result and scoring
    total_kg            DECIMAL(6,2),           -- NULL if the lifter bombed out
    place               VARCHAR(5),             -- stays text: can be a number or DQ, DD, G, NS
    dots                DECIMAL(7,2),
    wilks               DECIMAL(7,2),
    glossbrenner        DECIMAL(7,2),
    goodlift            DECIMAL(7,2),           -- IPF GL points
    is_tested           TINYINT(1),             -- 1 = drug tested, 0 = not

    -- Lifter location and federation
    country             VARCHAR(100),
    state               VARCHAR(100),
    federation          VARCHAR(50),
    parent_federation   VARCHAR(50),

    -- Meet details
    meet_date           DATE,                   -- renamed from "Date", which is a reserved word in SQL
    meet_country        VARCHAR(100),
    meet_state          VARCHAR(100),
    meet_town           VARCHAR(255),
    meet_name           VARCHAR(255),
    is_sanctioned       TINYINT(1)              -- 1 = sanctioned, 0 = not
)
ENGINE = InnoDB
DEFAULT CHARSET = utf8mb4
COLLATE = utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 2. Copy rows from raw into staging, cleaning as we go
--    Pattern used throughout:
--      TRIM(x)            -> remove spaces at the start/end
--      NULLIF(..., '')    -> turn empty text into NULL
--      CAST(... AS type)  -> convert text into the proper data type
-- ---------------------------------------------------------------------
INSERT INTO openipf
SELECT
    raw_id,

    TRIM(Name),                                                   -- name: just trim spaces
    NULLIF(TRIM(Sex), ''),
    NULLIF(TRIM(Event), ''),
    NULLIF(TRIM(Equipment), ''),
    CAST(NULLIF(TRIM(Age), '') AS DECIMAL(4,1)),                  -- text -> number
    NULLIF(TRIM(AgeClass), ''),
    NULLIF(TRIM(BirthYearClass), ''),
    NULLIF(TRIM(Division), ''),
    CAST(NULLIF(TRIM(BodyweightKg), '') AS DECIMAL(6,2)),
	NULLIF(TRIM(LEADING '-' FROM TRIM(WeightClassKg)), ''),      -- "-74" (IPF notation for "up to 74") -> "74",

    CAST(NULLIF(TRIM(Squat1Kg), '') AS DECIMAL(6,2)),
    CAST(NULLIF(TRIM(Squat2Kg), '') AS DECIMAL(6,2)),
    CAST(NULLIF(TRIM(Squat3Kg), '') AS DECIMAL(6,2)),
    CAST(NULLIF(TRIM(Squat4Kg), '') AS DECIMAL(6,2)),
    CAST(NULLIF(TRIM(Best3SquatKg), '') AS DECIMAL(6,2)),

    CAST(NULLIF(TRIM(Bench1Kg), '') AS DECIMAL(6,2)),
    CAST(NULLIF(TRIM(Bench2Kg), '') AS DECIMAL(6,2)),
    CAST(NULLIF(TRIM(Bench3Kg), '') AS DECIMAL(6,2)),
    CAST(NULLIF(TRIM(Bench4Kg), '') AS DECIMAL(6,2)),
    CAST(NULLIF(TRIM(Best3BenchKg), '') AS DECIMAL(6,2)),

    CAST(NULLIF(TRIM(Deadlift1Kg), '') AS DECIMAL(6,2)),
    CAST(NULLIF(TRIM(Deadlift2Kg), '') AS DECIMAL(6,2)),
    CAST(NULLIF(TRIM(Deadlift3Kg), '') AS DECIMAL(6,2)),
    CAST(NULLIF(TRIM(Deadlift4Kg), '') AS DECIMAL(6,2)),
    CAST(NULLIF(TRIM(Best3DeadliftKg), '') AS DECIMAL(6,2)),

    CAST(NULLIF(TRIM(TotalKg), '') AS DECIMAL(6,2)),
    NULLIF(TRIM(Place), ''),
    CAST(NULLIF(TRIM(Dots), '') AS DECIMAL(7,2)),
    CAST(NULLIF(TRIM(Wilks), '') AS DECIMAL(7,2)),
    CAST(NULLIF(TRIM(Glossbrenner), '') AS DECIMAL(7,2)),
    CAST(NULLIF(TRIM(Goodlift), '') AS DECIMAL(7,2)),
    CASE WHEN TRIM(Tested) = 'Yes' THEN 1 ELSE 0 END,             -- Yes -> 1, anything else -> 0

    NULLIF(TRIM(Country), ''),
    NULLIF(TRIM(State), ''),
    NULLIF(TRIM(Federation), ''),
    NULLIF(TRIM(ParentFederation), ''),

    STR_TO_DATE(NULLIF(TRIM(Date), ''), '%Y-%m-%d'),              -- text "2024-05-18" -> real DATE
    NULLIF(TRIM(MeetCountry), ''),
    NULLIF(TRIM(MeetState), ''),
    NULLIF(TRIM(MeetTown), ''),
    NULLIF(TRIM(MeetName), ''),
    CASE WHEN TRIM(Sanctioned) = 'Yes' THEN 1 ELSE 0 END          -- Yes -> 1, No -> 0
FROM opl_raw.openipf;

-- ---------------------------------------------------------------------
-- 3. Checks
-- ---------------------------------------------------------------------

-- Row counts should match exactly (no rows lost or added)
SELECT
    (SELECT COUNT(*) FROM opl_raw.openipf)     AS raw_rows,
    (SELECT COUNT(*) FROM opl_staging.openipf) AS staging_rows;

-- Date range: should be sensible (no 1900s errors, nothing in the future)
SELECT MIN(meet_date) AS earliest_meet, MAX(meet_date) AS latest_meet
FROM openipf;

-- Missing values in key columns
SELECT
    SUM(meet_date IS NULL)     AS missing_dates,
    SUM(bodyweight_kg IS NULL) AS missing_bodyweight,
    SUM(total_kg IS NULL)      AS missing_total,     -- expected: bomb-outs and DQs
    SUM(sex IS NULL)           AS missing_sex
FROM openipf;