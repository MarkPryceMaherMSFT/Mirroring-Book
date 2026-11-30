-- connection-principal-sql-auth.sql: SQL-authenticated connection principal for change-feed sources
-- (Azure SQL Database, Azure SQL Managed Instance on the change feed, SQL Server 2025).
-- From "The SQL Server Family: Shared Setup and Comparison" (docs/part-2-sources/sql-server-family.md).
-- Run each block in the database its comment names. Azure SQL Database has no USE: open a new connection.

-- Run in master
CREATE LOGIN [fabric_login]
WITH PASSWORD = '<REPLACE_WITH_A_UNIQUE_SECRET>';

-- Run in the source database
CREATE USER [fabric_user] FOR LOGIN [fabric_login];
GRANT SELECT,
      ALTER ANY EXTERNAL MIRROR,
      VIEW DATABASE PERFORMANCE STATE,
      VIEW DATABASE SECURITY STATE
TO [fabric_user];
