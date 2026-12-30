-- F1:
EXPLAIN ANALYZE SELECT COUNT(*) AS lessons, SUM(price_gbp) AS total_gbp
FROM raw.lessons_big
WHERE instructor_id = 'I042'
  AND lesson_date >= DATE '2026-01-01'
  AND lesson_date <  DATE '2026-04-01';
-- Scan type: Parallel Sequential Scan.
-- PostgreSQL scanned the lessons_big table using 3 processes
-- (1 main process and 2 parallel workers).
-- It removed 499,876 rows that did not match the filter.
-- Execution Time: 43.545 ms.

-- F2: Create one index that helps this query, run it again, and comment the new scan type and time.
CREATE INDEX idx_lessons_big_instructor_date
ON raw.lessons_big(instructor_id, lesson_date);

EXPLAIN ANALYZE SELECT COUNT(*) AS lessons, SUM(price_gbp) AS total_gbp
FROM raw.lessons_big
WHERE instructor_id = 'I042'
  AND lesson_date >= DATE '2026-01-01'
  AND lesson_date <  DATE '2026-04-01';
-- Scan type: Bitmap Heap Scan.
-- PostgreSQL used the composite index idx_lessons_big_instructor_date
-- to find matching instructor IDs and lesson dates.
-- 124 matching rows were returned.
-- Execution Time: 0.819 ms.
-- Performance improved significantly from 43.545 ms to 0.819 ms.

-- instructor_id comes first because it uses an equality condition (=).
-- lesson_date comes second because it uses a date range condition.
-- This allows PostgreSQL to narrow down the instructor's records
-- before filtering them by date.
