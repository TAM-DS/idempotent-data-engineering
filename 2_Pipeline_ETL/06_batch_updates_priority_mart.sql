-- Use refresh_priority.sql to commit the role changes and job changes together.
-- Never repurpose an existing role ID or silently create a duplicate role name.
SELECT CASE WHEN EXISTS (
    SELECT 1 FROM priority_mart.priority_roles
    WHERE (role_id = 4 AND role_name IS DISTINCT FROM 'Data Scientist')
       OR (role_id <> 4 AND role_name = 'Data Scientist')
) THEN error('Data Scientist role conflicts with the existing role map') END AS role_map_check;

UPDATE priority_mart.priority_roles
SET priority_lvl = 1
WHERE role_name = 'Data Engineer' AND priority_lvl IS DISTINCT FROM 1;

INSERT INTO priority_mart.priority_roles VALUES (4, 'Data Scientist', 3)
ON CONFLICT (role_id) DO UPDATE SET priority_lvl = excluded.priority_lvl
WHERE priority_roles.priority_lvl IS DISTINCT FROM excluded.priority_lvl;

-- This is a complete source snapshot, not a file of incremental changes.
MERGE INTO priority_mart.priority_jobs_snapshot AS tgt
USING (
    SELECT j.job_id, j.job_title_short, c.name AS company_name,
           j.job_posted_date, j.salary_year_avg, r.priority_lvl
    FROM job_postings_fact AS j
    LEFT JOIN company_dim AS c USING (company_id)
    JOIN priority_mart.priority_roles AS r ON j.job_title_short = r.role_name
) AS src ON tgt.job_id = src.job_id
WHEN MATCHED AND (
       tgt.job_title_short IS DISTINCT FROM src.job_title_short
    OR tgt.company_name IS DISTINCT FROM src.company_name
    OR tgt.job_posted_date IS DISTINCT FROM src.job_posted_date
    OR tgt.salary_year_avg IS DISTINCT FROM src.salary_year_avg
    OR tgt.priority_lvl IS DISTINCT FROM src.priority_lvl
) THEN UPDATE SET
    job_title_short = src.job_title_short,
    company_name = src.company_name,
    job_posted_date = src.job_posted_date,
    salary_year_avg = src.salary_year_avg,
    priority_lvl = src.priority_lvl,
    updated_at = now() AT TIME ZONE 'UTC'
WHEN NOT MATCHED THEN INSERT
    (job_id, job_title_short, company_name, job_posted_date, salary_year_avg, priority_lvl, updated_at)
    VALUES (src.job_id, src.job_title_short, src.company_name, src.job_posted_date,
            src.salary_year_avg, src.priority_lvl, now() AT TIME ZONE 'UTC')
WHEN NOT MATCHED BY SOURCE THEN DELETE;

SELECT job_title_short, priority_lvl, count(*) AS job_count
FROM priority_mart.priority_jobs_snapshot
GROUP BY job_title_short, priority_lvl
ORDER BY priority_lvl, job_title_short;
