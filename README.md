# Idempotent Data Engineering with SQL and DuckDB

[![DuckDB replay checks](https://github.com/TAM-DS/idempotent-data-engineering/actions/workflows/replay.yml/badge.svg)](https://github.com/TAM-DS/idempotent-data-engineering/actions/workflows/replay.yml)

**If a batch finishes but the scheduler misses the acknowledgement, can we run it again?**

I tested that question on a warehouse of **1,615,930 job postings**. Two retries of the priority refresh
produced **zero differences across 906,525 rows**, including every `updated_at` value. A complete rebuild
from the same four CSV files also preserved the priority snapshot.

[See the full run](docs/validation.md) · [Inspect the MERGE](2_Pipeline_ETL/06_batch_updates_priority_mart.sql) · [Run the offline checks](#run-the-checks-offline) · [Explore the analysis](1_EDA/README.md)

This SQL pipeline turns job-posting CSVs into three DuckDB data products. Analysts can explore each job and its skills,
track demand by month and role, or work from a current list of priority jobs. The inputs cover January 2023 through
June 2025. They describe historical postings.

## Build for the 1%

| What can go wrong | How the pipeline responds |
| --- | --- |
| The same role arrives twice | The role update reuses ID 4. A conflicting ID or name stops the refresh. |
| A salary disappears or a company changes its name | The merge compares every business field with `IS DISTINCT FROM`. A real change updates the row and its timestamp. |
| A job disappears or stops qualifying | The snapshot removes it after comparison with the complete warehouse. |
| A posting has no linked skills | The flat mart keeps the job with an empty list. The source uses skill ID 0 for SQL. |
| A duplicate link or orphan reaches the final CSV import | A key constraint fails and the transaction rolls back. The previous warehouse and marts remain available. |

## Run the checks offline

With the DuckDB CLI on your path and Bash available, run this from the repository root.

```bash
bash tests/run.sh
```

The [suite](tests/replay.sql) uses five fictional jobs, four local CSVs and a disposable database.
It exercises the same SQL files as the full pipeline. [GitHub Actions](.github/workflows/replay.yml)
runs the checks on DuckDB CLI 1.4.4 and 2.0.1. For the same executable used by the second job,
install `duckdb-cli==2.0.1` via pip in a Python 3.12 environment. The transformations and assertions run in SQL.

## Data model and grain

| Table | One row represents | Key |
|---|---|---|
| `company_dim` | A company | `company_id` |
| `skills_dim` | A skill from the source file | `skill_id` |
| `job_postings_fact` | A job posting | `job_id`; company foreign key |
| `skills_job_dim` | A job-to-skill association | Composite `(skill_id, job_id)`; both foreign keys |
| `skills_mart.fact_skill_demand_monthly` | A skill, month and job-title combination | Composite `(skill_id, month_start_date, job_title_short)` |
| `priority_mart.priority_jobs_snapshot` | A job in the selected priority roles | `job_id` |

Skills are many-to-many with jobs, so skill counts should not be summed and presented as unique job counts. The monthly skills fact uses an inner join to the bridge and therefore covers postings with skill associations.

[![Original warehouse and pipeline design](Images/project%20Scope.jpg)](Images/project%20Scope.jpg)

[Inspect the warehouse diagram](Images/Data-Warehouse%201.jpg).

## Build the warehouse

Use a dedicated project database. The build replaces the four base tables, the flat job table and the skills mart.
It retains the priority snapshot so unchanged jobs keep their timestamps. Run the following commands in order.

```bash
git clone https://github.com/TAM-DS/idempotent-data-engineering.git
cd idempotent-data-engineering/2_Pipeline_ETL
duckdb dw_marts.duckdb -bail -c ".read build_dw_marts.sql"
duckdb dw_marts.duckdb -bail -c ".read verify_replay.sql"
```

The default load reads public CSVs over HTTPS and requires DuckDB’s HTTP support, network access and disk space for
the warehouse and temporary files. To use an existing local snapshot, substitute the build command below.
The directory should contain the same four CSV filenames listed in [the run record](docs/validation.md).

```bash
duckdb dw_marts.duckdb -bail \
  -c "SET VARIABLE source_dir = '/absolute/path/to/csv-directory';" \
  -c ".read build_dw_marts.sql"
```

### Refresh only the priority snapshot

After a complete warehouse update, run these commands from `2_Pipeline_ETL`.

```bash
duckdb dw_marts.duckdb -bail -c ".read refresh_priority.sql"
duckdb dw_marts.duckdb -bail -c ".read verify_replay.sql"
```

[The verifier](2_Pipeline_ETL/verify_replay.sql) compares rows in both directions with `EXCEPT ALL`, including
timestamps. It checks the role map and the snapshot after each retry and rolls back its own work.
Run it on a synchronized warehouse. Pending source changes will correctly show up as a difference.

**The refresh expects a complete source.** Feeding a partial extract into a merge that deletes unmatched
jobs would remove valid jobs. Use the full build for replacement CSVs. Only the full build refreshes all three marts.

## What each stage guarantees

| SQL file | Behavior on a retry |
| --- | --- |
| [01 · Warehouse schema](2_Pipeline_ETL/01_create_tables_dw.sql) | Missing tables are created. Existing rows stay in place. |
| [02 · CSV load](2_Pipeline_ETL/02_load_schema_dw.sql) | `EXCEPT ALL` subtracts previously loaded identical rows. Duplicate inputs and conflicting values for an existing key still hit constraints. This step alone does not remove old records. |
| [03 · Flat mart](2_Pipeline_ETL/03_create_flat_mart.sql) | The bridge is aggregated by job, with skills ordered by ID. Each job appears once. |
| [04 · Monthly skills](2_Pipeline_ETL/04_create_skills_mart.sql) | Rebuilds month and skill dimensions and the monthly facts from the current warehouse. |
| [05 · Priority setup](2_Pipeline_ETL/05_create_priority_mart.sql) | Seeds missing starter roles and initializes an empty snapshot. Existing priorities and timestamps survive. |
| [06 · Priority merge](2_Pipeline_ETL/06_batch_updates_priority_mart.sql) | Updates the role policy and synchronizes jobs by ID. Unchanged jobs skip the update branch. |

Use [the full build](2_Pipeline_ETL/build_dw_marts.sql) or [the priority refresh](2_Pipeline_ETL/refresh_priority.sql)
for transactional execution. Running a numbered SQL file by itself does not wrap all its statements in a transaction.
If you use an interactive session and a transaction fails, issue `ROLLBACK` before retrying.

## Scope

The guarantee applies to repeated runs on the same database with stable input. Two newly created databases
can have different initial timestamps. The source URLs can change, so the [recorded run](docs/validation.md)
includes input hashes. This is a current-state snapshot with a single DuckDB writer. It does not keep change
history or establish distributed exactly-once delivery.

[Original build screenshots](Images/Project_2_screenshots) · [Role and salary analysis](1_EDA/README.md)

## Query the published MotherDuck share

The original project published this share identifier. Access requires a MotherDuck account and an available share; its current availability has not been revalidated.

```sql
ATTACH 'md:_share/dw_marts/05413662-8da3-4400-a371-4f2258399608';
```

Example query against the attached historical warehouse:

```sql
SELECT sd.skills, COUNT(*) AS posting_skill_count
FROM dw_marts.job_postings_fact AS jpf
JOIN dw_marts.skills_job_dim AS sjd ON jpf.job_id = sjd.job_id
JOIN dw_marts.skills_dim AS sd ON sjd.skill_id = sd.skill_id
WHERE jpf.job_title_short = 'Data Engineer'
GROUP BY sd.skills
ORDER BY posting_skill_count DESC, sd.skills
LIMIT 10;
```

## Design choices worth discussing

- **DuckDB and SQL** keep the batch workflow reproducible on a single machine.
- **Explicit keys** enforce uniqueness for companies, jobs, skills and their links.
- **Separate marts** give each consumer a defined unit of analysis.
- **Median salary** reduces sensitivity to extreme values but still reflects reporting coverage, geography and role mix.
- **Logarithmic demand weighting** provides a transparent ranking heuristic.

## Related portfolio evidence

- [Databricks AI-Ready Lakehouse](https://github.com/TAM-DS/databricks-ai-ready-lakehouse): the separate PySpark / Delta Lake project.
- [FirstSync](https://github.com/TAM-DS/firstsync): reviewed Salesforce onboarding, mapping proposals and dry-run previews.
- [RAG Knowledge & Voice Intelligence](https://github.com/TAM-DS/agentic-rag-voice-intelligence-platform): a managed-service integration case using n8n, Supabase / PostgreSQL / pgvector, OpenAI and voice interaction. Its repository documents the architecture rather than a custom SQL pipeline codebase.

## License and author

[MIT](LICENSE). Built by **Tracy Anne Griffin Manning** · [GitHub](https://github.com/TAM-DS) · [Portfolio](https://tam-ds.github.io/)
