BEGIN;
DELETE FROM lessons;
DELETE FROM learners;
DELETE FROM instructors;

-- Loading cleaned learner records
INSERT INTO learners (
    learner_id,
    learner_name,
    phone,
    transmission,
    joined_date
)
SELECT
    TRIM(learner_id),
    INITCAP(TRIM(learner_name)),
    NULLIF(TRIM(phone), ''),
    INITCAP(TRIM(transmission)),
    NULLIF(TRIM(joined_date), '')::DATE
FROM raw.learners
ON CONFLICT (learner_id) DO NOTHING;

-- Confirming the number of learners loaded
SELECT COUNT(*) FROM learners;

-- Loading the latest instructor snapshot (1 November 2026)
INSERT INTO instructors (
    instructor_id,
    instructor_name,
    branch
)
SELECT
    TRIM(instructor_id),
    INITCAP(TRIM(instructor_name)),
    INITCAP(TRIM(branch))
FROM raw.instructors
WHERE NULLIF(TRIM(snapshot_date), '')::DATE = DATE '2026-11-01'
ON CONFLICT (instructor_id) DO NOTHING;

-- Confirming the number of instructors loaded
SELECT COUNT(*) FROM instructors;

-- Loading cleaned lesson records and keeping the latest export
WITH ranked_lessons AS (
    SELECT *,
        ROW_NUMBER() OVER(PARTITION BY TRIM(lesson_id)
        ORDER BY NULLIF(TRIM(exported_at), '')::TIMESTAMP DESC,
        export_row DESC) AS row_num
    FROM raw.lessons
)

INSERT INTO lessons (
    lesson_id,
    learner_id,
    instructor_id,
    lesson_date,
    duration_hours,
    status,
    price_gbp,
    rating)

SELECT
    TRIM(rln.lesson_id),
    TRIM(rln.learner_id),
    TRIM(rln.instructor_id),
    NULLIF(TRIM(rln.lesson_date), '')::DATE,
    NULLIF(TRIM(rln.duration_hours), '')::NUMERIC,
    INITCAP(TRIM(rln.status)),
    NULLIF(REPLACE(TRIM(rln.price_gbp), '£', ''), '')::NUMERIC,
    CASE
        WHEN NULLIF(TRIM(rln.rating), '')::SMALLINT BETWEEN 1 AND 5
        THEN NULLIF(TRIM(rln.rating), '')::SMALLINT
        ELSE NULL
        END
FROM ranked_lessons rln
WHERE rln.row_num = 1
    AND NULLIF(TRIM(rln.lesson_date), '')::DATE IS NOT NULL
    AND NULLIF(TRIM(rln.lesson_date), '')::DATE >= DATE '2026-09-01'
    AND NULLIF(TRIM(rln.lesson_date), '')::DATE < DATE '2026-12-01'
    AND NULLIF(TRIM(rln.duration_hours), '')::NUMERIC > 0
    AND INITCAP(TRIM(rln.status)) IN ('Completed', 'Cancelled', 'Missed')
    AND NULLIF(REPLACE(TRIM(rln.price_gbp), '£', ''), '')::NUMERIC IS NOT NULL
    AND NULLIF(REPLACE(TRIM(rln.price_gbp), '£', ''), '')::NUMERIC >= 0

    AND EXISTS (
        SELECT 1
        FROM raw.learners rl
        WHERE TRIM(rl.learner_id) = TRIM(rln.learner_id)
    )

    AND EXISTS (
        SELECT 1
        FROM raw.instructors i
        WHERE TRIM(i.instructor_id) = TRIM(rln.instructor_id)
    )
ON CONFLICT (lesson_id) DO NOTHING;

-- Comparing eligible distinct source lessons with the loaded lessons

SELECT COUNT(DISTINCT rln.lesson_id)
FROM raw.lessons rln
WHERE NULLIF(TRIM(rln.lesson_date), '')::DATE IS NOT NULL
 AND NULLIF(TRIM(rln.lesson_date), '')::DATE >= DATE '2026-09-01'
    AND NULLIF(TRIM(rln.lesson_date), '')::DATE < DATE '2026-12-01'
    AND NULLIF(TRIM(rln.duration_hours), '')::NUMERIC > 0
    AND INITCAP(TRIM(rln.status)) IN ('Completed', 'Cancelled', 'Missed')
    AND NULLIF(REPLACE(TRIM(rln.price_gbp), '£', ''), '')::NUMERIC IS NOT NULL
    AND NULLIF(REPLACE(TRIM(rln.price_gbp), '£', ''), '')::NUMERIC >= 0
AND EXISTS (
        SELECT 1
        FROM raw.learners rl
        WHERE TRIM(rl.learner_id) = TRIM(rln.learner_id)
    )

    AND EXISTS (
        SELECT 1
        FROM raw.instructors i
        WHERE TRIM(i.instructor_id) = TRIM(rln.instructor_id)
    );


SELECT COUNT(*) FROM lessons;

COMMIT;

-- C4: Lessons left out and reasons
SELECT DISTINCT
    TRIM(rln.lesson_id) AS lesson_id,
    CASE
        WHEN NULLIF(REPLACE(TRIM(rln.price_gbp), '£', ''), '') IS NULL
            THEN 'Blank price'

        WHEN NULLIF(REPLACE(TRIM(rln.price_gbp), '£', ''), '')::NUMERIC < 0
            THEN 'Negative price'

        WHEN NULLIF(TRIM(rln.lesson_date), '')::DATE < DATE '2026-09-01'
          OR NULLIF(TRIM(rln.lesson_date), '')::DATE >= DATE '2026-12-01'
            THEN 'Lesson date outside September-November 2026'

        WHEN NOT EXISTS (
            SELECT 1
            FROM raw.learners rl
            WHERE TRIM(rl.learner_id) = TRIM(rln.learner_id)
        )
            THEN 'Unknown learner ID'

        WHEN NOT EXISTS (
            SELECT 1
            FROM instructors i
            WHERE i.instructor_id = TRIM(rln.instructor_id)
        )
            THEN 'Unknown instructor ID'

    END AS reason

FROM raw.lessons rln
LEFT JOIN lessons l
    ON l.lesson_id = TRIM(rln.lesson_id)
WHERE l.lesson_id IS NULL
ORDER BY lesson_id;
-- Result: 7 lessons were excluded:
-- T0244 and T0245 had negative prices.
-- T0246 and T0247 had blank prices.
-- T0248 and T0249 had unknown learner IDs.
-- T0250 had a lesson date outside September-November 2026.


