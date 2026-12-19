/*
03_load_raw.sql
Purpose : Load the OpenIPF CSV into opl_raw.openipf, unchanged.
Run     : In MySQL Workbench (needs OPT_LOCAL_INFILE=1 on the connection).
          Safe to re-run: the table is emptied first.
Update  : Change the file path and source_file name when using a newer export.
*/

USE opl_raw;                                         -- work inside the raw schema

TRUNCATE TABLE openipf;                              -- empty the table so re-running doesn't duplicate rows

LOAD DATA LOCAL INFILE
    'F:/Projects/opl-data-warehouse/data/openipf-2026-09-19-ed07773f.csv'  
INTO TABLE openipf
CHARACTER SET utf8mb4                                -- read the file as UTF-8 so accented names load correctly
FIELDS TERMINATED BY ','                             -- columns are separated by commas
       OPTIONALLY ENCLOSED BY '"'                    -- some values may be wrapped in quotes
LINES  TERMINATED BY '\n'                            -- each row ends with a newline
IGNORE 1 LINES                                       -- skip the header row
(                                                    -- map CSV columns, in file order, to table columns
    Name, Sex, Event, Equipment, Age, AgeClass, BirthYearClass, Division,
    BodyweightKg, WeightClassKg,
    Squat1Kg, Squat2Kg, Squat3Kg, Squat4Kg, Best3SquatKg,
    Bench1Kg, Bench2Kg, Bench3Kg, Bench4Kg, Best3BenchKg,
    Deadlift1Kg, Deadlift2Kg, Deadlift3Kg, Deadlift4Kg, Best3DeadliftKg,
    TotalKg, Place, Dots, Wilks, Glossbrenner, Goodlift, Tested,
    Country, State, Federation, ParentFederation,
    Date, MeetCountry, MeetState, MeetTown, MeetName, Sanctioned
)
SET source_file = 'openipf-2026-09-19-ed07773f.csv'; -- record which file each row came from (loaded_at fills itself)

-- Check 1: how many rows loaded
SELECT COUNT(*) AS rows_loaded FROM openipf;

-- Check 2: any problems during the load (wrong column counts, truncated values)
SHOW WARNINGS LIMIT 20;

-- Check 3: look at a few rows to make sure columns lined up correctly
SELECT * FROM openipf LIMIT 10;