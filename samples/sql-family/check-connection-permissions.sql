-- check-connection-permissions.sql: confirm the connection principal has the four permissions.
-- From "The SQL Server Family: Shared Setup and Comparison" (docs/part-2-sources/sql-server-family.md).
-- Run as the connection principal, connected to the source database. Expect four rows.

SELECT DB_NAME() AS database_name, USER_NAME() AS database_user;
SELECT permission_name
FROM sys.fn_my_permissions(NULL, 'DATABASE')
WHERE permission_name IN
      ('SELECT', 'ALTER ANY EXTERNAL MIRROR',
       'VIEW DATABASE PERFORMANCE STATE', 'VIEW DATABASE SECURITY STATE');
