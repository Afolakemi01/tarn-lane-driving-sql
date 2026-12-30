# Tarn Lane Driving School: Lesson Data Warehouse

A PostgreSQL project that turns messy booking exports into a constrained relational database and a star schema with historical branch tracking.

Tarn Lane is a fictional driving school with branches in Kendal, Penrith and Ulverston. All data is synthetic.

## Problem

The school is replacing its booking system. Its exports contain duplicate lessons, mixed status values, invalid prices and learner IDs that don't match any learner. The operations manager needs:

- a reliable database built from the exports
- a list of the lessons that could not be loaded, with reasons
- revenue, attendance and retention figures for September to November 2026
- revenue by branch, both as instructors are placed today and as they were when each lesson took place

## Architecture

```mermaid
flowchart LR
    A[raw schema<br/>text exports] --> B[Profiling]
    B --> C[Clean tables<br/>learners, instructors, lessons]
    C --> D[Business reports]
    C --> E[warehouse schema<br/>dim_instructor, fact_lessons]
    A --> E
    E --> F[Reconciliation and<br/>historical reports]
```

The entity-relationship diagram, grain and normalisation notes are in [docs/data_model.md](docs/data_model.md).

## Repository structure

| File | Purpose |
|---|---|
| `sql/00_setup.sql` | Creates the raw schema and loads the exports |
| `sql/01_profile.sql` | Profiles the raw data |
| `sql/02_model.sql` | Creates the clean tables and constraints |
| `sql/03_load.sql` | Cleans and loads the data in one transaction, and lists excluded lessons |
| `sql/04_report.sql` | Answers the business questions |
| `sql/05_warehouse.sql` | Builds and loads the star schema, then reconciles it |
| `sql/06_performance.sql` | Measures a query before and after indexing |
| `docs/data_model.md` | Data model documentation |

## Data quality

The raw lesson export holds 259 rows for 250 distinct lessons. After cleaning, 243 lessons were loaded.

| Issue | Count | Treatment |
|---|---|---|
| Lessons exported more than once | 9 | Latest export kept, with `export_row` as the tie-breaker |
| Negative price | 2 | Excluded and reported |
| Blank price | 2 | Excluded and reported |
| Unknown learner | 2 | Excluded and reported |
| Date outside the reporting period | 1 | Excluded and reported |
| Rating outside 1 to 5 | 2 | Lesson kept, rating set to NULL |
| Inconsistent spacing or capitals | Various | Standardised with `TRIM` and `INITCAP` |

## Key design decisions

- **Rerunnable load.** The clean tables are emptied and reloaded inside a single transaction. A failure rolls everything back, and running the load twice gives the same result.
- **Rules enforced by the database.** Primary keys, foreign keys and CHECK constraints protect statuses, prices, ratings and dates.
- **Type 2 history.** Two instructors changed branch on 1 November 2026. `dim_instructor` keeps a row for each version, with `valid_from`, `valid_to` and `is_current`.
- **History resolved at load time.** Each row in `fact_lessons` stores the key of the instructor version that was valid on the lesson date, so historical reports need only a simple join.
- **Reconciliation.** One check compares lesson count and revenue between the clean table and the fact table, and returns `PASS` or `FAIL`. Both hold 243 lessons and £10,950.00.

## Findings

Revenue includes completed and missed lessons. Cancelled lessons are not charged.

| Month | Revenue | Change |
|---|---|---|
| September 2026 | £3,593.00 | n/a |
| October 2026 | £4,012.00 | +£419.00 (+11.7%) |
| November 2026 | £3,345.00 | -£667.00 (-16.6%) |

- **Learners who may be leaving:** 8 learners completed a lesson in October but none in November.
- **Learners who never booked:** 3 learners signed up without booking a lesson.
- **Missed lessons:** 4 of the 10 instructors had missed lessons in November, 7 lessons in total.
- **Highest-earning instructor:** Marek Nowicki in Penrith, with £1,836.00 over the three months.

**Revenue by branch, today's placement against placement at the time of the lesson:**

| Branch | By current branch | By branch at lesson date |
|---|---|---|
| Kendal | £2,664.00 | £3,780.00 |
| Penrith | £4,443.00 | £4,307.00 |
| Ulverston | £3,843.00 | £2,863.00 |

Using current placement alone understates Kendal by £1,116.00, because one instructor's earlier lessons move with him to Penrith.

## Performance

A composite index on `(instructor_id, lesson_date)` was tested on a 500,000-row table.

| | Scan type | Execution time |
|---|---|---|
| Before | Parallel Seq Scan | 43.545 ms |
| After | Bitmap Heap Scan using the index | 0.819 ms |

`instructor_id` comes first because the query filters it by equality. `lesson_date` follows because it is filtered by range.

## How to run

Requires PostgreSQL.

```bash
createdb tarn_lane
psql -d tarn_lane -v ON_ERROR_STOP=1 -f sql/00_setup.sql
psql -d tarn_lane -v ON_ERROR_STOP=1 -f sql/01_profile.sql
psql -d tarn_lane -v ON_ERROR_STOP=1 -f sql/02_model.sql
psql -d tarn_lane -v ON_ERROR_STOP=1 -f sql/03_load.sql
psql -d tarn_lane -v ON_ERROR_STOP=1 -f sql/04_report.sql
psql -d tarn_lane -v ON_ERROR_STOP=1 -f sql/05_warehouse.sql
psql -d tarn_lane -v ON_ERROR_STOP=1 -f sql/06_performance.sql
```

To repeat the performance test, run `00_setup.sql` again first. It rebuilds the test table without the index.

## Limitations and future improvements

- The lesson date constraint covers this reporting period only and would need widening for later months.
- The warehouse script rebuilds the schema on every run. A scheduled version would apply only new snapshots.
- A date dimension would support reporting by week, quarter or school holiday.
