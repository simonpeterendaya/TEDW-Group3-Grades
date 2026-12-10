# Grades and Academic Standing Data Mart

## Mart Scope

The data mart consolidates students' final grades to support academic performance analysis, failure rate monitoring, GWA calculation, academic standing, and grade change tracking.

## Business Questions

1. What is the failure rate per college, course, and term?
2. What is each student's GWA per term, and who is on probation?
3. Who are the top five students per program and term?
4. How did student GWA change between 2025-1 and 2025-2?
5. How many incomplete grades remain before and after the change batch?

## Architecture Decision Record

The project adopts Kimball dimensional modeling because the university offices develop individual data marts using common shared dimensions. These marts can be integrated without changing the shared dimension keys.

A star schema simplifies analytical queries and supports efficient aggregation. PostgreSQL and plain SQL provide the required functionality without unnecessary tools.

The Inmon approach was considered but not selected because developing a centralized normalized warehouse first would require additional development effort.

Invalid grades, unknown students, and unknown courses are rejected rather than assigned guessed values. Incomplete grades are retained but excluded from GWA and the failure-rate denominator.

## Fact Table

Table: mart.fct_grade

Type: Transaction fact table

Grain: One row per final grade for one student, one course, and one academic term.

## Star Schema

```mermaid
erDiagram
    DIM_STUDENT ||--o{ FCT_GRADE : student_key
    DIM_COURSE ||--o{ FCT_GRADE : course_key
    DIM_SECTION ||--o{ FCT_GRADE : section_key
    DIM_TERM ||--o{ FCT_GRADE : term_key
    DIM_DATE ||--o{ FCT_GRADE : date_key
    DIM_PROGRAM ||--o{ DIM_STUDENT : program_key
    DIM_COLLEGE ||--o{ DIM_PROGRAM : college_key
    DIM_COLLEGE ||--o{ DIM_COURSE : college_key

    FCT_GRADE {
        bigint grade_key PK
        text grade_id UK
        int student_key FK
        int course_key FK
        int section_key FK
        int term_key FK
        int date_key FK
        numeric grade_value
        int units
        numeric grade_points
        int is_failed
        int is_incomplete
        timestamp posted_at
        timestamp updated_at
    }
```

## Slowly Changing Dimensions

| Dimension | Attributes | SCD Type | Reason |
|---|---|---|---|
| dim_student | full_name | Type 1 | Correct student names. |
| dim_student | program_key | Type 2 | Preserve program history. |
| dim_student | year_level | Type 2 | Preserve year-level history. |
| dim_course | course_title, units, college_key | Type 1 | Maintain corrected course details. |
| dim_section | capacity | Type 1 | Maintain corrected capacity. |
| dim_program | program_name, college_key | Type 1 | Maintain corrected program details. |
| dim_college | college_name | Type 1 | Maintain corrected college names. |
| dim_term | academic_year, term_name, start_date, end_date | Type 1 | Maintain calendar corrections. |
| dim_date | Calendar and examination attributes | Type 1 | Maintain calendar corrections. |

Shared keys and identifying codes remain unchanged.

Historical student records are selected using valid_from <= posted_date < valid_to.

## Governed Metrics

Failure rate = Failed numerical grades / Total numerical grades * 100

Source: mart.v_failure_rate

GWA = Sum of grade points / Sum of units with numerical grades

Source: mart.v_student_term_gwa

A term GWA above 2.50 indicates probation.
