-- Run from 2_Pipeline_ETL with an isolated DB. Every check raises on false or NULL.
SET VARIABLE source_dir = '../tests/fixtures';
CREATE TEMP MACRO expect(ok, label) AS
    CASE WHEN ok IS TRUE THEN 'PASS ' || label ELSE error('FAIL ' || label) END;

.read build_dw_marts.sql
.read verify_replay.sql
CREATE TEMP TABLE initial_jobs AS FROM priority_mart.priority_jobs_snapshot;
CREATE TEMP TABLE initial_flat AS FROM flat_mart.job_postings;
CREATE TEMP TABLE initial_monthly AS FROM skills_mart.fact_skill_demand_monthly;

SELECT expect(count(*) = 5 AND count(DISTINCT job_id) = 5, 'one row per job') FROM initial_flat;
SELECT expect(count(*) = 18, 'no duplicated flat columns')
FROM information_schema.columns WHERE table_schema = 'flat_mart' AND table_name = 'job_postings';
SELECT expect(salary_rate = 'hour' AND salary_hour_avg = 65 AND len(skills_and_types) = 0,
              'hourly job with no linked skills') FROM initial_flat WHERE job_id = 104;
SELECT expect(list_transform(skills_and_types, lambda x: x.name) = ['sql', 'python', 'duckdb'],
              'skill zero and deterministic ordering') FROM initial_flat WHERE job_id = 101;
SELECT expect(postings_count = 2 AND remote_postings_count = 1
              AND health_insurance_postings_count = 2 AND no_degree_mentioned_postings_count = 1,
              'monthly demand and benefit flags')
FROM initial_monthly WHERE skill_id = 0 AND month_start_date = DATE '2025-01-01'
    AND job_title_short = 'Data Engineer';
SELECT expect(sum(postings_count) = 6, 'monthly demand reconciles to the bridge') FROM initial_monthly;
SELECT expect(count(*) = 4 AND count(*) FILTER (WHERE priority_lvl = 1) = 2,
              'selected roles only') FROM initial_jobs;
SELECT expect(count(*) = 1, 'one data scientist assignment')
FROM priority_mart.priority_roles WHERE role_id = 4 AND role_name = 'Data Scientist' AND priority_lvl = 3;

-- A second run in a separate transaction must preserve even the original timestamps.
.read refresh_priority.sql
.read refresh_priority.sql
SELECT expect(count(*) = 0, 'two priority retries preserve every value including updated_at')
FROM ((FROM initial_jobs EXCEPT ALL FROM priority_mart.priority_jobs_snapshot)
      UNION ALL (FROM priority_mart.priority_jobs_snapshot EXCEPT ALL FROM initial_jobs)) AS changes;

-- Replay each numbered file against populated tables, then the transactional build.
.read 01_create_tables_dw.sql
.read 02_load_schema_dw.sql
.read 03_create_flat_mart.sql
.read 04_create_skills_mart.sql
.read 05_create_priority_mart.sql
.read 06_batch_updates_priority_mart.sql
SELECT expect(count(*) = 0, 'independent stage replay')
FROM ((FROM initial_jobs EXCEPT ALL FROM priority_mart.priority_jobs_snapshot)
      UNION ALL (FROM priority_mart.priority_jobs_snapshot EXCEPT ALL FROM initial_jobs)) AS changes;
.read build_dw_marts.sql
SELECT expect(count(*) = 0, 'full replay preserves priority rows and timestamps')
FROM ((FROM initial_jobs EXCEPT ALL FROM priority_mart.priority_jobs_snapshot)
      UNION ALL (FROM priority_mart.priority_jobs_snapshot EXCEPT ALL FROM initial_jobs)) AS changes;
SELECT expect(count(*) = 0, 'full replay preserves flat rows and skill order')
FROM ((FROM initial_flat EXCEPT ALL FROM flat_mart.job_postings)
      UNION ALL (FROM flat_mart.job_postings EXCEPT ALL FROM initial_flat)) AS changes;
SELECT expect(count(*) = 0, 'full replay preserves monthly facts')
FROM ((FROM initial_monthly EXCEPT ALL FROM skills_mart.fact_skill_demand_monthly)
      UNION ALL (FROM skills_mart.fact_skill_demand_monthly EXCEPT ALL FROM initial_monthly)) AS changes;

-- Two corrections, a deletion, a newly eligible job, a new job and an unchanged job.
UPDATE job_postings_fact SET salary_year_avg = NULL WHERE job_id = 101;
UPDATE job_postings_fact SET salary_year_avg = 111000, job_posted_date = '2025-01-23' WHERE job_id = 102;
DELETE FROM job_postings_fact WHERE job_id = 104;
UPDATE job_postings_fact SET job_title_short = 'Senior Data Engineer' WHERE job_id = 105;
INSERT INTO job_postings_fact(job_id, company_id, job_title_short) VALUES (106, 2, 'Software Engineer');
.read refresh_priority.sql
SELECT expect(list(job_id ORDER BY job_id) = [101,102,103,105,106], 'snapshot inserts and removal')
FROM priority_mart.priority_jobs_snapshot;
SELECT expect(count(*) = 2, 'NULL-safe corrections advance only changed timestamps')
FROM priority_mart.priority_jobs_snapshot AS s JOIN initial_jobs AS b USING (job_id)
WHERE s.updated_at > b.updated_at AND
      ((s.job_id = 101 AND s.salary_year_avg IS NULL) OR
       (s.job_id = 102 AND s.salary_year_avg = 111000 AND s.job_posted_date = '2025-01-23'));
SELECT expect(count(*) = 1, 'unchanged row keeps timestamp')
FROM priority_mart.priority_jobs_snapshot AS s JOIN initial_jobs AS b USING (job_id)
WHERE s.job_id = 103 AND s.updated_at = b.updated_at;
UPDATE company_dim SET name = 'New name' WHERE company_id = 1;
UPDATE job_postings_fact SET job_title_short = 'Software Engineer' WHERE job_id = 105;
UPDATE job_postings_fact SET job_title_short = 'Data Analyst' WHERE job_id = 106;
.read refresh_priority.sql
SELECT expect(count(*) = 1, 'refresh title, priority and company')
FROM priority_mart.priority_jobs_snapshot
WHERE job_id = 105 AND job_title_short = 'Software Engineer' AND priority_lvl = 3 AND company_name = 'New name';
SELECT expect(count(*) = 0, 'remove jobs that no longer qualify')
FROM priority_mart.priority_jobs_snapshot WHERE job_id = 106;
