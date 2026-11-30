-- change-feed-diagnostics.sql: first-line diagnostics for change-feed sources
-- (Azure SQL Database, Azure SQL Managed Instance on the change feed, SQL Server 2025, SQL database in Fabric).
-- From "The SQL Server Family: Shared Setup and Comparison" (docs/part-2-sources/sql-server-family.md).
-- Run in the source database. sys.sp_help_change_feed needs sysadmin, db_owner or CONTROL.
-- Use an authorised operator, not the four-grant connection principal, for that procedure.
-- SQL database in Fabric: the error DMV needs VIEW DATABASE STATE or a workspace role.
-- Healthy table state is 4 (Active).

-- 1. Log scans, errors and table state
SELECT * FROM sys.dm_change_feed_log_scan_sessions;
SELECT * FROM sys.dm_change_feed_errors;
EXEC sys.sp_help_change_feed;

-- 2. Is the change feed keeping up? latency is in seconds
SELECT TOP (10) session_id, start_time, end_time,
       tran_count, error_count, latency
FROM sys.dm_change_feed_log_scan_sessions
ORDER BY start_time DESC;

-- 3. Is mirroring holding the transaction log? Look for REPLICATION
SELECT [name], log_reuse_wait_desc
FROM sys.databases
WHERE is_data_lake_replication_enabled = 1;
