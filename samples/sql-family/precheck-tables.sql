-- precheck-tables.sql: find columns and keys that mirroring skips or that block a table.
-- From "The SQL Server Family: Shared Setup and Comparison" (docs/part-2-sources/sql-server-family.md).
-- Run in the source database before you choose tables. Read-only.

-- 1. Columns that are skipped, or that stop their table from mirroring
SELECT s.name AS schema_name, t.name AS table_name,
       c.name AS column_name, ty.name AS type_name,
       c.is_computed, c.encryption_type
FROM sys.tables AS t
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
JOIN sys.columns AS c ON c.object_id = t.object_id
JOIN sys.types AS ty ON ty.user_type_id = c.user_type_id
WHERE t.is_ms_shipped = 0
  AND (c.is_computed = 1
       OR c.encryption_type IS NOT NULL
       OR ty.is_user_defined = 1
       OR ty.name IN (N'image', N'text', N'ntext', N'xml', N'timestamp',
                      N'sql_variant', N'geometry', N'geography',
                      N'hierarchyid', N'json', N'vector'))
ORDER BY s.name, t.name, c.column_id;

-- 2. Primary-key and clustered-index columns whose type stops the whole table
SELECT s.name AS schema_name, t.name AS table_name,
       i.name AS index_name, c.name AS column_name,
       ty.name AS type_name, c.scale
FROM sys.tables AS t
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
JOIN sys.indexes AS i ON i.object_id = t.object_id
JOIN sys.index_columns AS ic
  ON ic.object_id = i.object_id AND ic.index_id = i.index_id
JOIN sys.columns AS c
  ON c.object_id = ic.object_id AND c.column_id = ic.column_id
JOIN sys.types AS ty ON ty.user_type_id = c.user_type_id
WHERE t.is_ms_shipped = 0
  AND ic.key_ordinal > 0
  AND (i.is_primary_key = 1
       OR (i.type = 1 AND OBJECTPROPERTY(t.object_id, 'TableHasPrimaryKey') = 0))
  AND (c.is_computed = 1
       OR ty.is_user_defined = 1
       OR ty.name IN (N'geometry', N'geography', N'hierarchyid',
                      N'sql_variant', N'timestamp')
       OR (ty.name IN (N'datetime2', N'datetimeoffset', N'time')
           AND c.scale = 7))
ORDER BY s.name, t.name, ic.key_ordinal;
