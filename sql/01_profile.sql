-- B1: How many rows does raw.lessons have, and how many different lesson_id values?
SELECT COUNT(*) AS rows_count
FROM raw.lessons;
-- Result: raw.lessons contains 259 rows

SELECT COUNT(DISTINCT lesson_id) AS distinct_lessons
FROM raw.lessons;
-- Result: There are 250 distinct lesson ids in raw.lessons

-- B2: Which lesson_id values appear more than once?
SELECT TRIM(lesson_id) AS lesson_id,
    COUNT(*) AS copies
FROM raw.lessons
GROUP BY TRIM(lesson_id)
HAVING COUNT(*) > 1;
-- Result: 9 lesson IDs have duplicate records:
-- T0057, T0074, T0082, T0048, T0028,
-- T0031, T0090, T0114 and T0185.

-- B3: List every raw status value with its count. What needs cleaning?
SELECT status,
    COUNT(*) AS counts
FROM raw.lessons
GROUP BY status;
-- Result: 9 different raw status values were found.
-- The statuses contain inconsistent capitalisation and leading/trailing spaces.
-- They need cleaning to standardise them as Completed, Cancelled and Missed.

-- B4: Which lessons have a learner who isn't in raw.learners? Run it with and without TRIM. Why are the two answers different?
SELECT  ls.lesson_id,
    ls.learner_id
FROM raw.lessons ls
WHERE NOT EXISTS (
    SELECT 1
    FROM raw.learners lr
    WHERE lr.learner_id = ls.learner_id
);
-- Result: 12 rows returned. Several learner IDs appear to be missing
-- because of leading or trailing spaces.

SELECT TRIM(ls.learner_id)
FROM raw.lessons ls
WHERE NOT EXISTS (
    SELECT 1
    FROM raw.learners lr
    WHERE TRIM(lr.learner_id) = TRIM(ls.learner_id)
);
-- Result: 2 rows returned (L099 and L104).
-- TRIM removes leading and trailing spaces, allowing IDs that differ
-- only by spaces to match the learner records.

-- Why are the results different?
-- For example, the raw data might contain:
-- L021 in the learners table.
-- L021  in the lessons table.
-- Without TRIM(), PostgreSQL treats them as different values.
-- With TRIM(), both become L021 and match.

-- B5: In one query, count the blank prices, the negative prices,
-- the ratings outside 1 to 5 (not counting blanks), and the dates outside September to
-- November.
-- B5: How many blank prices, negative prices, invalid ratings
-- and dates outside September to November are there?

SELECT
    COUNT(*) FILTER (
        WHERE TRIM(price_gbp) = ''
    ) AS blank_prices,

    COUNT(*) FILTER (
        WHERE NULLIF(REPLACE(TRIM(price_gbp), '£', ''), '')::NUMERIC < 0
    ) AS negative_prices,

    COUNT(*) FILTER (
        WHERE NULLIF(TRIM(rating), '') IS NOT NULL
        AND (
            NULLIF(TRIM(rating), '')::NUMERIC < 1
            OR NULLIF(TRIM(rating), '')::NUMERIC > 5
        )
    ) AS bad_ratings,

    COUNT(*) FILTER (
        WHERE NULLIF(TRIM(lesson_date), '')::DATE < DATE '2026-09-01'
        OR NULLIF(TRIM(lesson_date), '')::DATE >= DATE '2026-12-01'
    ) AS outside_dates

FROM raw.lessons;
-- Result: 2 blank prices, 2 negative prices,
-- 2 invalid ratings and 1 lesson outside September–November.
-- Lesson T0250 has an unusual date of 2062-10-14.
