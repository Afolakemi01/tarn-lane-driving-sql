-- D1: How much did each branch bring in each month?
SELECT DATE_TRUNC('month', l.lesson_date)::DATE AS month_start,
    i.branch,
    COUNT(*) AS charged_lessons,
    SUM(l.price_gbp) AS revenue_gbp
FROM lessons l
JOIN instructors i
ON i.instructor_id = l.instructor_id
WHERE l.status <> 'Cancelled'
GROUP BY DATE_TRUNC('month', l.lesson_date)::DATE, i.branch
ORDER BY DATE_TRUNC('month', l.lesson_date)::DATE, branch;
-- Result: 9 rows returned, showing the number of charged lessons
-- and total revenue for each branch across September, October
-- and November 2026.
-- Cancelled lessons were excluded; completed and missed lessons
-- were included.

-- D2: How many missed lessons did every instructor have in November? Include the ones with none.
SELECT
    i.instructor_name,
    COUNT(l.lesson_id) AS missed_lessons
FROM instructors i
LEFT JOIN lessons l
    ON i.instructor_id = l.instructor_id
    AND l.status = 'Missed'
    AND l.lesson_date >= DATE '2026-11-01'
    AND l.lesson_date < DATE '2026-12-01'
GROUP BY i.instructor_id, i.instructor_name
ORDER BY missed_lessons DESC, instructor_name;
-- Result: 10 instructors returned.
-- 4 instructors had missed lessons in November, while 6 had none.

-- D3: Which learners signed up but have never booked a lesson?
SELECT l.learner_id,
    l.learner_name,
    COALESCE(l.phone, 'No phone') AS contact_phone,
    l.joined_date
FROM learners l
WHERE NOT EXISTS (
    SELECT 1
    FROM lessons ln
    WHERE ln.learner_id = l.learner_id
)
ORDER BY joined_date;
-- Result: 3 learners (L036, l029, l012) have signed up but have never booked a lesson.

-- D4: Who are the top two instructors by revenue in each branch, over the three months?
-- DENSE_RANK ensures tied instructors receive the same rank without skipping the next rank.
WITH instructor_summary AS (
    SELECT i.branch,
        i.instructor_name,
        SUM(l.price_gbp) AS revenue_gbp
    FROM instructors i
    JOIN lessons l
    ON l.instructor_id = i.instructor_id
    WHERE l.status <> 'Cancelled'
    GROUP BY i.branch, i.instructor_name
),
branch_ranking AS (
    SELECT branch,
        instructor_name,
        revenue_gbp,
        DENSE_RANK() OVER(PARTITION BY branch ORDER BY revenue_gbp DESC) AS branch_rank
    FROM instructor_summary
)
SELECT *
FROM branch_ranking
WHERE branch_rank <= 2;
-- Result: 6 instructors returned, showing the top two revenue earners
-- in each branch across September-November 2026.

-- D5: How did total revenue change from month to month?
WITH monthly_revenue AS (
    SELECT
        DATE_TRUNC('month', lesson_date)::DATE AS month_start,
        SUM(price_gbp) FILTER (
            WHERE status <> 'Cancelled'
        ) AS revenue_gbp
    FROM lessons
    GROUP BY DATE_TRUNC('month', lesson_date)::DATE
),
revenue_changes AS (
    SELECT
        month_start,
        revenue_gbp,
        LAG(revenue_gbp) OVER (
            ORDER BY month_start
        ) AS previous_revenue
    FROM monthly_revenue
)
SELECT
    month_start,
    revenue_gbp,
    revenue_gbp - previous_revenue AS change_gbp,
    ROUND(
        100.0 * (revenue_gbp - previous_revenue)
        / previous_revenue,
        1
    ) AS change_pct
FROM revenue_changes
ORDER BY month_start;
-- Result: 3 rows returned, showing monthly revenue and month-to-month
-- revenue changes across September-November 2026.
-- Revenue increased by £419 (11.7%) in October and decreased
-- by £667 (16.6%) in November.
-- September shows NULL because LAG has no earlier month to look back at.

-- D6: Which learners completed a lesson in October but didn't complete any in November?
SELECT l.learner_id
FROM learners l
JOIN lessons ln
ON l.learner_id = ln.learner_id
WHERE ln.lesson_date >= DATE '2026-10-01'
AND ln.lesson_date < DATE '2026-11-01'
AND ln.status = 'Completed'

EXCEPT

SELECT l.learner_id
FROM learners l
JOIN lessons ln
ON l.learner_id = ln.learner_id
WHERE ln.lesson_date >= DATE '2026-11-01'
AND ln.lesson_date < DATE '2026-12-01'
AND ln.status = 'Completed';
-- Result: 8 learners completed lessons in October but had no completed
-- lessons in November.
-- Swapping the two SELECT statements would return learners who completed
-- lessons in November but not in October.
