-- PART E: WAREHOUSE MODEL AND TYPE 2 SCD
-- Create a separate warehouse schema to store dimension
-- and fact tables.

DROP SCHEMA IF EXISTS warehouse CASCADE;

CREATE SCHEMA warehouse;

-- DIM_INSTRUCTOR:
-- Stores instructor details and their branch history.
CREATE TABLE warehouse.dim_instructor(
    instructor_key INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    instructor_id VARCHAR(10) NOT NULL,
    instructor_name TEXT NOT NULL,
    branch TEXT NOT NULL
        CHECK (branch IN ('Kendal', 'Penrith', 'Ulverston')),
    valid_from DATE NOT NULL,
    valid_to DATE NOT NULL DEFAULT DATE '9999-12-31',
    is_current BOOLEAN NOT NULL DEFAULT TRUE,

    CONSTRAINT chk_valid_from_valid_to
        CHECK (valid_from < valid_to),

    CONSTRAINT uk_id_and_valid_from
        UNIQUE(instructor_id, valid_from)
);

-- FACT_LESSONS:
-- Stores one row per lesson, linked to the correct instructor version using instructor_key.
CREATE TABLE warehouse.fact_lessons (
    lesson_id VARCHAR(10) PRIMARY KEY,

    instructor_key INTEGER NOT NULL REFERENCES warehouse.dim_instructor(instructor_key),

    lesson_date DATE NOT NULL,

    status TEXT NOT NULL
        CHECK (status IN ('Completed', 'Cancelled', 'Missed')),

    price_gbp NUMERIC(6,2) NOT NULL
        CHECK (price_gbp >= 0 ),

    revenue_gbp NUMERIC(6,2) NOT NULL
    CHECK (
        (status = 'Cancelled' AND revenue_gbp = 0)
        OR
        (status <> 'Cancelled' AND revenue_gbp = price_gbp)
    )
);

-- E1: INITIAL INSTRUCTOR LOAD (1 SEPTEMBER SNAPSHOT)
BEGIN;
INSERT INTO warehouse.dim_instructor (instructor_id, instructor_name, branch, valid_from)
SELECT DISTINCT
    TRIM(instructor_id),
    INITCAP(TRIM(instructor_name)),
    INITCAP(TRIM(branch)),
   NULLIF( TRIM(snapshot_date), '')::DATE
FROM raw.instructors
WHERE INITCAP(TRIM(branch)) IN ('Kendal', 'Penrith', 'Ulverston')
AND NULLIF( TRIM(snapshot_date), '')::DATE IS NOT NULL
AND  NULLIF( TRIM(snapshot_date), '')::DATE = DATE '2026-09-01'
;

-- Confirm that the number of loaded instructors matches
-- the number of distinct instructors in the September
-- source snapshot.
SELECT COUNT(*)
FROM warehouse.dim_instructor;

SELECT COUNT(DISTINCT(instructor_id))
FROM raw.instructors
WHERE NULLIF( TRIM(snapshot_date), '')::DATE = DATE '2026-09-01';

-- Result: 9 instructor records loaded.
-- Source and warehouse counts match.

COMMIT;

-- E2: IDENTIFY INSTRUCTOR CHANGES (1 NOVEMBER SNAPSHOT)
-- Compare the November source snapshot with the current
-- warehouse records to identify instructors who have
-- changed branches.

SELECT *
FROM raw.instructors ri
JOIN warehouse.dim_instructor wi
ON ri.instructor_id = wi.instructor_id
WHERE wi.is_current = TRUE
AND ri.branch IS DISTINCT FROM wi.branch;

-- Result: 2 instructors (I02 and I06) have changed branches
-- between the September and November snapshots.
-- I02 moved from Kendal to Penrith, while I06 moved from Penrith to Ulverston.


-- Identify instructors appearing in the November snapshot
-- who do not yet exist in the warehouse.
SELECT DISTINCT instructor_id, snapshot_date, branch
FROM raw.instructors ri
WHERE NOT EXISTS (
    SELECT 1
    FROM warehouse.dim_instructor wi
    WHERE wi.instructor_id = TRIM(ri.instructor_id)
);
-- Result: 1 new instructor (I09) was identified in the November snapshot,
-- with Kendal as the branch.

--  E2: APPLY TYPE 2 SCD UPDATES

-- Close the previous versions of instructors whose
-- branches have changed.
-- Set valid_to to the November snapshot date and
-- is_current to FALSE.
-- The previous records are retained to preserve history.

BEGIN;
UPDATE warehouse.dim_instructor AS wi
SET valid_to = NULLIF(TRIM(ri.snapshot_date), '')::DATE,
    is_current = FALSE
FROM raw.instructors ri
WHERE ri.instructor_id = wi.instructor_id
AND NULLIF(TRIM(ri.snapshot_date), '')::DATE IS NOT NULL
AND  NULLIF(TRIM(ri.snapshot_date), '')::DATE = DATE '2026-11-01'
AND wi.is_current = TRUE
AND wi.branch IS DISTINCT FROM INITCAP(TRIM(ri.branch));

