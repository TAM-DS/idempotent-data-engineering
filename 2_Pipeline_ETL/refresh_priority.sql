-- Refresh only from a complete, already loaded warehouse.
.bail on
BEGIN TRANSACTION;
.read 06_batch_updates_priority_mart.sql
COMMIT;
