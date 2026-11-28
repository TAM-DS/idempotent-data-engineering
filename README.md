# Idempotent Data Engineering with SQL and DuckDB

**Dimensional modeling · SQL transformations · Analytical marts · MERGE-based snapshot updates**

A SQL-only warehouse and analytics project that turns job-posting CSVs into queryable data products for skills demand, salary analysis and role prioritization. DuckDB runs the transformations locally; a published MotherDuck share offers an additional route to explore the recorded dataset.

The engineering story is in the SQL: define the grain, enforce relationships, organize dependent transformations, and distinguish a full rebuild from a targeted snapshot update.

[Inspect the build sequence](2_Pipeline_ETL/build_dw_marts.sql) · [Explore the analysis](1_EDA/README.md) · [View recorded screenshots](Images/Project_2_screenshots)

## Start with the business question

An analyst needs to compare skills, compensation and demand without rebuilding joins for every question. This project separates a reusable warehouse from three purpose-built marts, giving consumers a flat job view, monthly skills measures and a prioritized role snapshot.

**Recorded dataset:** 1,615,930 job postings and 7,193,426 job-to-skill relationships, plus company and skill dimensions. These are historical observations, not a live feed or a current salary benchmark.

## Engineering evidence

| Capability | Implementation to inspect | Why it matters |
|---|---|---|
| Relational modeling | [Warehouse DDL](2_Pipeline_ETL/01_create_tables_dw.sql): fact, dimensions, bridge, primary and foreign keys | Makes entity relationships and uniqueness explicit |
| SQL ingestion | [CSV loading](2_Pipeline_ETL/02_load_schema_dw.sql): direct HTTPS reads and typed target tables | Keeps the loading logic visible and reproducible from source |
| Consumer-facing data product | [Flat mart](2_Pipeline_ETL/03_create_flat_mart.sql): joins with `ARRAY_AGG` / `STRUCT_PACK` | Groups skills alongside job attributes for downstream exploration |
| Time-based metrics | [Skills mart](2_Pipeline_ETL/04_create_skills_mart.sql): month dimension and conditional aggregation | Defines skill demand by month and job role |
| Snapshot maintenance | [Priority mart](2_Pipeline_ETL/05_create_priority_mart.sql) and [batch update](2_Pipeline_ETL/06_batch_updates_priority_mart.sql) | Shows inserts, conditional priority updates and removal of jobs absent from the source |
| Analytical SQL | [EDA queries and interpretation](1_EDA/README.md): medians, grouped demand and logarithmic scoring | Connects query design to a business question and explains the denominator |

## Data model and grain

| Table | One row represents | Key |
|---|---|---|
| `company_dim` | A company | `company_id` |
| `skills_dim` | A skill, including an inserted `Unknown` sentinel | `skill_id` |
| `job_postings_fact` | A job posting | `job_id`; company foreign key |
| `skills_job_dim` | A job-to-skill association | Composite `(skill_id, job_id)`; both foreign keys |
| `skills_mart.fact_skill_demand_monthly` | A skill, month and job-title combination | Composite `(skill_id, month_start_date, job_title_short)` |
| `priority_mart.priority_jobs_snapshot` | A job in the selected priority roles | `job_id` |

Skills are many-to-many with jobs, so skill counts should not be summed and presented as unique job counts. The monthly skills fact uses an inner join to the bridge and therefore covers postings with skill associations.

[![Original warehouse and pipeline design](Images/project%20Scope.jpg)](Images/project%20Scope.jpg)

[Inspect the warehouse diagram](Images/Data-Warehouse%201.jpg).

## Run the existing pipeline