-- Confirm that the previous instructor records have
-- been closed correctly.
SELECT *
FROM warehouse.dim_instructor;

-- Insert the new versions of instructors whose branches
-- have changed, together with any newly identified
-- instructors.

INSERT INTO warehouse.dim_instructor (instructor_id, instructor_name, branch, valid_from)
SELECT DISTINCT
    TRIM(ri.instructor_id),
    INITCAP(TRIM(ri.instructor_name)),
    INITCAP(TRIM(ri.branch)),
   NULLIF( TRIM(ri.snapshot_date), '')::DATE
FROM raw.instructors ri
WHERE INITCAP(TRIM(ri.branch)) IN ('Kendal', 'Penrith', 'Ulverston')
AND NULLIF( TRIM(ri.snapshot_date), '')::DATE IS NOT NULL
AND  NULLIF( TRIM(ri.snapshot_date), '')::DATE = DATE '2026-11-01'
AND NOT EXISTS (
    SELECT 1
    FROM warehouse.dim_instructor wi
    WHERE wi.instructor_id = ri.instructor_id
    AND wi.is_current = TRUE
);

-- Confirm that the current warehouse instructor count
-- matches the number of distinct instructors in the
-- November source snapshot.
SELECT COUNT(*)
FROM warehouse.dim_instructor
WHERE is_current = TRUE;

SELECT COUNT(DISTINCT instructor_id)
FROM raw.instructors
WHERE NULLIF( TRIM(snapshot_date), '')::DATE = DATE '2026-11-01';

SELECT COUNT(*)
FROM warehouse.dim_instructor;

-- Expected result: 10 current instructor records.
-- The two changed instructors have new versions,
-- and I09 has been added.

-- Result: 12 instructor records in warehouse.dim_instructor:
-- 2 historical (old) records and 10 current records.
COMMIT;

-- E3: Load fact_lessons from the clean lessons table,
-- looking up the right instructor version by date.
BEGIN;
iNSERT INTO warehouse.fact_lessons (lesson_id, instructor_key, lesson_date, status, price_gbp, revenue_gbp)
SELECT l.lesson_id,
    i.instructor_key,
    l.lesson_date,
    l.status,
    l.price_gbp,
    CASE
        WHEN status = 'Cancelled'
            THEN 0
        ELSE price_gbp
        END AS revenue_gbp
FROM public.Lessons l
JOIN warehouse.dim_instructor i
ON l.instructor_id = i.instructor_id
AND l.lesson_date >= i.valid_from
AND l.lesson_date < i.valid_to
WHERE lesson_date >= DATE '2026-09-01'
AND lesson_date < DATE '2026-12-01';

-- Confirm that the current source lessons count and loaded warehouse count
SELECT COUNT(*)
FROM warehouse.fact_lessons;

SELECT COUNT(*)
FROM lessons
WHERE lesson_date >= DATE '2026-09-01'
AND lesson_date < DATE '2026-12-01';

-- 243 rows in both tables, rows match.

COMMIT;

-- E4: Write one check that compares clean lessons with fact_lessons on row count and revenue, and shows PASS or FAIL
WITH source_summary AS (
    SELECT COUNT(*) AS source_count,
        SUM(price_gbp) FILTER(WHERE status <> 'Cancelled') AS source_revenue
    FROM public.lessons
    WHERE lesson_date >= DATE '2026-09-01'
    AND lesson_date < DATE '2026-12-01'
),
fact_summary AS (
    SELECT COUNT(*) AS fact_count,
    SUM(revenue_gbp) AS fact_revenue
    FROM warehouse.fact_lessons
)
SELECT
    ss.source_count,
    ss.source_revenue,
    fs.fact_count,
    fs.fact_revenue,
    CASE
        WHEN ss.source_count = fs.fact_count
        AND
        ss.source_revenue = fs.fact_revenue
        THEN 'PASS'
        ELSE 'FAIL'
        END AS status
FROM source_summary ss
CROSS JOIN fact_summary fs;
-- Result: PASS. All 243 cleaned lessons were loaded into fact_lessons.
-- Source revenue and fact table revenue both match at £10,950.00.
-- This confirms that the lesson counts and revenue reconcile successfully.

-- -- E5: Revenue by the branch each instructor worked at when the lesson happened
SELECT
    d.branch,
    SUM(f.revenue_gbp) AS revenue_gbp
FROM warehouse.fact_lessons AS f
JOIN warehouse.dim_instructor AS d
    ON d.instructor_key = f.instructor_key
GROUP BY d.branch
ORDER BY d.branch;
-- Result: Kendal 3,780.00, Penrith 4,307.00, Ulverston 2,863.00.
-- Kendal is 1,116.00 higher than in D1 (2,664.00) because Omar Siddiqui's
-- lessons before 1 November count for Kendal here, and for Penrith in D1.
