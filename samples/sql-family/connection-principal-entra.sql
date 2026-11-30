-- connection-principal-entra.sql: Microsoft Entra connection principal for change-feed sources
-- (organisational account, service principal or workspace identity).
-- Sources: Azure SQL Database, Azure SQL Managed Instance on the change feed, SQL Server 2025.
-- Workspace identity is supported here only for Azure SQL Database. Fabric SQL database has no logins.
-- From "The SQL Server Family: Shared Setup and Comparison" (docs/part-2-sources/sql-server-family.md).
-- Run each block in the database its comment names. Azure SQL Database has no USE: open a new connection.
-- For duplicate service-principal display names, use the chapter's WITH OBJECT_ID repair
-- with the service-principal object ID (not client ID), and map the user/grants to the login alias.

-- Run in master, as the Microsoft Entra administrator
CREATE LOGIN [<EXISTING_ENTRA_PRINCIPAL_NAME>] FROM EXTERNAL PROVIDER;

-- Run in the source database
CREATE USER [<EXISTING_ENTRA_PRINCIPAL_NAME>]
FOR LOGIN [<EXISTING_ENTRA_PRINCIPAL_NAME>];
GRANT SELECT, ALTER ANY EXTERNAL MIRROR,
      VIEW DATABASE PERFORMANCE STATE, VIEW DATABASE SECURITY STATE
TO [<EXISTING_ENTRA_PRINCIPAL_NAME>];
