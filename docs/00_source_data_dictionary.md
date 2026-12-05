# Source data dictionary: Grades and academic standing

Everything in schema `src` is text, exactly as the extract arrived. An empty value arrives as `NULL`.
The office's rules below say what **valid** data looks like. Not every row follows them. Finding the rows that do not is part of your first load.

For each problem you find, decide: can a rule fix it safely (**fix**), or not (**reject**)? A row that cannot be fixed by a rule goes to your reject table with a reason. Do not guess a value.

## src.grades: one row per final grade record

| Column | Meaning | Office's rule |
|---|---|---|
| `grade_id` | the grading system's id for the record | after cleaning, one row per id |
| `student_id` | who | class standard after cleaning: trimmed, upper case, `S` + 7 digits |
| `course_code, section_code` | what and which section | must be in `shared.dim_course` and `shared.dim_section` |
| `academic_term` | when | typed in several ways; all mean `2025-1` or `2025-2` |
| `final_grade` | the grade | `1.00` to `3.00` in steps of 0.25 (passed), `5.00` (failed), or `INC` (incomplete). Anything else is not a grade |
| `units` | units of the course | a whole number |
| `posted_at` | when the teacher posted the grade | exported in more than one format |
| `encoded_by` | faculty code |  |
| `updated_at` | last time the system wrote this row | always `YYYY-MM-DD HH:MM:SS`. Safe to use as a watermark |

## More rules

- The system sometimes sends the same record more than once. If the copies are exactly equal, keep one. If they differ, the copy with the newest `updated_at` is the correct one.
- A value that is not on the grading scale cannot be fixed by a rule. Reject the row with a reason. Do not guess a grade.
- `INC` is a valid value. It is not a number: keep it out of GWA until it is completed.
- A record whose student is not in `shared.dim_student` cannot be fixed by a rule. Reject it, or load it with `student_key = -1`. Choose one and write it in your ADR.
- **Freshness:** the newest `posted_at` must be within 14 days of the load date. Load date: **2026-06-07**.

## Keys from the shared dimensions

- `student_key`: find the row of `shared.dim_student` for the student id **and** the day: `valid_from` ≤ day < `valid_to`. A student who shifted program has two rows.
- `date_key` is the date as a number (`20260317`). `term_key` is the term as a number (`20251`). `-1` means none.
- `course_key` and `section_key` come from `shared.dim_course` and `shared.dim_section`. `-1` means none.
