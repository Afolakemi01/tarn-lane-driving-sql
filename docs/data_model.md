A1. Mermaid ER diagram
```mermaid
erDiagram
LEARNER ||--o{ LESSON : takes
INSTRUCTOR ||--o{ LESSON : teaches

LEARNER {
    string learner_id PK
    string learner_name
    string phone
    string transmission
    date joined_date
}

INSTRUCTOR {
    string instructor_id PK
    string instructor_name
    string branch
}

LESSON {
    string lesson_id PK
    string learner_id FK
    string instructor_id FK
    date lesson_date
    integer duration_hours
    string status
    numeric price_gbp
    smallint rating
}
```

## A2: State the grain of lessons
One row represents one lesson booked by one learner with one instructor on a particular date, recording its duration, price, irrespective of it's status (Completed, Cancelled or Missed) and optional rating.

## A3: Which normal form would adding a branch column to lessons break, and what is the dependency chain?

Adding a branch column to lessons would violate Third Normal Form (3NF) because it introduces a transitive dependency.

The dependency chain is: lesson_id → instructor_id → branch

The branch depends on the instructor, not directly on the lesson and storing it in both tables creates data redundancy which can lead to update anomaly. If an instructor moves branch, every lesson record containing that instructor would need updating. If some records are missed, the database could contain conflicting branch information.

