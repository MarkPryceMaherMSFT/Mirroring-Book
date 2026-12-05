# Chapter 3: How Data Moves: Push, Pull and Shortcuts

> **Part 1: Concepts and Architecture**
>
> **Purpose:** Show how each source moves or exposes its data, so you can plan network direction, source cost, latency and troubleshooting before you configure a mirror.

**Part index:** [Chapters in Part 1](readme.md)

Here is the one idea that explains most mirroring behaviour: who moves the data. Either the source pushes its changes to Fabric, or Fabric pulls (polls) them from the source, or nothing moves and Fabric reads the data where it lives through shortcuts. You do not pick the method; the connector does. Once you know which one you have, you know which way the firewall has to open, who pays for the extra reads, and where to look first when data is late. (These are my terms, not Microsoft's.)

> If you really want to understand mirroring, understand how data gets from the source system to the landing zone.

## The three methods at a glance

| Attribute           | Push                                                                                                                    | Pull                                                 | Shortcuts                                  |
| ------------------- | ----------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------- | ------------------------------------------ |
| Who moves the data  | A component on the source side                                                                                          | Fabric's replicator                                  | Nobody: Fabric reads in place              |
| Copied into OneLake | Yes                                                                                                                     | Yes                                                  | No                                         |
| Network direction   | Source to OneLake, plus Fabric to source for the connection                                                             | Fabric, or a gateway, to the source                  | Fabric to the source's catalog and storage |
| Extra software      | SQL Server 2025 needs the Azure Arc agent and the Azure extension for SQL Server; Azure PaaS sources need nothing extra | A gateway or source-side component, for some sources | None                                       |
| Position tracking   | The source tracks its log position; Fabric tracks processed files                                                       | Fabric                                               | Metadata refresh state only                |
| Main concern        | Source capture and its outbound path                                                                                    | Polling cadence, lag and retries                     | Storage access and metadata refresh        |
| Examples            | Azure SQL Database, SQL Server 2025, PostgreSQL                                                                         | SQL Server 2016–2022, Oracle, Snowflake              | Azure Databricks, Dremio, AWS Glue         |

Connectors can combine methods, as Snowflake does. The method also does not tell you whether you need a gateway; check each source in the [Data Gateway Reference](../appendix/gateway-reference.md).

![1.00](../assets/diagrams/chapter-03/diagram-01.png)

*Figure 3.1: The three methods side by side.*

## Push: the source sends its changes

With push, a component on the source side captures committed changes and writes them to the landing zone, so Fabric does not query the source for each batch. Push is still neither instant nor free: log capture, source resources, network throughput and Fabric's processing all add lag.

![1.00](../assets/diagrams/chapter-03/diagram-02.png)

*Figure 3.2: Push sequence.*

### How push works

1. A source-side component captures committed changes from the log.
2. It writes them as files to the landing zone, using the source's publishing identity.
3. The replicator picks up the new files and merges the changes into Delta tables.
4. The source tracks how far through its log it has published; Fabric tracks which files it has processed.

Step 4 tells you where to start when a push source lags: on the source. On SQL Server 2025, you can govern mirroring CPU, memory and I/O with a [Resource Governor pool](https://learn.microsoft.com/fabric/mirroring/sql-server-performance#resource-governor-for-sql-server-mirroring). `MAX_CPU_PERCENT` is a limit under contention, not a hard cap. Restricting resources can protect the source workload but add replication lag.

### Two network paths

Push does not mean gateway-free. Plan and test two paths:

* The **connection path**: Fabric connects to the source to set up the mirror and discover tables, through a gateway if the source is private and supports one.
* The **publishing path**: the source writes snapshot and change files to OneLake over its own outbound route, with its own identity.

SQL Server 2025, for example, needs Azure Arc. Plan for a data gateway on its connection path and an outbound route from the server to OneLake, as [SQL Server 2025](../part-2-sources/16%20-%20SQL%20Server%202025.md) explains. Pull designs differ: for SQL Server 2016–2022 and Oracle, the change capture runs through the gateway, so the gateway carries the data too.

![1.00](../assets/diagrams/chapter-03/walkthrough-gateway-and-publishing-paths.png)

*Figure 3.3: The connection path and the publishing path can differ. Editable source:* *[Excalidraw](../assets/diagrams/chapter-03/walkthrough-gateway-and-publishing-paths.excalidraw).*

## Pull: Fabric fetches the changes

With pull, Fabric's replicator reads changes from the source: from an API, change tables, a log or a staging store. Keeping a log does not make a source pull: PostgreSQL and MySQL publish from the source side, so they push.

Fabric must reach the source. A public source can often use a plain cloud connection; use the documented private route if one is needed. Oracle always needs the on-premises data gateway. Polling can consume source resources even when no rows change, and [backoff](#batching-and-backoff) reduces that load.

![1.00](../assets/diagrams/chapter-03/diagram-03.png)

*Figure 3.4: Pull sequence.*

### How pull works

1. Fabric keeps the source's details in a Fabric connection.
2. The replicator asks the source for changes since its last watermark, offset or checkpoint.
3. It writes the changes to the landing zone and merges them into Delta tables.
4. Fabric manages the schedule, retries, backoff and position tracking.

### Snowflake: polling with a push at the end

Snowflake is an interesting mix of push and polling. Fabric creates streams on the mirrored tables, and the replicator polls them. In the normal staged route, Snowflake unloads the batch to OneLake and Fabric merges it into Delta tables. If inline unload is blocked, the route depends on the connection type and storage integration; see [Snowflake](../part-2-sources/22%20-%20Snowflake.md#network).

![1.00](../assets/diagrams/chapter-03/diagram-04.png)

*Figure 3.5: Snowflake polling sequence.*

> It is really interesting watching the Snowflake query history, as you can see all the queries that mirroring executes against Snowflake.

Use query history to see what the connector runs, and Snowflake's warehouse metering to measure credits. Frequent polling can keep a warehouse active. Compare shared and dedicated warehouses, mirror only the tables you need, and use resource monitors or budgets as appropriate; budgets monitor spend rather than stop it. DDL, table replacement, a long capacity pause or stop/start can cause expensive reseeds. [Snowflake](../part-2-sources/22%20-%20Snowflake.md) has the details.

### SAP, SharePoint List and Cosmos DB

* **SAP via SAP Datasphere** is a two-step route. A Datasphere replication flow lands the data in ADLS Gen2, and Fabric mirrors it from there. Check SAP's licensing and replication-flow requirements as well as Fabric's; Fabric's storage allowance does not cover the SAP side.
* **SharePoint List** is a hybrid: list rows are copied, and document libraries are read through shortcuts. Microsoft does not publish the polling cadence, so measure the lag you get.
* **Azure Cosmos DB** loads each container from the latest continuous backup, then applies changes read from the live container. Continuous backup is a prerequisite and cannot be turned off once enabled, so agree it with the account owner. Its 7-day or 30-day retention is for point-in-time restore, not a refresh interval. Microsoft does not describe the live transport as push or pull, so treat it as managed continuous replication.

## Batching and backoff

Push and pull both move changes in batches, and many connectors use backoff. Microsoft documents [publication as fast as every 15 seconds](https://learn.microsoft.com/fabric/mirroring/overview#how-does-database-mirroring-work) for the **SQL Server 2025** change-feed example, not SQL Server 2016–2022, whose CDC path is read through a gateway. That interval is not a freshness guarantee. The Azure Cosmos DB FAQ says live increments have no backoff; do not infer an undocumented HorizonDB or application-managed polling algorithm.

The exact algorithm is source-specific and not published. As a mental model:

1. Check for changes.
2. If there are some, apply them and check again soon.
3. If there are none, wait a little longer.
4. After an error, wait longer still.
5. When changes return, go back to the short interval.

In practice:

* A quiet table that updates late after a lull can be in backoff. Backoff has no status of its own, so check replication status, batch latency and source diagnostics before you rule out a failure.
* You cannot set the polling interval. Do not split tables across mirrored databases to beat backoff: Microsoft does not offer it as a throughput lever, and it adds source load.
* Do not stop and restart replication to refresh it. A restart can trigger a full reseed; for Snowflake, it always does.
* Native row-copy connectors normally start by taking a snapshot of the selected data. Plan the source load and any reseed. With Open Mirroring, the publisher chooses whether and how to provide an initial snapshot.

## Shortcuts: nothing moves

With shortcuts, Fabric syncs metadata and creates OneLake shortcuts to data that stays in its original storage. Nothing is copied, so there is no row-copy backlog. No copy does not mean no delay, though: freshness depends on source commits, catalog refresh, any shortcut caching and SQL analytics endpoint metadata sync. Microsoft's Dremio guide puts propagation at a few seconds to several minutes.

![1.00](../assets/diagrams/chapter-03/diagram-05.png)

*Figure 3.6: Shortcut sequence.*

### How shortcuts work

1. Fabric connects to the source catalog and discovers table definitions and storage locations.
2. It creates OneLake shortcuts to the source data.
3. Queries run in Fabric, while the files stay where they are.
4. Metadata refresh keeps Fabric's view in step with the catalog.

Azure Monitor works differently: it exposes a Log Analytics workspace's storage through shortcuts and an Eventhouse endpoint, without an Iceberg catalog.

Dataverse Link to Fabric looks similar from Fabric's side. The Delta copy that Dataverse maintains can lag the operational tables, and a shortcut can appear before the initial sync has finished.

## Where to look when data is late

| Method    | Extra cost on the source                                                                         | Where to look first                                                                                                                     |
| --------- | ------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------- |
| Push      | CPU for capture, and log space: the source keeps log records until they are published            | The source. For the SQL Server family, the `latency` column of `sys.dm_change_feed_log_scan_sessions`, and `sys.dm_change_feed_errors`. |
| Pull      | Compute for every poll and snapshot, such as Snowflake warehouse credits or BigQuery query costs | The gateway's health, then the source's capture process: Snowflake query history, the SQL Server CDC capture job or LogMiner.           |
| Shortcuts | Storage reads, and egress, at query time                                                         | The catalog sync, then SQL analytics endpoint metadata sync.                                                                            |

For push and pull, **Monitor replication** on the mirrored database shows each table's status; [Monitoring a Mirrored Database](06%20-%20Monitoring%20a%20Mirrored%20Database.md) covers the rest of the tooling. If Spark shows a committed change that SQL does not, compare identities and filters before checking metadata sync. With new metadata sync, `sys.dm_db_external_tables_log_status` shows when each table last picked up new data (`last_update_time_utc`) and whether that update was blocked (`is_blocked`).

## Which method does my source use?

| Source                                                                                                                                                               | Method                                          | How                                                                             |
| -------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------- | ------------------------------------------------------------------------------- |
| [Azure SQL Database](../part-2-sources/13%20-%20Azure%20SQL%20Database.md)                                                                                           | Push                                            | Change feed                                                                     |
| [Azure SQL Managed Instance](../part-2-sources/14%20-%20Azure%20SQL%20Managed%20Instance.md)                                                                         | Push; pull on the SQL Server 2022 update policy | Change feed; on the 2022 policy, CDC through a data gateway                     |
| [SQL Server 2016–2022](../part-2-sources/15%20-%20SQL%20Server%202016%E2%80%932022.md)                                                                               | Pull                                            | CDC through a data gateway                                                      |
| [SQL Server 2025](../part-2-sources/16%20-%20SQL%20Server%202025.md)                                                                                                 | Push                                            | Change feed with Azure Arc; a gateway carries the connection                    |
| [SQL Database in Fabric](../part-2-sources/17%20-%20SQL%20Database%20in%20Fabric.md)                                                                                 | Push (automatic)                                | Change feed, configured by Fabric                                               |
| [Oracle](../part-2-sources/18%20-%20Oracle.md)                                                                                                                       | Pull                                            | LogMiner through an on-premises data gateway                                    |
| [Azure Database for PostgreSQL](../part-2-sources/19%20-%20Azure%20Database%20for%20PostgreSQL.md)                                                                   | Push                                            | `azure_cdc` reads logical replication and publishes Parquet                     |
| [Azure Database for MySQL](../part-2-sources/20%20-%20Azure%20Database%20for%20MySQL.md)                                                                             | Push                                            | Binlog capture, published with the server's managed identity                    |
| [Fabric HorizonDB](../part-2-sources/21%20-%20Fabric%20HorizonDB.md)                                                                                                 | Automatic                                       | Asynchronous copy of eligible tables                                            |
| [Snowflake](../part-2-sources/22%20-%20Snowflake.md)                                                                                                                 | Pull; shortcuts for Iceberg tables              | Fabric polls streams, and Snowflake writes batches to OneLake                   |
| [Google BigQuery](../part-2-sources/23%20-%20Google%20BigQuery.md)                                                                                                   | Pull                                            | Change history, staged in a Cloud Storage bucket                                |
| [Azure Cosmos DB and Cosmos DB in Fabric](../part-2-sources/24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md)                                       | Managed; automatic in Fabric                    | Backup, then live-container changes; Cosmos DB in Fabric mirrors every database |
| [Azure Databricks Unity Catalog](../part-2-sources/26%20-%20Azure%20Databricks%20Unity%20Catalog.md)                                                                 | Shortcuts                                       | Unity Catalog metadata                                                          |
| [Dremio](../part-2-sources/27%20-%20Dremio.md) and [AWS Glue](../part-2-sources/28%20-%20AWS%20Glue.md)                                                              | Shortcuts                                       | Iceberg REST catalog                                                            |
| [Google Lakehouse Runtime Catalog](../part-2-sources/29%20-%20Google%20Lakehouse%20Runtime%20Catalog.md)                                                             | Shortcuts                                       | Iceberg REST catalog over Cloud Storage                                         |
| [Azure Monitor](../part-2-sources/30%20-%20Azure%20Monitor.md)                                                                                                       | Shortcuts                                       | Log Analytics storage and Eventhouse                                            |
| CONNECT by AVEVA ([Catalog Federation: Mirroring Metadata, Not Data](../part-2-sources/25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md)) | Shortcuts                                       | Catalog federation; no setup guide yet                                          |
| [SAP via SAP Datasphere](../part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md)                                                                                 | Pull, after a Datasphere push                   | Replication flow to ADLS Gen2                                                   |
| [SharePoint List](../part-2-sources/32%20-%20SharePoint%20List.md)                                                                                                   | Hybrid                                          | Rows copied; documents through shortcuts                                        |
| [Dataverse Link to Fabric](../part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md)                                                                             | Application-managed                             | Dataverse-managed Delta copy, read through shortcuts                            |
| [Dynamics 365 Business Central](../part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md)                                                                   | Application-managed push                        | Exports to an open mirrored database, every five minutes by default             |
| Open Mirroring ([What Open Mirroring Is and When to Use It](../part-3-open-mirroring/35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md))         | Push (your publisher)                           | Your code writes files to the landing zone                                      |

![1.00](../assets/diagrams/chapter-03/diagram-07.png)

*Figure 3.7: The main sources grouped by method.*

## Further reading

* [How does database mirroring work?](https://learn.microsoft.com/fabric/mirroring/overview#how-does-database-mirroring-work)
* [Optimize performance for mirrored databases from SQL Server](https://learn.microsoft.com/fabric/mirroring/sql-server-performance)
* [Azure Database for PostgreSQL mirroring architecture](https://learn.microsoft.com/azure/postgresql/integration/concepts-fabric-mirroring#architecture)
* [Frequently asked questions for Mirroring Snowflake in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/snowflake-mirroring-faq)
* [OneLake shortcuts](https://learn.microsoft.com/fabric/onelake/onelake-shortcuts)
* [SQL analytics endpoint metadata sync](https://learn.microsoft.com/fabric/data-engineering/sql-analytics-endpoint-metadata-sync)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 2: Types of Mirroring in Fabric](02%20-%20Types%20of%20Mirroring%20in%20Fabric.md) | **Next:** [Chapter 4: The Anatomy of a Mirrored Database](04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md)
