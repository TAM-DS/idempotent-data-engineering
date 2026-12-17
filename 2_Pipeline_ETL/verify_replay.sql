-- Run on a completed warehouse with no pending source edits.
-- Read the existing snapshot, replay twice, compare all columns and roll back.
.bail on
BEGIN TRANSACTION;
CREATE TEMP TABLE expected_jobs AS FROM priority_mart.priority_jobs_snapshot;
CREATE TEMP TABLE expected_roles AS FROM priority_mart.priority_roles;

CREATE TEMP VIEW replay_diff AS
SELECT count(*) AS different_rows FROM (
    (FROM expected_jobs EXCEPT ALL FROM priority_mart.priority_jobs_snapshot)
    UNION ALL
    (FROM priority_mart.priority_jobs_snapshot EXCEPT ALL FROM expected_jobs)
) AS changes;

CREATE TEMP VIEW check_replay AS
SELECT (SELECT count(*) FROM expected_jobs) AS snapshot_rows,
       CASE WHEN different_rows = 0 THEN 0 ELSE error('Snapshot changed on replay') END AS changed_rows,
       CASE WHEN EXISTS (
           (FROM expected_roles EXCEPT ALL FROM priority_mart.priority_roles)
           UNION ALL
           (FROM priority_mart.priority_roles EXCEPT ALL FROM expected_roles)
       ) THEN error('Role map changed on replay') ELSE 'PASS' END AS roles
FROM replay_diff;

.read 06_batch_updates_priority_mart.sql
SELECT 'first retry' AS attempt, * FROM check_replay;
.read 06_batch_updates_priority_mart.sql
SELECT 'second retry' AS attempt, * FROM check_replay;
ROLLBACK;