Prerequisites: a DuckDB CLI supporting `MERGE INTO` (introduced in [DuckDB 1.4.0](https://duckdb.org/2025/09/16/announcing-duckdb-140)), network access to the public CSV sources, and space for the local database. The former `0.10+` label did not cover the MERGE requirement.

From a terminal:

```bash
git clone https://github.com/TAM-DS/idempotent-data-engineering.git
cd idempotent-data-engineering/2_Pipeline_ETL
duckdb dw_marts.duckdb -bail -c ".read build_dw_marts.sql"
```

Run from `2_Pipeline_ETL`: the master script resolves its `.read` paths relative to the working directory. Use a dedicated project database; the build drops and recreates its warehouse tables and mart schemas. `-bail` stops the CLI on an error but does not make the entire build one transaction.

| Order | Script | Result |
|---|---|---|
| 1 | `01_create_tables_dw.sql` | Recreate constrained warehouse tables |
| 2 | `02_load_schema_dw.sql` | Load four CSV sources and insert the skill sentinel |
| 3 | `03_create_flat_mart.sql` | Recreate the denormalized job mart |
| 4 | `04_create_skills_mart.sql` | Recreate skill and month dimensions and monthly demand facts |
| 5 | `05_create_priority_mart.sql` | Initialize role priorities and the job snapshot |
| 6 | `06_batch_updates_priority_mart.sql` | Change role priorities and merge the resulting source into the snapshot |

## What idempotency means here

The full master script uses **rebuild semantics**: it recreates the base tables and marts before loading and applying the priority update. This avoids appending another copy of the same input during a successful complete rerun.

The boundary matters:

- **Stable input is required.** The public CSV URLs are not pinned by content hash. Changed source files can change the result.
- **The full build is not byte-identical.** `updated_at` is assigned from `CURRENT_TIMESTAMP`, and nested skills are aggregated without an explicit ordering clause.
- **Individual stages are not independently replay-safe.** Re-running the load alone can violate primary keys. Re-running step 6 alone attempts to insert the same Data Scientist role again and can fail before MERGE.
- **The snapshot is not a complete change-data-capture implementation.** Existing matched jobs update only their priority and timestamp when the priority differs; other changed job attributes are not refreshed by that branch. There is no SCD Type 2 history.
- **There is no whole-build transaction or checkpoint recovery.** An interrupted build can leave partial state; this repository does not establish atomic recovery or distributed exactly-once processing.

These distinctions make the project useful for discussing rebuilds, key-based updates and operational trade-offs without implying that every statement can be retried independently.

## Recorded outputs and validation

The original documentation reports the following warehouse counts:

| Table | Recorded rows |
|---|---:|
| `company_dim` | 215,940 |
| `skills_dim` | 262 |
| `job_postings_fact` | 1,615,930 |
| `skills_job_dim` | 7,193,426 |
| **Sum across the four tables** | **9,025,558** |

The sum includes related records; it is not 9 million unique postings. It corrects the arithmetic in the earlier README. The documented historical coverage is 2023 Q1 through 2025 Q2; the current contents of the public URLs must be checked when rebuilding.

Primary and foreign keys enforce the declared constraints. The scripts also print row counts, table listings and sample records for inspection. Those outputs are diagnostic checks, not automated assertions against fixed expected counts. Duplicate-key rejection is not automatic source deduplication.

[Recorded build screenshots](Images/Project_2_screenshots) accompany the SQL. This documentation refresh reviewed the source; it did not rerun the remote dataset or introduce a test suite.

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

- **DuckDB and SQL:** an inspectable local analytical workflow without a distributed cluster. This is batch processing, not proof of Spark or streaming operations at scale.
- **Explicit grain and constraints:** distinct company, skill, job and association records, with uniqueness enforced at the intended keys.
- **Separate analytical marts:** flat exploration, monthly measures and a role snapshot support different consumers.
- **Median salary:** reduces sensitivity to extreme values, but still reflects reporting coverage, geography and role mix.
- **Logarithmic demand weighting:** a transparent ranking heuristic, not a forecast or guarantee of employment outcomes.
- **Visible limitations:** row counts do not prove data correctness; a sentinel alone does not remap missing skill links; current loading omits `salary_rate` although the warehouse DDL includes it. The flat-mart SELECT also repeats several job fields, which affects its output schema.

## Related portfolio evidence

- [Databricks AI-Ready Lakehouse](https://github.com/TAM-DS/databricks-ai-ready-lakehouse): the separate PySpark / Delta Lake project.
- [FirstSync](https://github.com/TAM-DS/firstsync): reviewed Salesforce onboarding, mapping proposals and dry-run previews.
- [RAG Knowledge & Voice Intelligence](https://github.com/TAM-DS/agentic-rag-voice-intelligence-platform): a managed-service integration case using n8n, Supabase / PostgreSQL / pgvector, OpenAI and voice interaction. Its repository documents the architecture rather than a custom SQL pipeline codebase.

## License and author

[MIT](LICENSE). Built by **Tracy Anne Griffin Manning** · [GitHub](https://github.com/TAM-DS) · [Portfolio](https://tam-ds.github.io/)
