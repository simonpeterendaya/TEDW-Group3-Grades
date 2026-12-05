# Data Lineage

```mermaid
flowchart LR
    A["01_grades_source.sql"] --> B["src.grades"]
    C["02_grades_changes.sql"] --> B
    B --> D["stg.stg_grades"]
    D --> E["int.int_grades_ranked"]
    E --> F["int.int_grades_validated"]
    F --> G["rej.rej_grades"]
    F --> H["int.int_grades"]
    H --> I["mart.fct_grade"]
    S["Shared dimensions"] --> F
    S --> I
    W["audit.grade_watermark"] <--> I
    I --> T["audit.grade_test_results"]
    I --> L["audit.grade_load_log"]
    I --> M["mart.v_failure_rate"]
    I --> N["mart.v_student_term_gwa"]
    M --> O["Analytical reports"]
    N --> O
```

The staging layer preserves the original data. The intermediate layer cleans, validates, and removes duplicate records. Invalid records are rejected, while valid records are loaded into the fact table using shared dimension keys.

The watermark tracks changes, and the audit and test tables verify data quality.
