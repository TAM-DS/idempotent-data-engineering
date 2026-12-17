-- Bootstrap only. The full build clears the warehouse inside its transaction.
CREATE TABLE IF NOT EXISTS company_dim (
    company_id INTEGER PRIMARY KEY,
    name VARCHAR
);

CREATE TABLE IF NOT EXISTS skills_dim (
    skill_id INTEGER PRIMARY KEY,
    skills VARCHAR,
    type VARCHAR
);

CREATE TABLE IF NOT EXISTS job_postings_fact (
    job_id INTEGER PRIMARY KEY,
    company_id INTEGER REFERENCES company_dim(company_id),
    job_title_short VARCHAR,
    job_title VARCHAR,
    job_location VARCHAR,
    job_via VARCHAR,
    job_schedule_type VARCHAR,
    job_work_from_home BOOLEAN,
    search_location VARCHAR,
    job_posted_date TIMESTAMP,
    job_no_degree_mention BOOLEAN,
    job_health_insurance BOOLEAN,
    job_country VARCHAR,
    salary_rate VARCHAR,
    salary_year_avg DOUBLE,
    salary_hour_avg DOUBLE
);

CREATE TABLE IF NOT EXISTS skills_job_dim (
    skill_id INTEGER REFERENCES skills_dim(skill_id),
    job_id INTEGER REFERENCES job_postings_fact(job_id),
    PRIMARY KEY (skill_id, job_id)
);
