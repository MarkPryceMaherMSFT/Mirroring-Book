# Chapter 17: SQL Database in Fabric

> **Part 2: Source Guides**
>
> **Purpose:** Understand, verify and operate the automatic mirror that every SQL database in Fabric writes to OneLake.

**Part index:** [Chapters in Part 2](readme.md)

SQL database in Fabric is a transactional database that runs as a Fabric item, on the same SQL Database Engine as Azure SQL Database. It mirrors itself to OneLake from the moment you create it, so you can analyse operational data without building a pipeline. Your job is to choose which tables reach OneLake, prove that changes arrive, and secure the analytical copy.

## At a glance

| Item | Detail |
| --- | --- |
| Status | GA |
| Mirroring type | Database mirroring (automatic): all supported tables by default, or the tables you choose |
| How data moves | Push: the engine's change feed publishes snapshot and change data to OneLake in the same workspace |
| Gateway | Not needed: replication runs inside Fabric |
| Publishing identity | Fabric-managed; nothing to configure |
| Key limits | 1,000 mirrored tables per database; same workspace only; tables with `json` or `vector` columns are not mirrored |
| Last verified | 27 November 2026 |

## How it works

Creating a SQL database in Fabric provisions two items in the workspace: the database and its SQL analytics endpoint. Mirroring starts at once, with no user action. By default, every supported table and column is mirrored as soon as you create it.

The engine uses the same change feed as Azure SQL Database mirroring, not change data capture (CDC). Snapshot and change data land in a OneLake landing zone, and the replicator converts them into V-Order Delta tables that the SQL analytics endpoint reads. Fabric authenticates with its own managed identities, and the data never leaves your tenant.

![Inside the Microsoft Fabric boundary, the SQL database engine pushes changes through its change feed to OneLake as Delta Parquet; the SQL analytics endpoint, Spark notebooks and Power BI Direct Lake all read from OneLake](../assets/diagrams/chapter-25/diagram-01.png)

*Figure 17.1: Automatic mirroring from SQL database in Fabric to OneLake.*

