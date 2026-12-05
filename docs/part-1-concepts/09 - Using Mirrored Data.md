# Chapter 9: Using Mirrored Data

> **Part 1: Concepts and Architecture**
>
> **Purpose:** Query mirrored tables with SQL and Spark, combine them with other Fabric data, and choose the right Power BI storage mode.

**Part index:** [Chapters in Part 1](readme.md)

A mirrored database is a read-only analytical copy that you can query, join with other Fabric data and report on. This chapter covers the ways to read it. Who can read what on each path is in [Securing Mirrored Data](05%20-%20Securing%20Mirrored%20Data.md), so read that chapter before you add consumers.

Mirroring does not copy source row-level security, column-level security or masking. SQL rules on the SQL analytics endpoint protect SQL queries only. Spark, direct OneLake access and Direct Lake on OneLake models ignore them, so protect those paths with OneLake security roles.

![A mirrored database of Delta tables in OneLake feeds five consumers: the SQL analytics endpoint for queries and cross-database joins within one workspace, Spark notebooks, Power BI in Direct Lake or DirectQuery mode, shortcuts that appear as Lakehouse tables without copying data, and external SQL clients and Delta readers](../assets/diagrams/chapter-08/diagram-01.png)

*Figure 9.1: Ways to use a mirrored database.*

## Query with the SQL analytics endpoint

