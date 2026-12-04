# Chapter 4: The Anatomy of a Mirrored Database

> **Part 1: Concepts and Architecture**
>
> **Purpose:** Understand what Fabric creates when you mirror a source, how the replicator behaves, and how to check that a change has reached the SQL analytics endpoint.

**Part index:** [Chapters in Part 1](readme.md)

When you create a mirrored database, Fabric creates two items:

1. The **mirrored database**, which owns the landing zone, the Delta tables, the replicator, the replication settings and the monitoring state.
2. The **SQL analytics endpoint**, a read-only T-SQL surface over the mirrored tables.

Think of the mirrored database as the ingestion and storage layer, and the endpoint as a SQL query layer. Spark, Power BI Direct Lake and other Delta readers read the same tables without going through the endpoint, as [Using Mirrored Data](09%20-%20Using%20Mirrored%20Data.md) shows.

This chapter applies to database mirroring and Open Mirroring. It does not apply to metadata mirroring, which creates shortcuts instead of replicated tables: see [Catalog Federation: Mirroring Metadata, Not Data](../part-2-sources/25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md). Nor does it apply to Dataverse Link to Fabric, which creates a lakehouse of shortcuts: see [Dataverse Link to Fabric](../part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md).  (Metadata mirroring is a lakehouse with shortcuts and a SQL endpoint.)

## Storage: the landing zone and Delta tables

![1.00](../assets/diagrams/chapter-04/diagram-01.png)

*Figure 4.1: Storage architecture, from landing zone to Delta tables.*

### The landing zone

The landing zone is a staging area inside the mirrored database. Change files arrive there then the replicator applies them to the tables.

* Fabric manages it. Native connectors stage their files internally, so you never need to touch them.
* For Open Mirroring, the landing zone is the contract between your publisher and Fabric. [The Landing-Zone Contract](../part-3-open-mirroring/38%20-%20The%20Landing-Zone%20Contract.md) defines the file format and folder layout.
* Fabric cleans up processed files itself. That cleanup is not Delta `VACUUM`, and it is not a checkpoint your publisher can rely on.

### Delta tables

The replicator writes the change files to Delta tables in OneLake. These are the tables that SQL, Spark and Direct Lake read.

