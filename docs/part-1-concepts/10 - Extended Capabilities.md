# Chapter 10: Extended Capabilities

> **Part 1: Concepts and Architecture**
>
> **Purpose:** Decide when to pay for Delta change data feed or Mirroring Views, set them up, and keep their consumers and costs under control.

**Part index:** [Chapters in Part 1](readme.md)

Core mirroring copies tables into OneLake at no compute cost. Two optional extended capabilities build on it, and both are generally available:

- **Delta change data feed (CDF)** records row-level inserts, updates and deletes, so downstream jobs process only what changed.
- **Mirroring Views** copies the results of selected Snowflake views into OneLake.

Replication stays free, but both capabilities bill for the extra processing they do (see [Billing](#billing)). Snowflake security-role replication, announced in preview, has no published setup guide yet, so keep managing Fabric access yourself (see [Snowflake](../part-2-sources/22%20-%20Snowflake.md)).

## Delta change data feed

CDF writes change records alongside each mirrored Delta table, so Spark jobs can read just the rows that changed between two versions or two points in time. The shared guide describes broad availability, including Open Mirroring, but the source-specific contract takes precedence. Do not plan Azure Cosmos DB CDF: the [Cosmos DB mirroring FAQ](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-faq) lists it as unsupported. Dataverse Link has its own change data feed option with its own settings; see [Dataverse Link to Fabric](../part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md).

Use CDF for incremental ETL, event-driven processing and slowly changing dimensions, or to feed an audit store that you keep yourself. It is all or nothing per mirror and bills the whole mirror's replication work. It pays off when large tables change a little at a time, or when consumers need before-and-after values; for small tables, re-reading the whole table may cost less.

![Source changes flow through the replication engine into a mirrored Delta table with CDF enabled; a Lakehouse shortcut references that table, and Spark notebooks, pipeline notebook activities and Copy jobs read the change feed through the shortcut](../assets/diagrams/chapter-09/diagram-01.png)

*Figure 10.1: How the change data feed reaches its consumers.*

### Turn on CDF

You need an F2 or larger capacity (or a Fabric trial) and a Lakehouse, in the same or another workspace, to query the changes.

1. Open the mirrored database.
1. Select the gear icon to open its settings.
1. Under **Delta table management**, select **Enable delta change data feed**.

To turn it on through the API, get the definition, add `"enableDeltaChangeDataFeed": true` under `properties.target.typeProperties`, and update the full definition; see [Automating Mirroring with the REST API](07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md). This also works for mirrors created before CDF existed. Get the definition again afterwards to confirm the setting. CDF records changes from the moment you enable it; it does not backfill history.

![Mirrored database settings with Delta table management selected, showing the Enable delta change data feed checkbox and, below it, the Remove unreferenced files retention threshold set to 1 day](../assets/setup/chapter-09/enable-delta-change-data-feed.png)

*Figure 10.2: CDF and the retention threshold are both under Delta table management. Image: Microsoft, from [Delta change data feed in mirroring for Fabric](https://learn.microsoft.com/fabric/mirroring/extended-capabilities-delta-change-data-feed), CC BY 4.0.*

### Read more often than the retention period

Mirroring vacuums old Delta files, including the change files, once they are older than the mirror's retention period (`retentionInDays`). That period is 1 day by default for mirrors created in the portal since mid-June 2025, and 7 days for older mirrors and for mirrors created through the API without a value. You can set 1 to 30 days. A consumer that reads less often than the retention period loses changes. So:

- Check the period under **Delta table management** > **Retention threshold** (Figure 10.2), or in the definition.
- Run every consumer more often than that, with a margin for failed runs.
- If a consumer can be down for longer, raise the retention and budget for the storage (see [Cost and Capacity](11%20-%20Cost%20and%20Capacity.md)).
- Treat CDF as a feed, not an audit log: copy any history you must keep into your own table.

### Read the change feed

You cannot query CDF on the mirrored database item. In a Lakehouse, create a shortcut to the mirrored table (**New shortcut** > **Microsoft OneLake** > the table), then read the shortcut from a notebook attached to that Lakehouse:

```python
# First create a Lakehouse shortcut to the mirrored table,
# then read the change data feed from the shortcut in Spark.
df = spark.read.format("delta") \
    .option("readChangeFeed", "true") \
    .option("startingVersion", 5) \
    .table("<lakehouse>.<schema>.<shortcut_name>")

# The result includes _change_type, _commit_version, _commit_timestamp columns
df.show()
```

Use a starting version at or after the one where you enabled CDF, and still inside the retention period. To read a time window instead, or to use Spark SQL:

```python
df = spark.read.format("delta") \
    .option("readChangeFeed", "true") \
    .option("startingTimestamp", "2025-01-01T00:00:00Z") \
    .option("endingTimestamp", "2025-01-02T00:00:00Z") \
    .table("<lakehouse>.<schema>.<shortcut_name>")

changes = spark.sql("SELECT * FROM table_changes('<lakehouse>.<schema>.<shortcut_name>', 5)")
```

| Column | Description |
| --- | --- |
| `_change_type` | `insert`, `update_preimage`, `update_postimage` or `delete` |
| `_commit_version` | The Delta table version that contains the change |
| `_commit_timestamp` | When the Delta commit happened, not when the source transaction did |

### Use CDF in Fabric workloads

- **Notebooks and pipelines.** Pipelines have no native CDF source, so run the notebook above with a Notebook activity.
- **Copy job.** Point the Copy job at the Lakehouse shortcut; direct support for mirrored databases is in development. Its SCD Type 2 mode keeps `Valid_From`, `Valid_To` and `Is_Current`, but it applies net changes, not every intermediate change, so it is not a complete audit trail.
- **Eventstreams.** The Mirrored Database (Change Feed) source streams changes from a CDF-enabled mirror, including open mirroring, into an eventstream. Plan for it as a preview feature with the limits in its [setup guide](https://learn.microsoft.com/fabric/real-time-intelligence/event-streams/add-source-mirrored-database-change-feed): all tables only, raw change events, no DeltaFlow, and Contributor or higher on the workspace.
- **Materialized lake views.** [Incremental refresh of updates and deletes](https://learn.microsoft.com/fabric/data-engineering/materialized-lake-views/optimal-refresh-handling-deletes-updates) needs CDF on every source table and a uniqueness hint that Fabric trusts without checking, so a wrong hint corrupts results.

## Mirroring Views

Mirroring Views copies the result set of each selected Snowflake view into OneLake as a Delta table. It works only with Snowflake.

- It refreshes about every 12 hours, not in near real time like mirrored tables.
- It copies view results, not view definitions, so nothing appears as a view on the SQL analytics endpoint.
- Complex views, for example with nested subqueries or unsupported functions, might not replicate.
- Turn it on when you create the mirror or later in its settings, and acknowledge the extra billing.

Use it when a Snowflake view already does the joins, filters or aggregations you need, and 12-hour freshness is enough.

![A Snowflake source view's result set and a source table both pass through the replication engine into Delta tables in OneLake, which the SQL analytics endpoint and Spark then read](../assets/diagrams/chapter-09/diagram-02.png)

*Figure 10.3: Views and tables mirrored into OneLake.*

## Billing

| Aspect | Delta change data feed | Mirroring Views |
| --- | --- | --- |
| Consumption rate | 3 CU-hours | 3 CU-hours |
| Meter | `DataMovementIncrementalCopy` | `DataMovementIncrementalCopy` |
| Operation in the Capacity Metrics app | Mirror Replication Premium | Mirror Replication Premium |
| What is billed | The whole mirror's replication work, tables and views | View processing, when CDF is off |

Billing follows the incremental-copy model of Copy job. You pay for the replication work actually done, metered per second, and parallel jobs each count. Measure the real figure in the Capacity Metrics app under **Mirror Replication Premium**, filtered to the mirrored database.

Microsoft's [change data feed pricing example](https://learn.microsoft.com/fabric/mirroring/extended-capabilities-billing-example-delta-change-data-feed) uses a hypothetical $0.18 per CU-hour. An Azure SQL mirror with 20 CDF tables used 40 CU-hours ($7.20) to process 100 GB of existing data, then 0.5 CU-hours ($0.09) an hour for about 10,000 row changes an hour: about 400 CU-hours, or $72, in a 30-day month. Updates, deletes and change frequency drive the cost far more than inserts. If you enable CDF after the initial snapshot, the snapshot is not charged.

- **Charged:** replication work when changes occur, and iterations that fail because of user errors.
- **Not charged:** idle time, iterations that fail because of system errors, and empty iterations. Microsoft marks empty runs "not charged (initially)", so check the [billing page](https://learn.microsoft.com/fabric/mirroring/extended-capabilities-billing) before you budget.
- **No double charge:** with CDF and Views both on, you pay one unified charge for the mirror.

CDF has no separate storage meter, but its change files count toward mirrored storage, which is free only up to your capacity's allowance. With on-demand billing, in preview, you can move these charges to the **Mirroring** billing category and pay per use; [Cost and Capacity](11%20-%20Cost%20and%20Capacity.md) covers both.

![Decision tree: with no extended capabilities there is no extra charge; otherwise an iteration with no changes is not charged, processed changes incur a usage-based charge, a system error is not charged and a user error is charged; the billing scope is the full mirror when CDF is on, or only view processing when only Views are on](../assets/diagrams/chapter-09/diagram-03.png)

*Figure 10.4: When extended-capability charges apply.*

## Further reading

- [Extended capabilities in mirroring](https://learn.microsoft.com/fabric/mirroring/extended-capabilities)
- [Delta change data feed in mirroring for Fabric](https://learn.microsoft.com/fabric/mirroring/extended-capabilities-delta-change-data-feed)
- [Mirroring views](https://learn.microsoft.com/fabric/mirroring/extended-capabilities-views)
- [Billing for extended capabilities in mirroring](https://learn.microsoft.com/fabric/mirroring/extended-capabilities-billing)
- [Change data feed pricing example for mirroring](https://learn.microsoft.com/fabric/mirroring/extended-capabilities-billing-example-delta-change-data-feed)
- [Delta Lake change data feed in Fabric](https://learn.microsoft.com/fabric/data-engineering/delta-lake-change-data-feed)
- [Add a mirrored database change feed source to an eventstream](https://learn.microsoft.com/fabric/real-time-intelligence/event-streams/add-source-mirrored-database-change-feed)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 9: Using Mirrored Data](09%20-%20Using%20Mirrored%20Data.md) | **Next:** [Chapter 11: Cost and Capacity](11%20-%20Cost%20and%20Capacity.md)
