-- Aggregate the narrow bridge before joining the wide job records.
CREATE SCHEMA IF NOT EXISTS flat_mart;
CREATE OR REPLACE TABLE flat_mart.job_postings AS
WITH per_job AS (
    SELECT b.job_id,
           array_agg(struct_pack(type := s.type, name := s.skills)
                     ORDER BY b.skill_id) AS skills_and_types
    FROM skills_job_dim AS b
    JOIN skills_dim AS s USING (skill_id)
    GROUP BY b.job_id
)
SELECT j.*, c.name AS company_name,
       coalesce(p.skills_and_types, []) AS skills_and_types
FROM job_postings_fact AS j
LEFT JOIN company_dim AS c USING (company_id)
LEFT JOIN per_job AS p USING (job_id);

SELECT count(*) AS flat_jobs FROM flat_mart.job_postings;
