# Warehouse replay evidence

**16 December 2026 · DuckDB CLI 2.0.1 · Four local CSVs from the public source**

The source snapshot covers 1 January 2023 through 30 June 2025. The full run used four threads and a 4 GB DuckDB memory limit.
The raw files and the local database stay outside the repository.

## What ran

1. Built a dedicated warehouse using [the six SQL stages](../2_Pipeline_ETL/build_dw_marts.sql).
2. Saved every priority row in a temporary reference table, including the original timestamps.
3. Ran two committed priority refreshes against that warehouse and compared the resulting snapshot to the reference.
4. Repeated the CSV load alone, checked all four base counts, and ran the complete build again from the same files.
5. Compared the rebuilt snapshot with the original. Then ran [the rollback-only verifier](../2_Pipeline_ETL/verify_replay.sql), which checks both retries individually.

| Measurement | Result |
| --- | ---: |
| Companies | 215,940 |
| Skills | 262 |
| Job postings | 1,615,930 |
| Job-to-skill links | 7,193,426 |
| Flat rows / distinct job IDs | 1,615,930 / 1,615,930 |
| Jobs with no linked skill | 285,375 |
| Jobs with a populated salary rate | 82,230 |
| Skill-month-role combinations | 52,520 |
| Sum of flat skill-list lengths | 7,193,426 |
| Sum of monthly posting counts across skills | 7,193,426 |

The final two counts reconcile to the bridge. A job can contribute to several skill totals.

## Priority snapshot

| Role | Priority | Jobs |
| --- | ---: | ---: |
| Data Engineer | 1 | 391,957 |
| Senior Data Engineer | 1 | 91,295 |
| Data Scientist | 3 | 331,002 |
| Software Engineer | 3 | 92,271 |
| **Total** | | **906,525** |

| Comparison with the original | Different rows, including timestamps |
| --- | ---: |
| After two committed priority refreshes | 0 |
| After the CSV retry and full rebuild | 0 |
| Verification pass 1 | 0 |
| Verification pass 2 | 0 |

Each comparison uses both directions of `EXCEPT ALL` so a changed row, deletion or extra copy cannot hide behind an unchanged count.
A changed row appears once on each side. The verification passes also found no differences in the role map.

## Reproduce the checks

Run from `2_Pipeline_ETL` with the four files together in a local directory. Use a new, dedicated database.
To repeat the full build, run the same command a second time on that database.

```bash
duckdb replay.duckdb -bail \
  -c "SET threads = 4; SET memory_limit = '4GB'; SET VARIABLE source_dir = '/absolute/path/to/snapshot';" \
  -c ".read build_dw_marts.sql" \
  -c ".read verify_replay.sql"
```

The source base URL is [storage.googleapis.com/sql_de](https://storage.googleapis.com/sql_de/).
Compare SHA-256 digests before expecting the same counts.

| File | SHA-256 |
| --- | --- |
| `company_dim.csv` | `9c05ac498b15648dfd4868d3dca2fe4561010ea7418d9a2ae19c188ef703dcf5` |
| `job_postings_fact.csv` | `2d2d0a424d948d3e355d4560685b8b5635adbf6e26fbe9baead7e0e1e6e80633` |
| `skills_dim.csv` | `e257ffbc55ff29f1a9545f17d5462ea5d4422a93e4a32d1047431ce8a0a961f3` |
| `skills_job_dim.csv` | `f62093e2724f424eb332d588b08b5d5a0c52fd34f170748897658de0b2040aea` |

## Failure checks

The [offline suite](../tests/run.sh) uses synthetic inputs on DuckDB 1.4.4 and 2.0.1.
It changes titles, priorities, company names, dates and nullable salaries, removes and adds jobs,
and separately injects an orphan link and a duplicate link. In both failure tests the CLI exits
with an error. Reopening the database confirms the previous company and priority data survived.