* The Delta log records each table's state and the order in which changes were applied.
* Any Delta reader that supports the table's Delta features, and has access, can read them.
* The mirrored database owns the tables. Treat them as read-only: change data at the source, or through your Open Mirroring publisher, never by writing to the Delta files. See [Explore mirrored data directly](https://learn.microsoft.com/fabric/mirroring/explore-data-directly).
* Source schemas are kept as schemas, and column names with spaces or special characters are kept by using Delta column mapping.
* Delta change data feed is an optional, paid extended capability for supported replicated tables. Confirm the source's own support before enabling it; metadata shortcuts do not gain a change feed automatically. You turn it on per mirrored database, and it writes extra `_change_data` files. See [Extended Capabilities](10%20-%20Extended%20Capabilities.md).

### Retention and VACUUM

Mirroring runs Delta `VACUUM` automatically. It deletes files that the Delta log no longer references once they are older than the retention threshold. The threshold is an age limit, not a schedule.

| Setting                                                                        | Value        |
| ------------------------------------------------------------------------------ | ------------ |
| Range                                                                          | 1 to 30 days |
| Default for mirrors created in the portal since mid-June 2025                  | 1 day        |
| Default for older mirrors, and for API-created mirrors that do not set a value | 7 days       |

When you choose a value:

* A longer threshold keeps older files for Delta time travel, but stores more data. One day means a file-age threshold, not one retained table version. Retention does not enable a read-path feature or act as an audit archive; see [comparing retained snapshots](09%20-%20Using%20Mirrored%20Data.md#compare-retained-snapshots).
* If you read the change data feed, read it more often than the retention period, or you will lose changes.
* Always set it in automated deployments (`retentionInDays` in the definition), so that every environment matches. [Automating Mirroring with the REST API](07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md) shows the definition.

In the portal, open the mirrored database's **Settings**, select **Delta table management**, set **Retention threshold** under **Remove unreferenced files**, and select **Apply**. The **Enable delta change data feed** checkbox on the same tab is a separate choice; you do not need it to change retention.

![1.00](../assets/setup/chapter-04/delta-table-retention-settings.png)

*Figure 4.2: Setting the retention threshold for mirrored Delta tables.*

Fabric also manages the tables' file layout (V-Order) and maintenance, so do not run your own `OPTIMIZE` or `VACUUM` against mirrored tables. Metadata mirrors are different: Fabric does not maintain the source files behind their shortcuts. See [table maintenance for mirrored data](https://learn.microsoft.com/fabric/fundamentals/table-maintenance-optimization#optimize-mirrored-data).

### Inspect automatic table maintenance

With approved direct file access, inspect the table's Delta history from Spark. Use the table's actual OneLake **ABFS path**, not its landing-zone URL:

```python
from delta.tables import DeltaTable

table_path = "abfss://<workspaceId>@onelake.dfs.fabric.microsoft.com/<itemId>/Tables/dbo/Orders"
history = DeltaTable.forPath(spark, table_path).history(10)
history.select("version", "timestamp", "operation", "operationMetrics").show(truncate=False)
```

In a small test with 50 individual inserts, a compaction commit replaced multiple data files with one. Those Delta `remove` and `add` actions described a file rewrite, not source deletes and inserts. Do not use the test's write count as a maintenance schedule: source transactions, replication batches and Delta commits are different things. Compaction changes the active file layout; `VACUUM` later removes unreferenced files. A version can still appear in the log after the files needed to read it have expired.

## The replicator

The replicator is the managed process that turns incoming change files into Delta tables. Who does the rest of the work depends on the source:

| Task                                            | Native connectors                                         | Open Mirroring                                  |
| ----------------------------------------------- | --------------------------------------------------------- | ----------------------------------------------- |
| Connect to the source                           | Fabric, through a connection or a source-side integration | Your publisher                                  |
| Capture changes                                 | The connector, using the source's change mechanism        | Your publisher                                  |
| Track the source position (for example, an LSN) | The connector                                             | Your publisher, with its own checkpoints        |
| Write change files to the landing zone          | The connector or the source engine                        | Your publisher                                  |
| Apply inserts, updates and deletes to Delta     | Fabric                                                    | Fabric                                          |
| Retry transient failures                        | Fabric                                                    | Fabric, plus your publisher for its own uploads |

The replicator adapts to the rate of change: it backs off when a source is quiet and responds quickly when changes arrive often. This applies to push sources too; SQL Server 2025 can publish changes as often as every 15 seconds. [How Data Moves: Push, Pull and Shortcuts](03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md) explains the patterns.

### Lifecycle

![1.00](../assets/diagrams/chapter-04/diagram-02.png)

*Figure 4.3: Replicator lifecycle.*

This is a conceptual model. It does not map one-to-one to the status values in the portal and REST API, which [Monitoring a Mirrored Database](06%20-%20Monitoring%20a%20Mirrored%20Database.md) explains.

* **Initial snapshot:** Fabric loads the selected tables in full.
* **Incremental replication:** after the snapshot, Fabric applies changes only.
* **Retrying:** after a transient problem, Fabric waits and retries without leaving incremental replication.
* **Stopped:** an operator stopped replication.
* **Failed:** replication cannot continue without intervention.

### Stop, start and resume

* **Stop replication** stops incremental replication and leaves the OneLake files as they are.
* **Start replication** will trigger a full reseed of all the tables, depending on the source. Never use stop and start as a harmless refresh.
* **Pausing the capacity** stops mirroring, and you cannot open the item. After you resume the capacity, select **Resume replication** on a paused mirror. Resuming from the old position depends on the source retaining the needed change history or log position. A long pause or log pressure can force a reseed. Before planned downtime, check the source's retention and log headroom; afterwards, verify a known change reached the replica. See [Troubleshoot Fabric mirrored databases](https://learn.microsoft.com/fabric/mirroring/troubleshooting#changes-to-fabric-capacity).

## Create and manage a mirrored database

You can create a mirrored database in the Fabric portal, with the REST API ([Automating Mirroring with the REST API](07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md)) or through deployment ([Deploying Mirrored Databases with CI/CD](08%20-%20Deploying%20Mirrored%20Databases%20with%20CICD.md)). In the portal:

1. Open the target workspace.
2. Select **New item** and choose the source.
3. Select or create the Fabric connection that holds the source credentials.
4. Choose whether to mirror all data or selected tables.
5. Start mirroring. The initial snapshot begins.

Each source chapter in Part 2 has the full procedure. Watch table status, latency and errors as described in [Monitoring a Mirrored Database](06%20-%20Monitoring%20a%20Mirrored%20Database.md).

### Limits and behaviours to plan for

| Limit or behaviour                                       | What happens                                                                                                                                 | What to do                                                                                                                           |
| -------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| 1,000 tables in the general mirrored-database contract   | Monitoring shows "The tables count might exceed the limit, there could be some tables missing."                                              | Mirror fewer tables within the source's supported scope. Do not drop operational tables to silence a warning.                        |
| 1 TB of change data per mirrored database per day        | "The replication is being throttled and expected to continue at YYYY-MM-DDTHH:MM:ss."                                                        | Wait for throttling to end. Plan large backfills around the limit.                                                                   |
| Removing a table from the mirror                         | Its data is deleted from OneLake.                                                                                                            | Copy anything you still need first.                                                                                                  |
| A source table is dropped                                | If you mirror all data, the mirrored table is deleted. With selected tables, it stays and monitoring shows "The source table doesn't exist". | Remove the table from the configuration when you are ready.                                                                          |
| A source schema is dropped                               | It stays as an empty schema in the SQL analytics endpoint.                                                                                   | No action needed.                                                                                                                    |
| Changing the source database                             | Not supported.                                                                                                                               | Create a new mirrored database.                                                                                                      |
| Views at the source                                      | Source view definitions are not replicated. Snowflake Mirroring Views can copy results as tables.                                            | Recreate view definitions in the [SQL analytics endpoint](09%20-%20Using%20Mirrored%20Data.md#recreate-source-views-on-the-endpoint) |
| Mirrors created before schema and column-mapping support | Schemas are flattened into table names; columns with special characters may be missing.                                                      | Recreate the mirror to get schemas; remove and re-add tables to get the columns.                                                     |
| Capacity paused                                          | Replication stops, and mirrored storage is billed.                                                                                           | Resume the capacity, then select **Resume replication**.                                                                             |
| Capacity scaled down                                     | The free mirroring storage allowance (1 TB per capacity unit) shrinks.                                                                       | Check mirrored storage first: see [Cost and Capacity](11%20-%20Cost%20and%20Capacity.md).                                            |
| Warehouses and SQL analytics endpoints per workspace     | At most 150 combined, and each mirrored database adds an endpoint.                                                                           | Spread large estates across workspaces.                                                                                              |
| Item owner                                               | Cannot be changed.                                                                                                                           | Create production mirrors with an automation identity: see [Securing Mirrored Data](05%20-%20Securing%20Mirrored%20Data.md).         |
| Long strings                                             | Limits vary by source, and older tables use `varchar(8000)`.                                                                                 | See [Using Mirrored Data](09%20-%20Using%20Mirrored%20Data.md).                                                                      |

<br />

Apply the source chapter's eligibility and DDL rules before using this general table. Native Fabric databases, application-managed publishers and metadata catalogs can have different limits or deletion behaviour.

## The SQL analytics endpoint

Every mirrored database, including an open mirrored database, has one SQL analytics endpoint. Fabric creates it with the mirrored database. It runs the Fabric Data Warehouse engine and is read-only over the mirrored tables, but you can add your own views, functions and stored procedures. Connect from the SQL query editor, SQL Server Management Studio, Visual Studio Code with the MSSQL extension or another SQL client, as [Using Mirrored Data](09%20-%20Using%20Mirrored%20Data.md) describes. Access control for the endpoint is in [Securing Mirrored Data](05%20-%20Securing%20Mirrored%20Data.md).

### Metadata sync

Replication and metadata sync are separate steps. The replicator commits changes to the Delta tables in OneLake. Metadata sync then reads the Delta logs and updates the endpoint: it finds new or dropped tables, schema changes and new data. So a change can be in OneLake before a SQL query returns it.

New SQL analytics endpoints use **new metadata sync** by default. It detects schema changes and data changes independently, checks for new data in the background, and refreshes on demand when a query finds stale data. Older endpoints keep the legacy version until you upgrade them.

To see which version an endpoint uses, open it, open the item details from the header, and check **Metadata sync**: **Legacy** is V1 and **New** is V2. The workspace setting is under **Workspace settings** › **Data Warehouse** › **New metadata sync**. It applies to endpoints created afterwards and does not upgrade existing ones. Two endpoints in the same workspace can therefore use different versions.

### Upgrade an existing endpoint

Three REST APIs, in preview, upgrade an endpoint to new metadata sync. Use the SQL analytics endpoint's ID, not the mirrored database's. Reading the status needs Read on the endpoint; the preflight and the upgrade need Write.

```http
GET  https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/sqlEndpoints/{sqlEndpointId}/metadataSyncMigrationStatus
POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/sqlEndpoints/{sqlEndpointId}/preflightMetadataSyncUpgrade
POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/sqlEndpoints/{sqlEndpointId}/upgradeMetadataSync
```

1. **Check the status.** It shows the endpoint's `V1` (legacy) or `V2` (new) architecture, any active migration, and failures from the last completed attempt. It is not a complete table-health inventory. Do not start a competing migration.
2. **Run the preflight.** It assesses every table without changing anything. HTTP 200 means the assessment ran, not that it passed, so read the counts and every entry in `blockers`. Typical blockers include multi-part checkpoints, a long uncheckpointed log, and column mapping by ID. Remediate through the engine that owns the table; do not alter managed mirrored files or change a Delta property by analogy. Reassess before upgrading.
3. **Upgrade, in a maintenance window.** If the call returns `202 Accepted`, poll the long-running operation until it finishes. [Automating Mirroring with the REST API](07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md) shows how.
4. **Read the operation result and check every table.** `tableStatuses` reports each table's architecture and errors. `PartiallySucceeded` is not a completed upgrade, even if the endpoint reports V2. Failed V1 tables do not sync automatically; repair them and retry the upgrade, which only reattempts tables not yet on V2.

The calls have no documented request body or preview flag. Use a Fabric API token; delegated calls need the appropriate `Item` or `SQLEndpoint` Read/ReadWrite scope. Consent alone does not grant item access. An accepted operation, or endpoint-level V2, is not proof of fresh data or correct reader permissions.

#### Assess one endpoint or a workspace

For one mirror, read `properties.sqlEndpointProperties.id` from [Get Mirrored Database](https://learn.microsoft.com/rest/api/fabric/mirroreddatabase/items/get-mirrored-database). For a consumer Lakehouse, use the corresponding ID from [Get Lakehouse](https://learn.microsoft.com/rest/api/fabric/lakehouse/items/get-lakehouse). Pass that ID to the status and preflight calls, not the parent item's ID.

For a workspace assessment, use [List SQL Endpoints](https://learn.microsoft.com/rest/api/fabric/sqlendpoint/items/list-sql-endpoints) with `recursive=true`, follow every continuation page, and deduplicate by endpoint ID. That discovery API requires a user identity; identity support for the migration calls does not extend to discovery. Unattended assessments can start from an approved inventory of endpoint IDs instead.

Start with **validation only**: call status and preflight, not upgrade. Preflight still requires endpoint Write even though it doesn't convert tables. Skip an endpoint with an active migration, and revisit V2 endpoints with reported V1 failures. Log the run ID, workspace and endpoint IDs, architecture, evaluated and eligible table counts, each named blocker's corrective action, and the decision to skip or proceed. Write audit rows to a separate, restricted Lakehouse; stop the upgrade batch if recording an assessment fails. Do not auto-upgrade on an empty, incomplete or stale assessment. Recheck before making an approved change. A force option in a client can bypass its own readiness check; it cannot remove an API eligibility blocker.

### Check freshness end to end

When a change has not reached SQL, find out which step is behind before you change anything.

1. **Replication.** In the mirrored database, open **Monitor replication** and check the table's status and **Last completed** time. An empty value means the table is not mirrored yet. For latency history, query `ReplicatorBatchLatency` in workspace monitoring ([Monitoring a Mirrored Database](06%20-%20Monitoring%20a%20Mirrored%20Database.md)). For SQL Server family sources, also run the change-feed checks in [The SQL Server Family: Shared Setup and Comparison](../part-2-sources/12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md).
2. **OneLake.** Compare the same authorised rows and observation window with Spark through a Lakehouse shortcut and at the source. [Using Mirrored Data](09%20-%20Using%20Mirrored%20Data.md) has the code.
3. **SQL analytics endpoint.** Count the same rows in SQL. On new metadata sync, check when each table last picked up data (you need Contributor or higher):

   ```sql
   SELECT o.name AS table_name,
          s.last_update_time_utc,
          s.latest_log_version,
          s.is_blocked
   FROM sys.dm_db_external_tables_log_status AS s
   LEFT JOIN sys.objects AS o
       ON o.object_id = s.object_id
   ORDER BY s.last_update_time_utc;
   ```

   `is_blocked = 1` means the last update attempt for that table was blocked.

4. **Refresh or investigate.** If OneLake is current but SQL is not, refresh the endpoint's metadata, as described next. If OneLake is behind too, the problem is replication, and a refresh will not help.

### Refresh the endpoint's metadata

Choose the narrowest refresh that fits:

* **Portal:** in the SQL analytics endpoint editor, select **Refresh** in the **Explorer** toolbar. Refreshing the browser or a Power BI report does not do this.
* **T-SQL, new metadata sync only:** use `sys.sp_dw_refresh_ext_table` for data changes in one table. The caller needs Contributor or higher; inspect its return status and recheck freshness.
* **REST API:** refresh the whole endpoint, or up to 25 tables per request. Use it after schema changes, on legacy endpoints and in automation. It does not restart mirroring, reseed the source or change the sync version.
* **Pipeline:** use the [Refresh SQL analytics endpoint activity](https://learn.microsoft.com/fabric/data-factory/refresh-sql-endpoint-activity) for a Lakehouse endpoint, including a consumer Lakehouse with mirrored shortcuts. Select its connection, workspace and SQL endpoint. Run it once after the upstream writes finish; for a mirror, first verify that the expected change is in OneLake. Use REST for a mirrored item's endpoint if the activity does not offer it.

```sql
DECLARE @refresh_result int;
EXEC @refresh_result = sys.sp_dw_refresh_ext_table 'dbo.Orders';
IF @refresh_result IS NULL OR @refresh_result <> 0
    THROW 51000, 'Table metadata refresh failed; inspect endpoint status.', 1;
```

A zero return is not proof of source freshness. Recheck the table's metadata status and the expected committed rows.

```http
POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/sqlEndpoints/{sqlEndpointId}/refreshMetadata
Authorization: Bearer {token}
Content-Type: application/json

{
  "recreateTables": false
}
```

To refresh selected tables, group the names by schema (25 names total per request). This request also raises the service timeout from 15 to 30 minutes; the maximum is 24 hours. Set `value` to a number, together with `timeUnit`. Your client must still wait for the operation or report that it did not finish in time.

```http
POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/sqlEndpoints/{sqlEndpointId}/refreshMetadata
Authorization: Bearer {token}
Content-Type: application/json

{
  "tables": [
    { "schema": "dbo", "tableNames": ["Orders", "OrderLines"] },
    { "schema": "archive", "tableNames": ["ArchivedOrders"] }
  ],
  "timeout": { "timeUnit": "Minutes", "value": 30 }
}
```

* Use the SQL analytics endpoint's ID. The caller needs Contributor or higher (delegated scope `Item.ReadWrite.All`); service principals and managed identities work too. Request a token for the Fabric API, not for storage, and never keep tokens in scripts.
* An omitted or empty `tables` array refreshes **all** tables. On a non-schema-enabled item, use the default schema; a table that cannot be resolved can report `DeltaTableNotFound` while other tables succeed.
* Keep `recreateTables` false for routine refreshes. True drops and recreates the affected SQL endpoint tables. If a repair needs it, verify the table list is not empty and review dependent views and grants afterwards.
* For `200 OK`, read the per-table `value` array. For `202 Accepted`, follow the `Location` and `Retry-After` headers, as described in [long-running operations](https://learn.microsoft.com/rest/api/fabric/articles/long-running-operation), then read the result. Inspect the same output in a pipeline, not just the activity's green status.
* `Success` means the table refresh completed; `Failure` calls for the table's error code and message. `NotRun` means the refresh didn't run, often because there was nothing new to sync. Verify the expected row or version before letting a downstream job proceed. Never silently treat a missing table result or an unknown state as success.
* Honour `Retry-After` on `429`. `LockConflict` means another operation holds the endpoint: wait and retry rather than restarting the mirror.
* Successfully upgraded V2 tables keep themselves current without scheduled refreshes. Repair failed V1 tables before assuming an endpoint-level V2 result covers every table.

## Further reading

* [What is Mirroring in Fabric?](https://learn.microsoft.com/fabric/mirroring/overview)
* [Troubleshoot Fabric mirrored databases](https://learn.microsoft.com/fabric/mirroring/troubleshooting)
* [SQL analytics endpoint metadata sync](https://learn.microsoft.com/fabric/data-engineering/sql-analytics-endpoint-metadata-sync)
* [Refresh SQL endpoint metadata (REST API)](https://learn.microsoft.com/rest/api/fabric/sqlendpoint/items/refresh-sql-endpoint-metadata)
* [Upgrade SQL endpoint metadata sync (REST API)](https://learn.microsoft.com/rest/api/fabric/sqlendpoint/items/upgrade-sql-endpoint-metadata-sync)
* [Explore mirrored data directly](https://learn.microsoft.com/fabric/mirroring/explore-data-directly)
* [Mirrored database item definition](https://learn.microsoft.com/rest/api/fabric/articles/item-management/definitions/mirrored-database-definition)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 3: How Data Moves: Push, Pull and Shortcuts](03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md) | **Next:** [Chapter 5: Securing Mirrored Data](05%20-%20Securing%20Mirrored%20Data.md)
