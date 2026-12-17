-- Override with SET VARIABLE source_dir = '/path/to/snapshot' before the build.
-- EXCEPT ALL subtracts exact rows, including NULLs. Extra copies and conflicting
-- records still reach the primary key constraint. Rebuild to replace a snapshot.
SET VARIABLE source_dir = coalesce(getvariable('source_dir'), 'https://storage.googleapis.com/sql_de');

INSERT INTO company_dim
SELECT company_id::INTEGER, name::VARCHAR
FROM read_csv(getvariable('source_dir') || '/company_dim.csv', header = true)
EXCEPT ALL
SELECT * FROM company_dim;

-- Skill 0 is a real source key (SQL in the published dataset).
INSERT INTO skills_dim
SELECT skill_id::INTEGER, skills::VARCHAR, type::VARCHAR
FROM read_csv(getvariable('source_dir') || '/skills_dim.csv', header = true)
EXCEPT ALL
SELECT * FROM skills_dim;

INSERT INTO job_postings_fact
SELECT job_id::INTEGER, company_id::INTEGER, job_title_short, job_title, job_location,
       job_via, job_schedule_type, job_work_from_home::BOOLEAN, search_location,
       job_posted_date::TIMESTAMP, job_no_degree_mention::BOOLEAN,
       job_health_insurance::BOOLEAN, job_country, salary_rate,
       salary_year_avg::DOUBLE, salary_hour_avg::DOUBLE
FROM read_csv(getvariable('source_dir') || '/job_postings_fact.csv', header = true, all_varchar = true)
EXCEPT ALL
SELECT * FROM job_postings_fact;

INSERT INTO skills_job_dim
SELECT skill_id::INTEGER, job_id::INTEGER
FROM read_csv(getvariable('source_dir') || '/skills_job_dim.csv', header = true)
EXCEPT ALL
SELECT * FROM skills_job_dim;

SELECT 'company_dim' AS table_name, count(*) AS rows_loaded FROM company_dim
UNION ALL SELECT 'skills_dim', count(*) FROM skills_dim
UNION ALL SELECT 'job_postings_fact', count(*) FROM job_postings_fact
UNION ALL SELECT 'skills_job_dim', count(*) FROM skills_job_dim;
