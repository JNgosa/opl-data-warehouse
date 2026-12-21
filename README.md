# OpenIPF powerlifting data warehouse

An end-to-end ELT project that turns 1.5 million powerlifting results from the OpenIPF dataset into a layered MySQL data warehouse, with both a **star schema** and a **snowflake schema**, validated at every layer and connected live to **Power BI** and **Excel**.

> **Status:** Phase 1 complete (manual load, both models built and tested). Phase 2 (automated refresh with Python) is planned.

---

## Contents

- [OpenIPF powerlifting data warehouse](#openipf-powerlifting-data-warehouse)
  - [Contents](#contents)
  - [Why I built this](#why-i-built-this)
  - [What this project shows](#what-this-project-shows)
  - [Architecture](#architecture)
  - [Tech stack](#tech-stack)
  - [Dataset](#dataset)
  - [Repository structure](#repository-structure)
  - [How to run it](#how-to-run-it)
  - [Data model: star schema](#data-model-star-schema)
  - [Data model: snowflake schema](#data-model-snowflake-schema)
  - [Star vs snowflake](#star-vs-snowflake)
  - [Data quality and validation](#data-quality-and-validation)
    - [Load and staging](#load-and-staging)
    - [Star schema](#star-schema)
    - [Snowflake schema](#snowflake-schema)
    - [Issues found and fixed](#issues-found-and-fixed)
  - [BI connectivity](#bi-connectivity)
  - [What I learned](#what-i-learned)
  - [Roadmap](#roadmap)

---

## Why I built this

I wanted a data source that didn't depend on juggling multiple CSV files for my analysis projects. Phase 1 builds that source as a MySQL warehouse; Phase 2 will automate it with a Python script that downloads the latest export, reloads it and rebuilds the models.

I chose this dataset because powerlifting is one of my hobbies and I've been lifting for 10 years. That domain knowledge means I can spot abnormalities in the data when I analyse it.

## What this project shows

- **ELT pipeline design:** raw → staging → presentation layers, every script re-runnable (idempotent)
- **Dimensional modelling:** a Kimball-style star schema and a normalised snowflake schema built from the same staging data
- **Data cleansing in SQL:** type casting, NULL handling, standardisation, exact-match collation
- **Data quality:** row-count reconciliation, completeness, format, uniqueness and orphan checks after every step
- **Warehouse techniques:** surrogate keys, unknown members, hash keys, foreign keys, role-playing dimensions
- **Performance comparison:** the same question benchmarked on both models
- **BI integration:** Power BI and the Excel Data Model reading the warehouse directly

## Architecture

```mermaid
flowchart TD
    A[OpenIPF CSV<br/>313 MB, 42 columns] -->|LOAD DATA LOCAL INFILE| B[opl_raw<br/>exact copy, all text]
    B -->|clean and cast with SQL| C[opl_staging<br/>typed, trimmed, NULLs, standardised]
    C --> D[opl_dw_star<br/>1 fact + 7 dimensions]
    C --> E[opl_dw_snowflake<br/>1 fact + 15 dimensions]
    D --> F[Power BI and Excel]
    E -.->|comparison only| F
```

| Layer | Schema | Purpose |
|---|---|---|
| Raw | `opl_raw` | The CSV exactly as downloaded, every column stored as text, plus lineage columns (`raw_id`, `source_file`, `loaded_at`) |
| Staging | `opl_staging` | Proper data types, blanks to NULL, snake_case names, standardised values |
| Presentation | `opl_dw_star` | Star schema used for reporting |
| Presentation | `opl_dw_snowflake` | Snowflake schema built for comparison |

## Tech stack

| Tool | Used for |
|---|---|
| MySQL 8 | Database server and all transformations |
| MySQL Workbench | Running scripts and bulk loading |
| VS Code | Editing scripts |
| Git and GitHub Desktop | Version control |
| Power BI Desktop | Data model and visuals (MySQL Connector/NET 8.2.0) |
| Excel | Data Model and PivotTables |

## Dataset

- **Source:** [OpenIPF](https://www.openipf.org/) bulk CSV export from the OpenPowerlifting project
- **Export used:** `openipf-2026-09-19` (meets from 1966-02-27 to 2026-09-13)
- **Size:** 313 MB, 42 columns, **1,524,575 rows**
- **Grain:** one row per lifter per meet entry
- The CSV is not committed (see `.gitignore`). Download it from the source and place it in `data/`.

## Repository structure

```
opl-data-warehouse/
├── data/                       ← CSV goes here (not tracked)
├── docs/images/                ← model diagrams and validation screenshots
├── powerbi/                    ← Power BI templates (.pbit, no data)
└── sql/
    ├── shared/                 ← used by both models
    │   ├── 00_server_setup.sql
    │   ├── 01_create_schemas.sql
    │   ├── 02_raw_tables.sql
    │   ├── 03_load_raw.sql
    │   ├── 04_staging.sql
    │   └── 99_validation_checks.sql
    ├── star_schema/
    │   ├── 05_star_dim_date.sql
    │   ├── 06_star_dim_lookups.sql
    │   ├── 07_star_dim_lifter.sql
    │   ├── 08_star_dim_meet.sql
    │   └── 09_star_fact_result.sql
    └── snowflake_schema/
        ├── 10_snow_dim_date.sql
        ├── 11_snow_dim_geography.sql
        ├── 12_snow_dim_federation.sql
        ├── 13_snow_dim_meet.sql
        ├── 14_snow_dim_lifter.sql
        ├── 15_snow_dim_lookups.sql
        ├── 16_snow_fact_result.sql
        └── 17_compare_star_vs_snowflake.sql
```

## How to run it

**Prerequisites:** MySQL 8, MySQL Workbench, the OpenIPF CSV in `data/`.

1. **One-off setup** (as root): run `00_server_setup.sql` to enable `local_infile`, then `01_create_schemas.sql`.
2. In Workbench, add `OPT_LOCAL_INFILE=1` to the connection's **Advanced → Others** box, and set **Preferences → SQL Editor → DBMS connection read timeout** to `600`.
3. Update the file path and name in `03_load_raw.sql` to match your CSV.
4. Run the scripts in number order:

| Step | Scripts | Notes |
|---|---|---|
| Load | `02` → `03` | `03` must run in Workbench (needs local file access) |
| Clean | `04` | About a minute |
| Star | `05` → `09` | `09` takes a few minutes |
| Snowflake | `10` → `16` | Parents before children; `16` takes a few minutes |
| Compare | `17` | Read-only benchmark |

Every script drops and rebuilds its own tables, so any step can be re-run safely. After a new export, run `03` onwards.

## Data model: star schema

![Star schema data model in Power BI](docs/images/star_schema_model.png)

| Table | Rows | Grain / notes |
|---|---|---|
| `fact_result` | 1,524,575 | One row per lifter per meet entry: attempts, best lifts, total, place, scores |
| `dim_lifter` | 439,631 | One row per lifter; names compared exactly (`utf8mb4_bin`) |
| `dim_meet` | 28,588 | One row per meet, identified by a SHA-256 hash of six columns |
| `dim_date` | 22,280 | One row per day, 1966-01-01 to 2026-12-31, no gaps |
| `dim_division` | 1,121 | Federation division names |
| `dim_weight_class` | 239 | With numeric limit and sort order (`120` before `120+`) |
| `dim_event` | 8 | Event codes with plain-English descriptions |
| `dim_equipment` | 4 | Raw, Single-ply, Wraps, Unknown |

**Design decisions**

- **Unknown members:** every dimension has a key `-1` row, so fact rows with a missing value are kept instead of dropped.
- **Meet hash key:** the CSV has no meet ID, so federation, date, name, country, state and town are hashed with `SHA2` into one indexed join column.
- **Exact-match lifter names:** the default collation treats `José` and `Jose` as equal; `utf8mb4_bin` keeps different people separate.
- **Derived columns:** `place_number` and `result_status` split the mixed `Place` field (numbers and DQ/DD/G/NS codes).
- **Foreign keys** on every dimension key, which Power BI used to detect relationships automatically.

## Data model: snowflake schema

![Snowflake schema data model in Power BI](docs/images/snowflake_schema_model.png)

The snowflake keeps the same fact table and grain, but normalises four dimensions into hierarchies:

| Star dimension | Snowflake hierarchy |
|---|---|
| `dim_date` | `dim_year` → `dim_month` → `dim_date` |
| `dim_meet` (location) | `dim_country` → `dim_state` → `dim_town` → `dim_meet` |
| `dim_meet` (federation) | `dim_parent_federation` → `dim_federation` → `dim_meet` |
| `dim_equipment` | `dim_equipment_category` → `dim_equipment` |

**Design decisions**

- **Placeholder rows** (`[No state]`, `[No town]`) keep every chain unbroken, so meets with missing locations still reach their country.
- **Composite natural keys:** a state is unique only within its country; a town only within its state.
- **Role-playing dimension:** `dim_country` serves as the meet's country, the lifter's home country, and the lifter's country at the meet. In Power BI a second copy (`dim_lifter_country`) gives each role its own active path.

## Star vs snowflake

Both models hold identical data (same row count, and `total_kg` sums to 583,841,019.52 in both). The same question, "Raw results per meet country, top 10", was run on each:

| Measure | Star | Snowflake |
|---|---|---|
| Tables | 8 | 16 |
| Joins for this question | 2 | 5 |
| Query time | **3.5 s** | **9.0 s** (about 2.6× slower) |
| Power BI relationships | 6, all active | 17, plus an inactive link and a duplicated country table |

**Conclusion:** the snowflake stores each value once and enforces hierarchies, but costs more joins, slower queries and ambiguous paths in Power BI. The **star schema is used for reporting**.

I chose the star schema for this project's reports because it runs much faster. In the snowflake's Power BI model, some relationships didn't work as loaded: they had to be changed, and some had to be left inactive.

## Data quality and validation

Every script ends with checks, and every result below was verified before moving on. Screenshots are in [`docs/images/validation/`](docs/images/validation/).

### Load and staging

| Check | Result | Evidence |
|---|---|---|
| Rows loaded from CSV | 1,524,575 | [screenshot](docs/images/validation/01_raw_rows_loaded.png) |
| Load warnings | None | [screenshot](docs/images/validation/02_raw_load_no_warnings.png) |
| Columns aligned correctly | Yes | [screenshot](docs/images/validation/03_raw_sample_rows.png) |
| Hidden line-ending characters (`\r`) | None: `Sanctioned` lengths only 3 (Yes) and 2 (No) | [screenshot](docs/images/validation/04_line_ending_check.png) |
| Raw vs staging row count | 1,524,575 = 1,524,575 | [screenshot](docs/images/validation/05_staging_row_counts.png) |
| Date range | 1966-02-27 to 2026-09-13 | [screenshot](docs/images/validation/06_staging_date_range.png) |
| Missing values | 0 dates, 0 sex, 15,414 bodyweights, 78,636 totals (bomb-outs and DQs: expected) | [screenshot](docs/images/validation/07_staging_missing_values.png) |

### Star schema

| Check | Result | Evidence |
|---|---|---|
| Date dimension | 22,280 days, no gaps | [screenshot](docs/images/validation/09_star_dim_date.png) |
| Lookup dimensions | 4 / 8 / 1,121 / 239 rows | [screenshot](docs/images/validation/10_star_lookup_counts.png) |
| Lifters | 439,631 = 439,630 distinct names + Unknown | [screenshot](docs/images/validation/11_star_lifter_collation.png) |
| Meets | 28,587 meets; largest has 1,475 entries (hash not over-grouping) | [screenshot](docs/images/validation/12_star_meet_sanity.png) |
| Fact rows and unknown keys | 1,524,575; 0 unknown lifters or meets | [screenshot](docs/images/validation/13_star_fact_unknown_keys.png) |
| Unknown keys match source NULLs | 1,209 divisions and 17,339 weight classes in both | [screenshot](docs/images/validation/14_star_nulls_match_unknowns.png) |

### Snowflake schema

| Check | Result | Evidence |
|---|---|---|
| Date hierarchy | 61 years, 732 months, 22,280 days, all linked to a year | [screenshot](docs/images/validation/17_snow_date_hierarchy.png) |
| Geography | 165 countries, 340 states, 4,920 towns, 0 unmatched locations | [screenshot](docs/images/validation/18_snow_geography.png) |
| Federations | 119 federations, 0 changed parent over time | [screenshot](docs/images/validation/19_snow_federations.png) |
| Lifters | 439,631 in both models; 7,939 with no country in both | [screenshot](docs/images/validation/21_snow_lifters.png) |
| Lookups | Counts match the star exactly | [screenshot](docs/images/validation/22_snow_lookups.png) |
| Fact table vs star | Same rows and same `total_kg` sum | [screenshot](docs/images/validation/23_snow_vs_star_fact.png) |

### Issues found and fixed

| Issue | How it was found | Fix |
|---|---|---|
| Weight classes written as `-74`, `-93`, `-90` (IPF notation for "up to 74 kg") and a lone `+` | `REGEXP` format check after a casting error ([screenshot](docs/images/validation/08_weight_class_format_issue.png)) | Standardised in staging; lone `+` kept as open-ended with no limit |
| Default collation would merge two different lifters | Distinct names: 439,630 exact vs 439,629 default | `utf8mb4_bin` on lifter names |
| A real lifter named "Unknown" clashed with the placeholder | Duplicate key error on insert | Placeholder renamed `[Unknown]` |
| Snowflake Unknown meet silently not created | Meet count 28,587 vs 28,588 ([screenshot](docs/images/validation/20_snow_meet_missing_unknown.png)) | Created the missing placeholder state under `[Unknown]` |
| Ambiguous path to `dim_country` in Power BI | Power BI refused to activate the relationship | Separate `dim_lifter_country` table for the lifter role |

## BI connectivity

**Power BI** connects to `opl_dw_star` in Import mode and detected all six relationships from the foreign keys.

![Power BI test visuals](docs/images/validation/15_powerbi_star_test.png)

- A slicer on equipment filters a card and a line chart (Raw = 815,743 results).
- The line chart shows the sport's growth after 2010, the COVID drop in 2020 and the recovery to a peak in 2025.

**Excel** loads the fact and equipment tables into the Data Model (the fact table exceeds a worksheet's ~1.05M row limit). A PivotTable gave Raw 53.51%, Single-ply 46.30%, Wraps 0.19%, matching SQL. ([screenshot](docs/images/validation/16_excel_pivot_equipment_share.png))

**Snowflake role check:** England as meet country = 55,155 results; England as lifter country = 64,442. ([meet country](docs/images/validation/26_powerbi_meet_country_england.png), [lifter country](docs/images/validation/25_powerbi_lifter_country_england.png))

## What I learned

**The biggest surprise** was how much work goes into the ELT process and setting up a data warehouse, including running validity checks every time data is inserted into a table.

**The hardest parts:**

- **Connecting MySQL to Power BI and Excel.** I was tired of using CSV files for analysis projects, so getting a live connection working was the goal. Power BI only recognised MySQL Connector/NET once I installed version 8.2.0.
- **MySQL Workbench timeouts.** Long inserts kept failing after 30 seconds, and the fix was buried in the settings (the DBMS connection read timeout).
- **Keeping everything in one application.** I tried to get VS Code to show query outputs the way Workbench does, but couldn't make it reliable, so I went back to Workbench, where results show consistently.

## Roadmap

- [x] Phase 1: raw, staging, star and snowflake schemas, validated
- [x] Power BI and Excel connected to the warehouse
- [ ] Power BI report on the star schema
- [ ] Phase 2: Python script to download the latest export, reload and rebuild, with a `load_log` table and a schedule
- [ ] Excel analysis with Power Pivot measures

---

**Author:** Joe Ngosa · [GitHub](https://github.com/JNgosa) · [LinkedIn](https://www.linkedin.com/in/joengosa)
