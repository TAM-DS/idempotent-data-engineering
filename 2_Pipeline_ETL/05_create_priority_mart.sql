-- Seed a new mart. Replaying setup must not reset published priorities or timestamps.
CREATE SCHEMA IF NOT EXISTS priority_mart;
CREATE TABLE IF NOT EXISTS priority_mart.priority_roles (
    role_id INTEGER PRIMARY KEY,
    role_name VARCHAR NOT NULL UNIQUE,
    priority_lvl INTEGER NOT NULL CHECK (priority_lvl > 0)
);

INSERT INTO priority_mart.priority_roles VALUES
    (1, 'Data Engineer', 2),
    (2, 'Senior Data Engineer', 1),
    (3, 'Software Engineer', 3)
ON CONFLICT (role_id) DO NOTHING;

CREATE TABLE IF NOT EXISTS priority_mart.priority_jobs_snapshot (
    job_id INTEGER PRIMARY KEY,
    job_title_short VARCHAR,
    company_name VARCHAR,
    job_posted_date TIMESTAMP,
    salary_year_avg DOUBLE,
    priority_lvl INTEGER,
    updated_at TIMESTAMP
);

-- Populate the initial baseline only. Step 6 owns subsequent synchronization.
INSERT INTO priority_mart.priority_jobs_snapshot
SELECT j.job_id, j.job_title_short, c.name, j.job_posted_date, j.salary_year_avg,
       r.priority_lvl, now() AT TIME ZONE 'UTC'
FROM job_postings_fact AS j
LEFT JOIN company_dim AS c USING (company_id)
JOIN priority_mart.priority_roles AS r ON j.job_title_short = r.role_name
WHERE NOT EXISTS (SELECT 1 FROM priority_mart.priority_jobs_snapshot);
