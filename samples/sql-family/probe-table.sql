-- probe-table.sql: probe-table test for every SQL source (create, insert, update, delete, compare).
-- From "The SQL Server Family: Shared Setup and Comparison" (docs/part-2-sources/sql-server-family.md).
-- Part 1 runs once on the source. Run parts 2 and 4 on the source and on the SQL analytics endpoint.
-- Run each statement in part 3 on its own, on the source, and wait for both sides to match.

-- 1. Create and seed the probe (source, once)
IF OBJECT_ID(N'dbo.MirrorSetupProbe', N'U') IS NOT NULL
    THROW 50000, 'Probe table already exists; choose a new approved name.', 1;

CREATE TABLE dbo.MirrorSetupProbe
(
    ProbeId int NOT NULL PRIMARY KEY,
    Note varchar(40) NOT NULL,
    ChangedAt datetime2(6) NOT NULL
);
INSERT dbo.MirrorSetupProbe (ProbeId, Note, ChangedAt)
VALUES (1, 'snapshot', SYSUTCDATETIME()),
       (2, 'before-update', SYSUTCDATETIME());

-- 2. Compare rows (source and SQL analytics endpoint)
SELECT ProbeId, Note, ChangedAt
FROM dbo.MirrorSetupProbe
ORDER BY ProbeId;

-- 3. Changes (source only, one statement at a time)
INSERT dbo.MirrorSetupProbe (ProbeId, Note, ChangedAt)
VALUES (3, 'insert-check', SYSUTCDATETIME());
UPDATE dbo.MirrorSetupProbe
SET Note = 'update-check', ChangedAt = SYSUTCDATETIME()
WHERE ProbeId = 2;
DELETE FROM dbo.MirrorSetupProbe WHERE ProbeId = 1;

-- 4. Compare counts (source and SQL analytics endpoint)
SELECT COUNT(*) AS row_count, MAX(ChangedAt) AS latest_change
FROM dbo.MirrorSetupProbe;