Mirroring is always on: you cannot turn it off. You can pause it with the stop and start mirroring APIs, for example to add a clustered columnstore index (see [Pause and resume mirroring](#pause-and-resume-mirroring)).

### Two surfaces, two jobs

| Surface | Use it for | Do not use it for |
| --- | --- | --- |
| SQL database | Creating tables and committing inserts, updates and deletes | Analytical queries that would load the operational workload |
| SQL analytics endpoint | Read-only queries over the mirrored Delta tables, analytical views and endpoint security | Writing data |

From the endpoint you can join mirrored tables with warehouses, lakehouses and other mirrored databases in the same workspace, using three-part names. Spark, shortcuts and Direct Lake read the same Delta tables; see [Using Mirrored Data](../part-1-concepts/09%20-%20Using%20Mirrored%20Data.md).

### Differences from Azure SQL Database mirroring

Both use the same mirroring technology; Fabric just sets it up for you.

| Behaviour | [Azure SQL Database](13%20-%20Azure%20SQL%20Database.md) | SQL database in Fabric |
| --- | --- | --- |
| Setup | You configure identity, network, connection and mirror | Automatic when you create the database |
| Table selection | You choose tables | All supported tables by default; choose tables with **Configure Replication** |
| Mirroring control | Start, stop and reconfigure | Always on; pause with the stop and start APIs |
| Point-in-time restore | New database; set up mirroring again | New database; mirroring restarts with a snapshot |
| Capacity or workspace paused or deleted | Manual intervention | Mirror and data paused, resumed or deleted automatically |
| Source table dropped | All data mirrored automatically: replica dropped. Tables chosen manually: replica kept, error shown | Mirrored data dropped from OneLake |

[The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md) compares the whole family.

### Change event streaming

Change event streaming (CES), in preview, is a separate feed: it streams committed inserts, updates and deletes to Fabric Eventstream or Azure Event Hubs as CloudEvents. It runs alongside mirroring, so you do not pause the mirror to use it. To set it up, point a stream group at an eventstream's custom endpoint, as the [Eventstream tutorial for SQL change events](https://learn.microsoft.com/fabric/real-time-intelligence/event-streams/stream-sql-change-events-to-eventstream) shows. Use a SAS key or token, because CES here has no Microsoft Entra authentication, and the Kafka protocol, because AMQP is deprecated.

To read changes from the mirrored Delta tables instead, see the change data feed in [Extended Capabilities](../part-1-concepts/10%20-%20Extended%20Capabilities.md).

## Before you start

You need an active Fabric capacity (a trial works) and the **Admin** or **Member** role in a workspace whose region supports SQL database. Check the region under **Workspace settings** › **Workspace type**. A trial capacity allows three SQL databases and a workspace allows 150. Names must be unique, and a deleted database's name cannot be reused.

Agree the owners before anyone loads data:

| Owner | Decides or prepares |
| --- | --- |
| Capacity or workspace admin | Capacity, region and workspace |
| Data owner | Which tables may go to OneLake |
| Security admin | Access to the database, the endpoint and OneLake, each set separately |
| Network admin | Client access, including Private Link and DNS |
| Operations owner | Monitoring, freshness baseline and schema-change review |

If you are deploying an existing schema, for example from Azure SQL Database, check it first. This query lists columns that will not mirror or that stop their table mirroring:

```sql
SELECT OBJECT_SCHEMA_NAME(c.object_id) AS schema_name,
       OBJECT_NAME(c.object_id)        AS table_name,
       c.name                          AS column_name,
       ty.name                         AS type_name,
       CASE
           WHEN ty.name IN (N'json', N'vector') OR c.encryption_type IS NOT NULL
                THEN 'table not mirrored'
           WHEN c.scale = 7 AND ty.name IN (N'datetime2', N'datetimeoffset', N'time')
                THEN 'precision lost; blocks table if in primary key'
           ELSE 'column skipped'
       END AS effect
FROM sys.columns AS c
JOIN sys.tables AS t  ON t.object_id = c.object_id
JOIN sys.types  AS ty ON ty.user_type_id = c.user_type_id
WHERE ty.name IN (N'json', N'vector', N'image', N'text', N'ntext', N'xml', N'timestamp',
                  N'sql_variant', N'geometry', N'geography', N'hierarchyid')
   OR ty.is_user_defined = 1
   OR c.is_computed = 1
   OR c.encryption_type IS NOT NULL
   OR (ty.name IN (N'datetime2', N'datetimeoffset', N'time') AND c.scale = 7)
ORDER BY schema_name, table_name, column_name;
```

Whole tables are excluded too: look for clustered columnstore indexes (`sys.indexes.type = 5`), and for temporal or ledger history, memory-optimized, graph and external tables (flags in `sys.tables`). Compare the results with [Limits and data types](#limits-and-data-types).

## Network

No network setup is needed for mirroring: replication stays inside Fabric, with no gateway and no source connection.

Client tools that write test data still need a route. The connection policy is fixed at **Default**. Allow outbound TCP 1433 to the regional Azure SQL gateway addresses and TCP 11000–11999 to the regional Azure SQL addresses, using the current Azure service tags. These are Azure SQL gateways, not the on-premises data gateway.

Tools such as SQL Server Management Studio take the server and database names from **Settings** › **Connection strings** and sign in with Microsoft Entra ID, the only method supported.

Tenant-level and workspace-level Private Link both cover the database and its SQL analytics endpoint. Workspace-level Private Link is in preview and needs an F SKU (not a trial or P capacity). Enable it only after the database exists: you cannot create a SQL database in a workspace that already uses it. See [Private links in Microsoft Fabric](https://learn.microsoft.com/fabric/security/security-private-links-overview).

## Set up

The steps keep the SQL Server family numbering. Fabric handles steps 2 to 5.

### Step 1: Check the source and agree owners

Work through [Before you start](#before-you-start): prerequisites, owners and the schema check. The data owner decides which tables may go to OneLake. By default, all of them do.

Then create the database:

1. In the workspace, select **Databases**, then under **New** choose **SQL database**.
1. Enter an approved, unique name and select **Create**. Use a test workspace for your first run.
1. Wait for provisioning. Fabric creates the database and its SQL analytics endpoint, and starts mirroring.

### Step 2: Prepare the publishing identity

Not needed for this source. Fabric manages the identity that publishes to OneLake.

### Step 3: Create the connection principal

Not needed for this source. Fabric connects to the database itself, so there is no mirroring login, user or grant. SQL database in Fabric does not support logins, only database users for Microsoft Entra principals.

### Step 4: Prepare change capture

Not needed for this source. The change feed is built in and switched on with the database. Stored procedures are for monitoring only, so do not run CDC or change-feed configuration procedures.

### Step 5: Open the network path

Not needed for this source. Replication stays inside Fabric. For client access, see [Network](#network).

### Step 6: Create a probe table

Create the probe table from [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md) with **New Query** on the database's **Home** tab. To load the AdventureWorks sample as well, do it first: **Sample data** is offered only for an empty database.

If someone other than the creator will run the test, [share the database](https://learn.microsoft.com/fabric/database/sql/share-sql-manage-permission) with them (**Read**, no additional permissions). After the probe exists, an administrator creates a user for that existing Microsoft Entra principal in the transactional database and grants only the probe's read and write permissions:

```sql
CREATE USER [<EXISTING_ENTRA_TEST_WRITER>] FROM EXTERNAL PROVIDER;
GRANT SELECT, INSERT, UPDATE, DELETE
ON OBJECT::dbo.MirrorSetupProbe
TO [<EXISTING_ENTRA_TEST_WRITER>];
```

Replace the name with the actual directory principal; inspect an existing user instead of rerunning `CREATE`. Item **Read** alone creates no database user and gives no table access. Item permissions can take up to two hours to apply. The SQL analytics endpoint needs its own approved read access; the source table grant does not provide it. Do not give workspace Contributor or item Write just to run this test. See [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md).

### Step 7: Create and start the mirror

There is nothing to create or start: mirroring began with the database. Use this step to choose tables before you load business data. If you already loaded a populated schema, assume its data might have reached OneLake before you changed the selection:

1. Open the database and select the **Replication** tab, then **Configure Replication**.
1. Keep the default (mirror all supported tables), or select only the tables that may go to OneLake. Keep the probe table selected.
1. Save, then select **Replication** › **Monitor replication** and check that every table you expect shows **Running**.

Wait until the probe table shows a recent **Last completed** time; its first rows might arrive in the snapshot or as changes just after it. If you choose tables manually, check **Monitor replication** after every deployment that adds a table, and select new tables in **Configure Replication**.

## Verify

Run the probe test from [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md): write to the SQL database, read from its SQL analytics endpoint, and commit each change. The test passes when both surfaces return the same rows after each insert, update and delete. Microsoft describes change latency as near real time, with no fixed figure, so record your own baseline: each commit time and when the change appears.

Run source diagnostics as an authorised operator. `sys.sp_help_change_feed` needs `CONTROL` or `db_owner` in this database. The error DMV needs `VIEW DATABASE STATE` or a Fabric workspace role; a probe-only writer is not a monitoring principal.

If the database is right but the endpoint is stale:

1. In **Monitor replication**, check the table's status and **Last completed** time.
1. If the table shows **NotSupported**, select its information icon for the reason (Figure 17.2), then check [Limits and data types](#limits-and-data-types).
1. If replication is current but the endpoint is not, check `sys.dm_db_external_tables_log_status` on an endpoint using new metadata sync, and refresh its metadata as the family chapter describes.
1. If replication has stalled, query `sys.dm_change_feed_log_scan_sessions` in the database. If it shows no progress, check `sys.dm_change_feed_errors` and `EXEC sys.sp_help_change_feed;`. Exporting and reseeding can be normal; use the [snapshot phase and retry fields](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md#change-feed-diagnostics) to check progress before escalating.

![Monitor replication table list: dbo.Persons shows Running with 3 rows replicated and a last-completed time, while dbo.Person and dbo.FriendRelationship show NotSupported with their information icons highlighted](../assets/setup/chapter-25/replication-status.png)

*Figure 17.2: Monitor replication flags tables it cannot mirror. Image: Microsoft, from [Monitor Fabric mirrored Fabric SQL database replication](https://learn.microsoft.com/fabric/database/sql/mirroring-monitor), CC BY 4.0.*

## Limits and data types

These limits are specific to SQL database in Fabric; the family chapter compares them with the other SQL sources.

| Level | Limit | Effect |
| --- | --- | --- |
| Database | Same workspace only | You cannot mirror to another workspace |
| Database | 1,000 tables | Tables created beyond the first 1,000 are skipped |
| Table | Primary key with an unsupported type, including `datetime2(7)`, `datetimeoffset(7)` or `time(7)` | Table not mirrored |
| Table | `json` or `vector` column | Table not mirrored; you also cannot `ALTER` a column to these types |
| Table | Temporal or ledger history, Always Encrypted, in-memory, graph or external table | Table not mirrored |
| Table | Clustered columnstore index | Table not mirrored, however you add the index |
| Table | Temporal table | Current table mirrored; history table excluded |
| Table | Views and stored procedures | Not mirrored |
| Column | `image`, `text`, `ntext`, `xml`, `rowversion`/`timestamp`, `sql_variant`, user-defined types, `geometry`, `geography`, `hierarchyid` | Column skipped |
| Column | Computed column | Column skipped |
| Column | `datetime2(7)` | Seventh fractional digit trimmed |
| Column | `datetimeoffset(7)` | Seventh digit and time zone lost |
| Column | Large object (LOB) value over 1 MB | Truncated to 1 MB in OneLake |
| Security | Row-level security, object-level permissions, dynamic data masking, Microsoft Purview sensitivity labels | Not carried to the mirrored data |

A clustered columnstore index can only be added inline in `CREATE TABLE`, or to an existing table after you stop mirroring; either way, that table is not mirrored. On a mirrored table you cannot switch, split or merge partitions, alter the primary key, rebuild partitions with `DATA COMPRESSION = ROW` or `PAGE`, or run `ALTER INDEX ALL`; altering individual indexes by name is fine.

Full-text support is unresolved in the published guidance: the [general database feature matrix](https://learn.microsoft.com/fabric/database/sql/limitations#features-of-azure-sql-database-and-fabric-sql-database) lists it in preview, but the [mirroring limitations](https://learn.microsoft.com/fabric/database/sql/mirroring-limitations#table-level) still say it is unsupported. Do not depend on it without confirming support and testing in a disposable database.

General database limits also apply: column names cannot contain spaces or the characters `, ; { } ( ) \n \t =`, and each database has up to 32 vCores, 4 TB of storage, 1,024 GB of `tempdb` and 50 MB/s of log throughput.

## Operate

Start with the handover checklist in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). There is no gateway to patch and no mirroring credential to rotate; monitor with **Monitor replication** and the checks in [Verify](#verify), and set alerts as [Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md) describes. For this source, also record:

- whether all tables are mirrored or chosen manually, and the chosen list
- the database and SQL analytics endpoint names, capacity and region
- the freshness baseline from your probe test
- who may call the stop and start APIs
- whether the probe table stays for periodic checks or is dropped after sign-off

### Schema changes

Any DDL change to a mirrored table restarts a full snapshot of that table. Review deployments for blocked DDL, unsupported columns and key changes before they run.

Dropping a source table drops its mirrored data from OneLake. If you chose tables manually, confirm this on a disposable table before you rely on it. Adding or removing system versioning changes whether the history table is mirrored.

### Publish results from a columnstore table

A clustered columnstore index (CCI) still prevents native mirroring of that table. To keep the columnstore and make selected rows available in OneLake, maintain a **separate rowstore copy in the source database**. In Fabric SQL, native mirroring publishes the rowstore copy; the refresh job does not need to upload Parquet or use Open Mirroring.

1. Define a rowstore table with an explicit, supported schema and a stable, non-null key. Select only the columns approved for OneLake, and test the type conversions. Choose the copy in **Configure Replication** if you select tables explicitly.
2. Load an initial consistent snapshot. On subsequent runs, compare the copy with a complete, validated source snapshot: update changed keys, insert new keys and delete keys genuinely absent from that snapshot. Use null-safe comparisons and apply the changes in one transaction on the **source database**, not on the SQL analytics endpoint. Do not treat a failed or partial extract as a mass deletion.
3. Record run time, row counts, errors and the last successful source observation. Verify a known insert, update and delete in the mirror. Expect end-to-end delay to include the copy job's cadence as well as native replication, and budget for the extra storage, reads and writes.

The [Fabric Toolbox CCI sample](https://github.com/microsoft/fabric-toolbox/tree/3ff8b6886a752147d2dbb2c6e08fbf6de96c9fd8/scripts/sql-Mirror-CCI-tables) illustrates the initial-copy and set-difference idea. Review it in a test database: it discovers non-replicated tables broadly, not just an approved CCI list, and its all-column `EXCEPT` comparisons and equality joins are not a keyed, null-safe replication design. Use one explicit table, check for duplicate keys and don't schedule the unmodified script in production. For SQL Server 2016–2022, the rowstore copy needs its own primary key and CDC configuration; this pattern isn't native CCI support there either.

### Pause and resume mirroring

Use the SQL database APIs, not the generic mirrored database APIs:

```http
POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/sqlDatabases/{databaseId}/stopMirroring
POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/sqlDatabases/{databaseId}/startMirroring
```

The IDs are in the item's URL, after `/groups/` and `/sqldatabases/`. The caller needs **Read** and **Write** on the database; delegated callers also need the `SQLDatabase.ReadWrite.All` or `Item.ReadWrite.All` scope. Keep access tokens out of saved queries and scripts, and see [Automating Mirroring with the REST API](../part-1-concepts/07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md) for authentication.

Treat a restart as a possible full reseed and schedule it like a repair; the SQL database API references do not promise an incremental resume. Afterwards, watch **Monitor replication** until every expected table shows **Running**, then repeat the freshness test: a successful call does not mean the tables are fresh. Pausing is a database-level control; to exclude tables, use **Configure Replication**.

### Secure the mirrored copy

Database security does not carry over to the analytical copy, so configure the SQL analytics endpoint and OneLake access before you share either. The workspace's access mode decides which controls apply: OneLake security roles, or SQL permissions, policies and masking on the endpoint (OneLake has no dynamic data masking).

Direct Lake on OneLake models do not apply row-level security defined on the SQL analytics endpoint, so protect them with OneLake security. Never grant broad workspace roles to get round a granular access problem. See [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md) and [Secure mirrored data in SQL database](https://learn.microsoft.com/fabric/database/sql/mirroring-secure).

### Load on the database

Snapshots and change-feed processing run against the database, so watch its resource use. Long-running transactions hold log truncation until they commit, and heavy updates and deletes generate more log. The database pauses after a period without user activity, and mirroring does not keep it awake; pending mirroring resumes where it stopped.

### Cost and capacity

- On provisioned Fabric capacity, core replication compute is free.
- Eligible mirrored storage is included up to the provisioned capacity's allowance; scaling the capacity down shrinks that allowance.
- The database's own compute is billed to the capacity.
- While the capacity is paused, replication stops but OneLake storage is still billed.

See [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md).

### Recovery

Never delete the database to reset replication. Point-in-time restore creates a new database that starts mirroring with a fresh snapshot; move consumers to its SQL analytics endpoint once you have verified it.

## Troubleshoot

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| Table shows **NotSupported** (or "Not supported") in **Monitor replication** | Unsupported key type, table feature or data type | Read the information icon; check [Limits and data types](#limits-and-data-types) |
| Column missing from the SQL analytics endpoint | Unsupported type or computed column | Check the column limits |
| New table not mirrored | Tables chosen manually, or more than 1,000 tables | Select it in **Configure Replication**; check the table count |
| Rows stop arriving after a quiet period | The database paused for inactivity | Any user activity resumes both |
| Analytical data stale after a schema change | DDL restarted the table's snapshot | Wait for the reseed in **Monitor replication** |
| Cannot add a clustered columnstore index to an existing table | Not allowed while mirroring runs | Stop mirroring first; the table will not be mirrored |
| Cannot create a database in a Private Link workspace | Workspace Private Link must come after the database | Create the database first, then enable Private Link |
| `sp_help_change_feed` stays in a non-active state without progress | Snapshot is blocked, the feed is disabled, or retries are failing | Check snapshot phase, retry count and `sys.dm_change_feed_errors`; capture evidence before escalating |
| Replication error naming a server principal or security context | A [historical community-reported platform incident](https://community.fabric.microsoft.com/discussions/db_general_discussion/issue-fabric-sql-database-replication-error-to-one-lake/4822961); similar wording alone does not establish the cause | Capture the exact error and change-feed checks; open a support case |

## Further reading

- [Mirroring overview for SQL database in Fabric](https://learn.microsoft.com/fabric/database/sql/mirroring-overview)
- [Limitations for Fabric SQL database mirroring](https://learn.microsoft.com/fabric/database/sql/mirroring-limitations)
- [Frequently asked questions for mirroring Fabric SQL database](https://learn.microsoft.com/fabric/database/sql/mirroring-faq)
- [Monitor Fabric mirrored Fabric SQL database replication](https://learn.microsoft.com/fabric/database/sql/mirroring-monitor)
- [Troubleshoot mirroring from Fabric SQL database](https://learn.microsoft.com/fabric/database/sql/mirroring-troubleshooting)
- [Start and stop SQL database mirroring with the Fabric REST API](https://learn.microsoft.com/fabric/database/sql/start-stop-mirroring-api)
- [Limitations in SQL database in Microsoft Fabric](https://learn.microsoft.com/fabric/database/sql/limitations)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 16: SQL Server 2025](16%20-%20SQL%20Server%202025.md) | **Next:** [Chapter 18: Oracle](18%20-%20Oracle.md)
