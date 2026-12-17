-- Run with duckdb dw_marts.duckdb -bail -c ".read build_dw_marts.sql"
.bail on
BEGIN TRANSACTION;
DROP TABLE IF EXISTS skills_job_dim;
DROP TABLE IF EXISTS job_postings_fact;
DROP TABLE IF EXISTS company_dim;
DROP TABLE IF EXISTS skills_dim;
.read 01_create_tables_dw.sql
.read 02_load_schema_dw.sql
.read 03_create_flat_mart.sql
.read 04_create_skills_mart.sql
.read 05_create_priority_mart.sql
.read 06_batch_updates_priority_mart.sql
COMMIT;