- Mirrored tables are read-only: `INSERT`, `UPDATE` and `DELETE` are not supported.
- You can create views, functions and stored procedures. They are metadata objects and do not write to the mirrored tables.
- New tables and columns appear after metadata sync. If one is missing, select **Refresh** in the endpoint's **Explorer** toolbar. [The Anatomy of a Mirrored Database](04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) explains metadata sync and the full freshness check.
- The endpoint shares the Fabric Data Warehouse engine, so new T-SQL query features, such as [`QUALIFY`](https://learn.microsoft.com/sql/t-sql/queries/select-qualify-clause-transact-sql?view=fabric) and the [regular-expression functions](https://learn.microsoft.com/fabric/data-warehouse/regular-expressions), work there too. Check each feature's page for its status before you rely on it.

To connect a client tool, use the endpoint's SQL connection string as the server name. Get Mirrored Database also returns it as `sqlEndpointProperties.connectionString`.

### Recreate source views on the endpoint

Mirroring SQL tables does not deploy their views, stored procedures or grants. Script the approved view definitions from the source database (`sys.views` joined to `sys.sql_modules` exposes the definitions your identity may read). Put them in source control and build the views in dependency order after the mirrored tables are visible. Use `CREATE OR ALTER VIEW` in its own batch so you can run the deployment again. Record failures by object rather than silently skipping them.

Review the definitions before deploying: map source schema and database names to their endpoint names, remove or replace unsupported syntax, and check for dependencies such as tables that are not mirrored, functions or linked servers. An encrypted definition can be unavailable. Reapply and test permissions in Fabric; don't copy the source's grants or assume the view exposes the same rows under a different identity. Use the [view-only sharing pattern](05%20-%20Securing%20Mirrored%20Data.md#share-a-view-without-sharing-the-base-table) when readers should not query base tables. If you need a physical copy of a view's results, load an approved table or use a custom publisher, rather than expecting the endpoint view to do the copying.

### Long strings

The SQL analytics endpoint supports `varchar(max)` up to 16 MB, but each source has its own string or JSON projection limit:

| Mirrored source | `varchar(max)` limit |
| --- | --- |
| SQL Server, Azure SQL Database, Azure SQL Managed Instance | 1 MB |
| SQL database in Fabric | 1 MB |
| Azure Cosmos DB | 2 MB |
| Cosmos DB in Fabric | The [general mirroring guide](https://learn.microsoft.com/fabric/mirroring/troubleshooting#some-of-the-data-in-my-column-appears-to-be-truncated) lists 2 MB, but the [native Cosmos DB limitations](https://learn.microsoft.com/fabric/database/cosmos-db/limitations) warn of 8 KB JSON truncation. Test a known long document on your native endpoint. |

Tables first mirrored before 18 November 2025 still use `varchar(8000)` and truncate longer strings. To check, run:

```sql
SELECT TABLE_SCHEMA, TABLE_NAME, COLUMN_NAME, CHARACTER_MAXIMUM_LENGTH
FROM INFORMATION_SCHEMA.COLUMNS
WHERE DATA_TYPE = 'varchar'
ORDER BY CHARACTER_MAXIMUM_LENGTH;
```

A length of -1 means `varchar(max)`; `varchar(8000)` holds up to 8,000 bytes, not necessarily 8,000 characters in UTF-8. Compare a known long value at the source, in Spark, and at the endpoint (`DATALENGTH` reports bytes in SQL). If the value is short in OneLake, endpoint settings will not restore it. If only SQL is short, check the endpoint's projection and metadata version. Where the source supports mirrored-table removal and resnapshotting, moving an older table to `varchar(max)` requires removing it and adding it back. Plan for the deleted replica and reload. Do not assume Fabric SQL's Configure Replication picker purges previously mirrored data; follow its source-specific procedure.

Through a Lakehouse shortcut, the Lakehouse's own SQL analytics endpoint applies its limits: it truncates strings at 8 KB unless it uses new metadata sync.

## Read mirrored tables with Spark

Spark reads Delta in OneLake without waiting for SQL metadata sync. Start a fresh read to check a committed change; a cached result or a read pinned to an earlier Delta version won't show it.

### Create a shortcut in a Lakehouse

1. Open a Lakehouse, or create one.
2. Select **Get data** › **New shortcut**, then **Microsoft OneLake**.
3. Select the mirrored database, then the tables you want.
4. Select **Next**, then **Create**.

The shortcuts appear as Lakehouse tables. To start a notebook, select **...** next to a table, then **Open in notebook** › **New notebook**.

![Lakehouse explorer listing shortcut tables from a mirrored database, with the menu for one table open at Open in notebook, offering New notebook or Existing notebook, beside a preview of the table's rows](../assets/setup/chapter-08/mirrored-shortcut-open-notebook.png)

*Figure 9.2: Opening a shortcut to a mirrored table in a notebook. Image: Microsoft, from [Explore data in your mirrored database with notebooks](https://learn.microsoft.com/fabric/mirroring/explore-onelake-shortcut), CC BY 4.0.*

A shortcut does not copy data. Its effective identity and access mode determine access at the shortcut and the target: delegated reads can use an owner or connection identity rather than the viewer. For OneLake-secured mirrored tables, preserve the supported user-identity path and producer rules described in [Securing Mirrored Data](05%20-%20Securing%20Mirrored%20Data.md). Use shortcuts for notebooks and cross-workspace access, then test both allowed and denied identities.

### Count rows in Spark

In a notebook attached to that Lakehouse:

```python
# Read through the Lakehouse shortcut
orders = spark.read.table("Orders")
print("Rows in OneLake:", orders.count())

# Or read the Delta table by path, without a shortcut.
# Take the IDs from oneLakeTablesPath in the Get Mirrored Database response.
path = "abfss://<workspaceId>@onelake.dfs.fabric.microsoft.com/<mirroredDatabaseId>/Tables/dbo/Orders"
print("Rows by path:", spark.read.format("delta").load(path).count())
```

Older mirrors that flatten schemas into table names have no schema folder, so leave `dbo/` out of the path and use the table's folder name. Then count the same table in the SQL analytics endpoint:

```sql
SELECT COUNT_BIG(*) AS endpoint_rows
FROM dbo.Orders;
```

Compare the same authorised rows and a consistent observation window. If Spark has a committed change that SQL cannot see, check metadata sync and refresh the endpoint. If neither path has the change, check **Monitor replication** and source capture. Different security identities or concurrent writes can also explain different counts.

### Browse the mirrored files

From the mirrored item's SQL analytics endpoint, open the table's **Properties** and copy its OneLake **URL**. In [Azure Storage Explorer](https://learn.microsoft.com/fabric/mirroring/explore-data-directly#access-onelake-files-with-azure-storage-explorer), sign in with the authorised account, choose **ADLS Gen2 container or directory**, use OAuth, and paste the URL. Browse `_delta_log` to investigate commits or compaction. Read rows through Delta, not by opening arbitrary Parquet files. The managed `Tables` area is read-only; a browser cannot enforce row or column filters, so protected file access can be blocked even when a permitted SQL query works.

### Compare retained snapshots

For mirrored Delta tables, use the table history to choose two retained versions, then read each with `spark.read.format("delta").option("versionAsOf", version).load(path)`. Version and commit times are on the OneLake side, not timestamps of the source transaction. Test that both reads work: a retained log entry is not proof the old data files still exist.

For a supported SQL analytics endpoint, [T-SQL time travel](https://learn.microsoft.com/fabric/data-warehouse/time-travel) is in preview. The documented requirement is an endpoint **created with** new metadata sync; don't infer that every migrated endpoint or shortcut supports it. Replace the sample timestamp with a UTC time inside the table's available history, at or after its first visible snapshot:

```sql
SELECT OrderID, TotalAmount
FROM dbo.Orders
OPTION (FOR TIMESTAMP AS OF '2026-12-01T10:00:00');
```

Run two statements with different timestamps: the hint applies to the whole statement, so a join cannot give different time points to its two sides. Compare the results on a stable key: missing before means insert, missing after means delete, and a changed value for a common key means update. Without a key, a set difference cannot distinguish an update from a delete plus an insert or count identical duplicates. This shows net differences, not intermediate events. Reject future dates, missing history and incompatible columns; don't silently change the time requested.

### Other Delta readers

- Read through the Delta log with a Delta-aware reader. Reading the Parquet files on their own can return obsolete rows or miss changes.
- OneLake exposes [ADLS Gen2-compatible APIs](https://learn.microsoft.com/fabric/onelake/onelake-access-api), so Azure Databricks and other Spark engines can read mirrored tables with Microsoft Entra authentication. Tables protected by OneLake row or column rules need an engine that [supports OneLake security](https://learn.microsoft.com/fabric/onelake/security/read-secured-data).
- The [OneLake Table Read API](https://learn.microsoft.com/fabric/onelake/table-apis/table-apis-overview), in preview, returns table data as Apache Arrow and applies OneLake security. Its token audience is Azure Storage, not the Fabric API.
- The [OneLake Iceberg table APIs](https://learn.microsoft.com/fabric/onelake/table-apis/iceberg-table-apis-overview) cannot write to mirrored tables. Change the data at the source.
- [OneLake Catalog](https://learn.microsoft.com/fabric/governance/onelake-catalog-overview) lists mirrored tables, so people can find them without opening each item. Finding a table does not grant access to its data.

## Tools

| Tool | Connects through | Notes |
| --- | --- | --- |
| SQL Server Management Studio (SSMS) | SQL analytics endpoint (TDS) | Read-only access to mirrored tables |
| Visual Studio Code with the MSSQL extension | SQL analytics endpoint (TDS) | Querying and development |
| DBeaver | JDBC, with the SQL Server driver | Community tool with broad compatibility |
| Excel | **Get Data** › SQL Server | Reads mirrored tables |
| Tableau | SQL Server connector | Read-only analytics |
| Power BI Desktop | Direct Lake, DirectQuery or Import | See the next section |
| Fabric notebooks | OneLake, through Spark | Read Delta tables directly |
| Azure Databricks and Apache Spark | OneLake ABFS (ADLS Gen2 API) | Read Delta tables directly |

Azure Data Studio is retired, so use SSMS or Visual Studio Code with the MSSQL extension instead. See [Azure Data Studio retirement](https://learn.microsoft.com/sql/tools/whats-happening-azure-data-studio?view=sql-server-ver17).

## Cross-database queries

Within one workspace, the SQL analytics endpoint can join mirrored tables with warehouses and other SQL analytics endpoints. Use three-part names, `[item].[schema].[table]`, where the first part is the Fabric item name:

```sql
SELECT
    m.OrderID,
    m.OrderDate,
    m.TotalAmount,
    w.CustomerSegment
FROM
    [SalesMirror].[dbo].[Orders] AS m
INNER JOIN
    [SalesWarehouse].[dbo].[CustomerSegments] AS w
    ON m.CustomerID = w.CustomerID
WHERE
    m.OrderDate >= '2024-01-01';
```

Three-part names do not reach other workspaces. For a mirror in another workspace, create a shortcut in a Lakehouse in your workspace and query it through that Lakehouse. See [Write a cross-database query](https://learn.microsoft.com/fabric/data-warehouse/query-warehouse#write-a-cross-database-query).

### Give consumers a separate SQL endpoint

For a reporting team or a workload that needs its own compute, create a Lakehouse in its consumer workspace. Under **Tables**, add shortcuts to the approved mirrored tables. Start with individual `dbo` table shortcuts; for other eligible schemas, a [schema shortcut](https://learn.microsoft.com/fabric/data-engineering/lakehouse-schemas#bring-multiple-tables-with-schema-shortcut) can register more than one table. Refresh the consumer endpoint once the shortcuts exist, then deploy any required SQL views and procedures there. Schedule deployment of changed SQL objects separately: the shortcuts track data, not SQL definitions or grants.

This is a second read surface over the **same files**, not a second mirror, a read replica with failover, or an independent backup. Both endpoints still depend on the producer data. Configure and test the actual access modes and principals at both ends, especially for OneLake-secured shortcuts. Put the consumer on separate capacity if the goal is to isolate query load, measure real concurrency and cost, and route clients to their intended endpoint. There is no automatic load balancing or scaling guarantee.

### Diagnose a slow read before copying data

First prove the data is current. Then compare a selective SQL query with a full scan, check [Query Insights](https://learn.microsoft.com/fabric/data-warehouse/query-insights) for run time and actual scan volume, and check capacity pressure. An authorised operator on a supported Lakehouse SQL analytics endpoint can inspect one registered table at a time:

```sql
EXEC sys.sp_get_table_health_metrics @table_name = 'dbo.Orders';
```

The [procedure](https://learn.microsoft.com/sql/relational-databases/system-stored-procedures/sp-get-table-health-metrics-transact-sql?view=fabric) reports the snapshot and checkpoint versions, file count and size distribution, deleted rows and the highest-priority anomaly. If the procedure isn't available for a particular shortcut or item type, inspect its Delta metadata with a supported reader. For an estate review, collect the results and any errors with the table name and UTC collection time. An anomaly is diagnostic only: don't run `OPTIMIZE` on the managed mirror or through a shortcut.

For very large exports, benchmark a streamed SQL result against materialising only the authorised result in a separate writable Warehouse or Lakehouse and reading it with a Delta-aware client. Include the cost and time of creating, storing and cleaning up that copy. The break-even point is workload-specific; the mirrored endpoint itself is read-only.

## Power BI

### Which storage mode?

| Mode | Choose it when | Security that applies |
| --- | --- | --- |
| Direct Lake on OneLake | You secure data with OneLake roles and want Direct Lake speed with no fallback | OneLake security. SQL RLS on the endpoint is not applied. |
| Direct Lake on SQL | You need SQL views, or SQL RLS on the endpoint | The endpoint's permissions. Views and SQL RLS fall back to DirectQuery. |
| DirectQuery | Reports should query the endpoint rather than an imported copy | The endpoint's permissions, for the viewer or the connection's identity |
| Import | You want a cached model, Power Query transformations or scheduled refresh | Semantic-model RLS. Source SQL rules apply only to the refresh identity. |

![Delta Parquet files in OneLake are read by direct file access into a Direct Lake semantic model in Power BI, which serves reports and dashboards](../assets/diagrams/chapter-08/diagram-02.png)

*Figure 9.3: Direct Lake reads Delta files from OneLake (SQL-based discovery and DirectQuery fallback are not shown).*

### Direct Lake

Direct Lake loads Delta data into the model's engine on demand, without an Import copy. Its refresh, called framing, only updates the model's references to the latest Delta files, so it usually takes a few seconds. With automatic updates on, the model follows the mirror without a schedule, but a mirrored change still takes a little time to reach every report.

- **Direct Lake on OneLake** reads the Delta tables directly and never falls back to DirectQuery.
- **Direct Lake on SQL** uses the SQL analytics endpoint to discover tables and check permissions. It falls back to DirectQuery for SQL views and SQL-based granular access control. If you disable fallback, those queries fail instead.

Check the source item in the [Direct Lake support table](https://learn.microsoft.com/fabric/fundamentals/direct-lake-overview#supported-fabric-data-sources). For example, Cosmos DB **in Fabric** supports Direct Lake on OneLake but not Direct Lake on SQL.

With single sign-on (SSO), Direct Lake on OneLake checks each viewer's OneLake access. With a fixed-identity connection and SSO turned off, it uses that identity instead. Microsoft strongly recommends a fixed-identity cloud connection when you use semantic-model RLS. The model owner also needs access to the tables for framing. Test as an intended viewer and as someone who must be denied, following [Integrate Direct Lake security](https://learn.microsoft.com/fabric/fundamentals/direct-lake-security-integration).

Check these constraints early:

- The model must be in the same region as the mirrored database's workspace. Otherwise, create a Lakehouse in the model's region with shortcuts to the tables, and build the model on that.
- Direct Lake uses cloud connections only; it cannot work through any gateway.
- Deployment pipeline data source rules do not work with Direct Lake on OneLake. Use M parameters and parameter rules instead.
- Each capacity size has guardrails for files, row groups and rows per table. Above them, a Direct Lake on OneLake refresh fails and Direct Lake on SQL falls back to DirectQuery. See the [Direct Lake overview](https://learn.microsoft.com/fabric/fundamentals/direct-lake-overview).

### Create a semantic model

1. Open the mirrored database in Fabric.
2. Select **Create semantic model**.
3. Choose the tables to include.
4. Let Fabric create the model in the same workspace, then build reports on it.

### DirectQuery and Import

- **DirectQuery** queries the SQL analytics endpoint under its access rules. It does not remove source replication or metadata sync lag, and visuals can show cached results until they query again.
- **Import** copies the data into the model on a schedule. Mirroring keeps running during an import refresh. Rules on the endpoint apply to the refresh identity only, so recreate per-viewer rules as semantic-model RLS.

## Further reading

- [Explore data in your mirrored database with notebooks](https://learn.microsoft.com/fabric/mirroring/explore-onelake-shortcut)
- [Write a cross-database query](https://learn.microsoft.com/fabric/data-warehouse/query-warehouse#write-a-cross-database-query)
- [Direct Lake overview](https://learn.microsoft.com/fabric/fundamentals/direct-lake-overview)
- [Integrate Direct Lake security](https://learn.microsoft.com/fabric/fundamentals/direct-lake-security-integration)
- [OneLake access and APIs](https://learn.microsoft.com/fabric/onelake/onelake-access-api)
- [What is the SQL analytics endpoint for a lakehouse?](https://learn.microsoft.com/fabric/data-engineering/lakehouse-sql-analytics-endpoint)
- [Troubleshoot Fabric mirrored databases](https://learn.microsoft.com/fabric/mirroring/troubleshooting)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 8: Deploying Mirrored Databases with CI/CD](08%20-%20Deploying%20Mirrored%20Databases%20with%20CICD.md) | **Next:** [Chapter 10: Extended Capabilities](10%20-%20Extended%20Capabilities.md)
