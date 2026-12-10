Rebuild performed by Rak Andre P. Atienza on my laptop (Windows), PostgreSQL 16 (port 5433), on December 8, 2026, using rebuild.ps1 on a fresh database.

# 7.3 Reproducibility: Rebuild Evidence



Rebuild performed by Rak Andre P. Atienza on a Windows laptop (PowerShell), PostgreSQL 16, on December 8, 2026, using `rebuild.ps1` on a fresh database. The repository was cloned from `https://github.com/simonpeterendaya/TEDW-Group4-Grades.git`.



Command used:



```powershell

powershell -ExecutionPolicy Bypass -File .\\rebuild.ps1

```



\## 1. Audit after the change-batch load (sql/03\_load.sql, run 2)



```

&#x20;run\_id | source\_rows | staging\_rows | fact\_rows | rejected\_rows | duplicates\_removed | audit\_passed

\--------+-------------+--------------+-----------+---------------+--------------------+--------------

&#x20;     2 |        4197 |         4197 |      4141 |            26 |                 30 | t

(1 row)

```



Source rows = fact rows + rejected rows + duplicates removed (4,197 = 4,141 + 26 + 30).



\## 2. Quality tests (sql/04\_quality\_tests.sql)



```

&#x20;  test\_type    |            test\_name            | observed\_value | result

\----------------+---------------------------------+----------------+--------

&#x20;Completeness   | Missing dimension references    | 0              | PASS

&#x20;Freshness      | Latest grade within 14 days     | 2026-06-08     | PASS

&#x20;Reconciliation | Source rows fully accounted for | 4197           | PASS

&#x20;Uniqueness     | Duplicate grade IDs             | 0              | PASS

&#x20;Uniqueness     | Duplicate student-course-term   | 0              | PASS

&#x20;Validity       | Invalid grades or units         | 0              | PASS

(6 rows)



&#x20;total\_tests | passed\_tests | failed\_tests

\-------------+--------------+--------------

&#x20;          6 |            6 |            0

(1 row)

```



\## 3. CDC evidence (sql/06\_cdc\_evidence.sql)



```

&#x20;load\_status | total\_grades | failed\_grades | incomplete\_grades

\-------------+--------------+---------------+-------------------

&#x20;Before CDC  |         4078 |           178 |               113

&#x20;After CDC   |         4141 |           183 |                34

(2 rows)



&#x20;grade\_id | grade\_before | grade\_after |  timestamp\_before   |   timestamp\_after

\----------+--------------+-------------+---------------------+---------------------

&#x20;G200006  | INC          | 2.25        | 2026-05-30 09:59:56 | 2026-06-09 10:00:00

(1 row)

```



Watermark and rows picked up:



```

&#x20;run\_id | load\_date  |  watermark\_before   |   watermark\_after   | inserted\_rows | updated\_rows | removed\_rows

\--------+------------+---------------------+---------------------+---------------+--------------+--------------

&#x20;     2 | 2026-06-10 | 2026-06-01 17:59:05 | 2026-06-10 11:44:00 |            63 |           93 |            0

(1 row)

```



\## 4. Rerun verification (sql/09\_rerun\_verify.sql)



```

&#x20; run\_status  | fact\_rows | failed\_grades | incomplete\_grades | total\_grade\_points

\--------------+-----------+---------------+-------------------+--------------------

&#x20;Before rerun |      4141 |           183 |                34 |           27676.25

&#x20;After rerun  |      4141 |           183 |                34 |           27676.25

(2 rows)



&#x20;         verification          | differences

\--------------------------------+-------------

&#x20;Missing or changed after rerun |           0

&#x20;Added or changed after rerun   |           0

(2 rows)



&#x20;run\_id | source\_rows | fact\_rows | rejected\_rows | duplicates\_removed | inserted\_rows | updated\_rows |   watermark\_after

\--------+-------------+-----------+---------------+--------------------+---------------+--------------+---------------------

&#x20;     1 |        4134 |      4078 |            26 |                 30 |          4078 |            0 | 2026-06-01 17:59:05

&#x20;     2 |        4197 |      4141 |            26 |                 30 |            63 |           93 | 2026-06-10 11:44:00

&#x20;     3 |        4197 |      4141 |            26 |                 30 |             0 |            0 | 2026-06-10 11:44:00

(3 rows)

```



\## 5. Failure rate and final totals



Grand total (sql/10\_analytics.sql):



```

&#x20;  result\_level   | total\_grades | graded\_records | failed\_grades | totals\_match

\------------------+--------------+----------------+---------------+--------------

&#x20;Detail           |         4141 |           4107 |           183 | t

&#x20;Course subtotal  |         4141 |           4107 |           183 | t

&#x20;College subtotal |         4141 |           4107 |           183 | t

&#x20;Grand total      |         4141 |           4107 |           183 | t

(4 rows)



&#x20;failed\_grades | graded\_records | failure\_rate\_percent

\---------------+----------------+----------------------

&#x20;          183 |           4107 |                 4.46

(1 row)

```



Final recovery totals (sql/15\_recovery\_totals.sql):



```

&#x20;database\_name | total\_grades | failed\_grades | incomplete\_grades | total\_grade\_points

\---------------+--------------+---------------+-------------------+--------------------

&#x20;tedw          |         4141 |           183 |                34 |           27676.25

(1 row)



&#x20;unexpected\_fact\_records

\-------------------------

&#x20;                      0

(1 row)

```



\## Result vs. expected (README)



| Metric | Expected | Rebuilt |

|---|---:|---:|

| Source rows | 4197 | 4197 |

| Fact rows | 4141 | 4141 |

| Rejected rows | 26 | 26 |

| Duplicates removed | 30 | 30 |

| Failed grades | 183 | 183 |

| Incomplete grades | 34 | 34 |

| Failure rate | 4.46% | 4.46% |

| Quality tests passed | 6 of 6 | 6 of 6 |

| Rerun record differences | 0 | 0 |

