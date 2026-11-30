-- endpoint-freshness.sql: check and refresh SQL analytics endpoint metadata sync.
-- From "The SQL Server Family: Shared Setup and Comparison" (docs/part-2-sources/sql-server-family.md).
-- Run on the mirrored database's SQL analytics endpoint. Both checks need new metadata sync.
-- The refresh procedure needs workspace Contributor or above permissions.

-- 1. When did each table last receive data, and is any update blocked?
SELECT * FROM sys.dm_db_external_tables_log_status;

-- 2. Refresh one table
DECLARE @refresh_status int;
EXEC @refresh_status = sys.sp_dw_refresh_ext_table "dbo.MirrorSetupProbe";
IF @refresh_status IS NULL OR @refresh_status <> 0
    THROW 50000, 'SQL analytics endpoint table refresh failed.', 1;
-- Repeat the probe query: a successful refresh does not prove source-to-OneLake freshness.
