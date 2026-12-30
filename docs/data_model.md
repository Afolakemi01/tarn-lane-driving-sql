# Data Model


## Entity-relationship diagram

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
        numeric duration_hours
        string status
        numeric price_gbp
        smallint rating
    }
```

Each lesson has exactly one learner and one instructor. A learner or an instructor can have no lessons, or many. Learners and instructors are many-to-many, and `lessons` links them, so no separate junction table is needed.

## Grain

One row in `lessons` represents one lesson booked by one learner with one instructor on a particular date, whatever its status (Completed, Cancelled or Missed).

## Normalisation

`branch` is stored in `instructors`, not in `lessons`. Adding it to `lessons` would break Third Normal Form (3NF), because it creates a transitive dependency:

`lesson_id → instructor_id → branch`

The branch depends on the instructor, not directly on the lesson. If it were stored on every lesson, an instructor moving branch would mean updating all of their lessons, and any missed row would leave conflicting branch information.
