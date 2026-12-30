DROP TABLE IF EXISTS lessons;
DROP TABLE IF EXISTS instructors;
DROP TABLE IF EXISTS learners;

CREATE TABLE learners (
    learner_id VARCHAR(10) PRIMARY KEY,
    learner_name TEXT NOT NULL,
    phone TEXT,
    transmission TEXT NOT NULL
        CHECK (transmission IN ('Manual', 'Automatic')),
    joined_date DATE NOT NULL
);

CREATE TABLE instructors (
    instructor_id VARCHAR(10) PRIMARY KEY,
    instructor_name TEXT NOT NULL,
    branch TEXT NOT NULL
        CHECK (branch IN ('Kendal', 'Penrith', 'Ulverston'))
);

CREATE TABLE lessons (
    lesson_id VARCHAR(10) PRIMARY KEY,
    learner_id VARCHAR(10) NOT NULL
        REFERENCES learners(learner_id),
    instructor_id  VARCHAR(10) NOT NULL
        REFERENCES instructors(instructor_id),
    lesson_date DATE NOT NULL
        CHECK (
            lesson_date >= DATE '2026-09-01'
            AND lesson_date < DATE '2026-12-01'),
    duration_hours NUMERIC(4,2) NOT NULL
        CHECK (duration_hours > 0),
    status TEXT NOT NULL
        CHECK (status IN ('Completed', 'Cancelled', 'Missed')),
    price_gbp NUMERIC(6,2) NOT NULL
        CHECK (price_gbp >= 0 ),
    rating SMALLINT
        CHECK (rating BETWEEN 1 AND 5)
);
