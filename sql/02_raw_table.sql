/*
02_raw_tables.sql
Purpose : Create the raw table that holds the OpenIPF CSV exactly as downloaded.
Rules   : Every CSV column is stored as VARCHAR (text), so the load never fails on bad values. Proper data types are applied later in opl_staging.
Extras  : raw_id, source_file and loaded_at are added for tracking. They are not in the CSV.
Run     : Before 03_load_raw.sql. Safe to re-run (drops and recreates the table).
*/

USE opl_raw;                                   -- select the schema im working in (has to be created first though)

DROP TABLE IF EXISTS openipf;                  -- remove the old table so the script can be re-run cleanly

CREATE TABLE openipf (
    -- Tracking columns
    raw_id            INT AUTO_INCREMENT PRIMARY KEY,  -- unique row number for each loaded row
    source_file       VARCHAR(255),                    -- name of the CSV the row came from
    loaded_at         DATETIME DEFAULT CURRENT_TIMESTAMP, -- when the row was loaded

    -- Lifter details
    Name              VARCHAR(255),   -- lifter's name; a number suffix (e.g. "#1") separates lifters with the same name
    Sex               VARCHAR(10),    -- M, F or Mx
    Event             VARCHAR(10),    -- lifts contested: SBD (full power), B (bench only), etc.
    Equipment         VARCHAR(20),    -- Raw, Wraps, Single-ply, Multi-ply, Unlimited, Straps
    Age               VARCHAR(10),    -- age on meet day; can be blank or a half-year estimate like 23.5
    AgeClass          VARCHAR(20),    -- age bracket, e.g. 24-34
    BirthYearClass    VARCHAR(20),    -- IPF-style age bracket based on birth year
    Division          VARCHAR(100),   -- federation's own division name, e.g. Open, Juniors
    BodyweightKg      VARCHAR(20),    -- recorded bodyweight in kg
    WeightClassKg     VARCHAR(20),    -- weight class, e.g. 93 or 120+

    -- Squat attempts (negative value = failed attempt)
    Squat1Kg          VARCHAR(20),    -- first attempt
    Squat2Kg          VARCHAR(20),    -- second attempt
    Squat3Kg          VARCHAR(20),    -- third attempt
    Squat4Kg          VARCHAR(20),    -- fourth attempt (record attempts only, not counted in total)
    Best3SquatKg      VARCHAR(20),    -- best successful squat from attempts 1-3

    -- Bench attempts
    Bench1Kg          VARCHAR(20),
    Bench2Kg          VARCHAR(20),
    Bench3Kg          VARCHAR(20),
    Bench4Kg          VARCHAR(20),
    Best3BenchKg      VARCHAR(20),

    -- Deadlift attempts
    Deadlift1Kg       VARCHAR(20),
    Deadlift2Kg       VARCHAR(20),
    Deadlift3Kg       VARCHAR(20),
    Deadlift4Kg       VARCHAR(20),
    Best3DeadliftKg   VARCHAR(20),

    -- Result and scoring
    TotalKg           VARCHAR(20),    -- squat + bench + deadlift; blank if the lifter bombed out
    Place             VARCHAR(10),    -- placing, or codes: DQ, DD (doping), G (guest), NS (no-show)
    Dots              VARCHAR(20),    -- Dots score (bodyweight-adjusted strength)
    Wilks             VARCHAR(20),    -- Wilks score (older formula)
    Glossbrenner      VARCHAR(20),    -- Glossbrenner score
    Goodlift          VARCHAR(20),    -- IPF GL points (the IPF's current formula)
    Tested            VARCHAR(10),    -- Yes if drug-tested, blank otherwise

    -- Lifter location and federation
    Country           VARCHAR(100),   -- lifter's home country
    State             VARCHAR(100),   -- lifter's home state or region
    Federation        VARCHAR(50),    -- federation that ran the meet, e.g. BP, IPF
    ParentFederation  VARCHAR(50),    -- governing body above the federation, e.g. IPF

    -- Meet details
    Date              VARCHAR(20),    -- meet start date, YYYY-MM-DD
    MeetCountry       VARCHAR(100),   -- country the meet was held in
    MeetState         VARCHAR(100),   -- state or region the meet was held in
    MeetTown          VARCHAR(255),   -- town or city the meet was held in
    MeetName          VARCHAR(255),   -- name of the competition
    Sanctioned        VARCHAR(10)     -- Yes if officially sanctioned by the federation
)
ENGINE = InnoDB                                -- standard MySQL storage engine (supports transactions)
DEFAULT CHARSET = utf8mb4                      -- match the schema's character set
COLLATE = utf8mb4_unicode_ci;

-- Check: show the table structure (should list 45 columns: 3 tracking + 42 from the CSV)
DESCRIBE openipf;