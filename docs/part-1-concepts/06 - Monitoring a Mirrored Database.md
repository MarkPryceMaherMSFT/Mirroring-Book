# Chapter 6: Monitoring a Mirrored Database

> **Part 1: Concepts and Architecture**
>
> **Purpose:** Choose the right way to watch a mirrored database, catch replication problems early, and alert on them before users notice stale data.

**Part index:** [Chapters in Part 1](readme.md)

Replication can fail quietly: one table stalls and reports go on serving yesterday's numbers. You have four ways to see what is happening:

* The mirrored database's **Monitor replication** view in the Fabric portal, for a quick look.
* The REST API, for scripts and scheduled checks.
* Workspace monitoring, which logs supported mirroring operations to an Eventhouse, for history and diagnosis.
* Fabric Activator, which turns a saved KQL query into an email or Teams alert.

The [current workspace monitoring guide](https://learn.microsoft.com/fabric/fundamentals/workspace-monitoring-overview) lists mirrored database execution logs as supported telemetry. Availability and status of optional monitoring features can differ.

![1.00](../assets/diagrams/chapter-05/diagram-01.png)

*Figure 6.1: Monitoring options for a mirrored database and what each is for.*

These tools cover mirrored database items. Some integrations also have source-side status pages: see [Dataverse Link to Fabric](../part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md), [SAP via SAP Datasphere](../part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md) for the replication flow, and [Dynamics 365 Business Central](../part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md).

## Check replication in the portal

Open the mirrored database. Its **Monitor replication** section (called **Replication status** in some versions of the portal) shows:

* **Status**: the overall state of the mirror.
* One row per table, each with its own **Status**.
* **Rows replicated**: a running total of the inserts, updates and deletes applied to the table. It is not the number of rows in the table.
* **Last completed**: when Fabric last refreshed the table from the source. An empty value means the table is not mirrored yet.

The Fabric **Monitor** hub does not track mirrored databases, so always open the item itself.

![1.00](../assets/setup/chapter-05/mirrored-database-monitor-panel.png)

*Figure 6.2: The Monitor replication view, with overall and per-table status. Image: Microsoft, from* *[Monitor Fabric mirrored database replication](https://learn.microsoft.com/fabric/mirroring/monitor), CC BY 4.0.*

### Status values and what to do

| Status               | What it means                                                            | What to do                                                                                                                             |
| -------------------- | ------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------- |
| Running              | Fabric is bringing snapshot or change data into OneLake.                 | Nothing; watch latency too.                                                                                                            |
| Running with warning | Replication continues, but transient or non-fatal errors need attention. | Read the affected tables' errors in the operation logs. Act if it persists or latency grows.                                           |
| Stopping or Stopped  | Replication is stopping or has stopped.                                  | Find out who stopped it. For most sources, starting again triggers a full reseed.                                                      |
| Failed               | A fatal error stopped replication.                                       | Fix the cause in the error (often permissions, source configuration or connectivity), then follow the source chapter's recovery steps. |
| Paused               | The capacity was paused and then resumed. Shown at database level only.  | Open the mirror and select **Resume replication**.                                                                                     |

Backoff is not a status: it is how Fabric spaces out replication cycles when a source is quiet, and the mirror still shows **Running** (see [How Data Moves: Push, Pull and Shortcuts](03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md)). The REST API uses different values from the portal, such as `Replicating` for a healthy table, so never test API responses for portal labels.

## Status changes that are not failures

**Paused after a capacity resume.** Resuming the capacity is not proof that replication restarted. Select **Resume replication** if the mirror is paused, then check **Last completed** and a known change. The old position is usable only if the source still has the required change history. A long pause or log pressure can force a reseed. Do not use stop and start as a shortcut: for many sources that triggers a full reseed.

**Dropped source tables.** For native connectors that follow the [general drop behaviour](https://learn.microsoft.com/fabric/mirroring/troubleshooting#mirrored-table-or-schema-isnt-deleted-when-you-drop-it-in-the-source-database), dropping a table under **Mirror all data** also deletes the replica. A dropped explicitly selected table can remain with `The source table doesn't exist`. Removing it from the configuration deletes that replica; check downstream dependencies first. The endpoint can still show the empty schema.

**Hard limits.** These two messages mean you have hit a limit, not a fault:

| Message                                                                               | Limit                                             | What to do                                                                                 |
| ------------------------------------------------------------------------------------- | ------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| `The tables count might exceed the limit, there could be some tables missing.`        | 1,000 tables per mirrored database                | Select fewer tables or split them across mirrors. Do not drop source tables to silence it. |
| `The replication is being throttled and expected to continue at YYYY-MM-DDTHH:MM:ss.` | 1 TB of change data per mirrored database per day | Wait for throttling to end.                                                                |

## Check status with the REST API

Two calls matter for scheduled checks, and both need only Read permission:

```http
POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/mirroredDatabases/{mirroredDatabaseId}/getMirroringStatus

POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/mirroredDatabases/{mirroredDatabaseId}/getTablesMirroringStatus
```

`getMirroringStatus` returns the database state, for example `{"status": "Running"}`. `getTablesMirroringStatus` returns a page of tables with their status and metrics:

```json
{
  "data": [
    {
      "sourceObjectType": "Table",
      "sourceSchemaName": "dbo",
      "sourceTableName": "Orders",
      "status": "Replicating",
      "metrics": {
        "processedBytes": 1247,
        "processedRows": 6,
        "lastSyncDateTime": "2024-10-08T05:07:11Z",
        "lastSyncLatencyInSeconds": 15
      }
    }
  ]
}
```

`lastSyncDateTime` is when the table was last processed (UTC). `lastSyncLatencyInSeconds` is the time between the source commit and the target commit of the last processed change; it is missing for sources that do not expose a commit time.

A `Running` database can still contain failed tables, so always check the tables. Read every page: pass each response's `continuationToken` as a query-string parameter (`?continuationToken=…`) until none comes back, or a failed table on page two goes unnoticed. Check the optional `error` field on both responses. [Automating Mirroring with the REST API](07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md) has the full contract.

### A scheduled health check

This script exits with code 1 if the database is not running, a reported table is not replicating, the API reports an error, or measured latency exceeds a threshold. Alert on a non-zero exit. Run it with an approved credential for the intended identity. `DefaultAzureCredential` can use managed identity, workload identity or environment configuration without a secret on the command line.

```python
import math
import sys
import requests
from azure.identity import DefaultAzureCredential

WORKSPACE_ID, MIRROR_ID = sys.argv[1], sys.argv[2]
MAX_LATENCY_SECONDS = 900

url = (f"https://api.fabric.microsoft.com/v1/workspaces/{WORKSPACE_ID}"
       f"/mirroredDatabases/{MIRROR_ID}")
credential = DefaultAzureCredential()

def headers():
    token = credential.get_token("https://api.fabric.microsoft.com/.default").token
    return {"Authorization": f"Bearer {token}"}

r = requests.post(f"{url}/getMirroringStatus", headers=headers(), timeout=30)
r.raise_for_status()
database = r.json()
status = database["status"]
if status != "Running" or database.get("error"):
    error_code = (database.get("error") or {}).get("errorCode", "none")
    sys.exit(f"database is {status}; API error code: {error_code}")
problems = []

params = {}
seen_tokens = set()
tables_seen = 0
unmeasured = []
while True:
    r = requests.post(f"{url}/getTablesMirroringStatus", headers=headers(),
                      params=params, timeout=30)
    r.raise_for_status()
    page = r.json()
    for t in page["data"]:
        tables_seen += 1
        name = f"{t['sourceSchemaName']}.{t['sourceTableName']}"
        metrics = t.get("metrics")
        if metrics is not None and not isinstance(metrics, dict):
            raise TypeError(f"{name}: invalid metrics object")
        latency = None if metrics is None else metrics.get("lastSyncLatencyInSeconds")
        if latency is not None and (
            isinstance(latency, bool) or not isinstance(latency, (int, float))
            or not math.isfinite(latency) or latency < 0
        ):
            raise ValueError(f"{name}: invalid latency metric")
        if t["status"] != "Replicating" or t.get("error"):
            error_code = (t.get("error") or {}).get("errorCode", "none")
            problems.append(f"{name}: {t['status']}; API error code: {error_code}")
        if latency is None:
            unmeasured.append(name)
        elif latency > MAX_LATENCY_SECONDS:
            problems.append(f"{name} latency {latency}s")
    if not page.get("continuationToken"):
        break
    token = page["continuationToken"]
    if token in seen_tokens:
        raise RuntimeError("The table-status API repeated a continuation token")
    seen_tokens.add(token)
    params = {"continuationToken": token}

if not tables_seen:
    problems.append("No table status was returned")
print("\n".join(problems) or "All reported tables are Replicating")
if unmeasured:
    print("Commit-to-target latency is unavailable for: " + ", ".join(unmeasured))
sys.exit(1 if problems else 0)
```

Missing commit-latency metrics are not zero latency. For sources that do not expose this metric, validate freshness with an approved source timestamp or probe. A replicating state with no reported fault is not a complete freshness guarantee.

## Workspace monitoring

Workspace monitoring keeps the history of supported table operations in `MirroredDatabaseTableExecution`, in an Eventhouse KQL database. It is not a row-level audit log.

### Turn it on

* Create a **monitoring item**, then turn on data collection, which starts off. It does not backfill earlier activity.
* One monitoring item collects for a workspace, writing to its own Eventhouse or to another monitoring item's in the same Azure region. You cannot change that choice later. Centralising creates a separate monitoring KQL database per source workspace in the destination, which counts towards the destination workspace's item limit.
* Data is kept for 30 days by default; change it under **Manage** > **Data policies** in the monitoring KQL database.
* Contributors and above can query the logs, which can contain sensitive values. Monitoring uses capacity.
* The current monitoring item supports workspace Private Link; legacy monitoring does not. The documentation describes temporarily disabling it for some enablement failures. That changes the network boundary: obtain the network owner's approval and a controlled change window, or escalate without weakening policy.

Set up monitoring before you lock down the network. With tenant-level Private Link, check which tools (such as the Capacity Metrics app) are still reachable, and keep a fallback such as the health check above.

### The MirroredDatabaseTableExecution table

These are the columns you will use. The [operation logs reference](https://learn.microsoft.com/fabric/mirroring/monitor-logs) lists them all; `Status` and `DurationMs`, for example, are not applicable to mirroring logs.

| Column                   | Type     | Description                                                                                                                                                           |
| ------------------------ | -------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Timestamp`              | datetime | When the log entry was generated (UTC).                                                                                                                               |
| `OperationName`          | string   | `AddTable`, `ReplicatingSchema`, `StartSnapshotting`, `Snapshotting`, `StartReplicating`, `Replicating`, `StartReseeding`, `FailTable`, `RemoveTable` or `StopTable`. |
| `ItemName`               | string   | The mirrored database name.                                                                                                                                           |
| `MirroringSourceType`    | string   | The source type, such as `AzureSqlDatabase`, `AzurePostgreSql` or `Snowflake`.                                                                                        |
| `SourceSchemaName`       | string   | The source schema.                                                                                                                                                    |
| `SourceTableName`        | string   | The source table.                                                                                                                                                     |
| `ProcessedRows`          | long     | Rows processed by the operation.                                                                                                                                      |
| `ProcessedBytes`         | long     | Bytes processed by the operation.                                                                                                                                     |
| `ReplicatorBatchLatency` | long     | Latency to replicate the batch, in **seconds**.                                                                                                                       |
| `ErrorType`              | string   | `UserError` or `SystemError`.                                                                                                                                         |
| `ErrorMessage`           | string   | The error details.                                                                                                                                                    |

### Queries that answer common questions

Run these in a KQL queryset connected to the monitoring database, replacing `MyMirroredDatabase` with your item's name.

**Which tables are still snapshotting?** Find each table's latest operation:

```kusto
MirroredDatabaseTableExecution
| where ItemName == "MyMirroredDatabase"
| summarize arg_max(Timestamp, OperationName) by SourceSchemaName, SourceTableName
| where OperationName in ("StartSnapshotting", "Snapshotting", "StartReseeding")
```

**How many rows were processed in recent batches?**

```kusto
MirroredDatabaseTableExecution
| where ItemName == "MyMirroredDatabase" and Timestamp > ago(24h)
| summarize Rows = sum(ProcessedRows), MiB = round(sum(ProcessedBytes) / 1048576.0, 1)
    by bin(Timestamp, 1h), SourceSchemaName, SourceTableName
| order by Timestamp desc
```

**Which operations failed, and what was the error?**

```kusto
MirroredDatabaseTableExecution
| where ItemName == "MyMirroredDatabase" and Timestamp > ago(7d)
| where OperationName == "FailTable" or isnotempty(ErrorMessage)
| project Timestamp, SourceSchemaName, SourceTableName, OperationName, ErrorType, ErrorMessage
| order by Timestamp desc
```

`SystemError` on its own does not mean the error was fatal; read the message.

**Is latency rising for a table?**

```kusto
MirroredDatabaseTableExecution
| where ItemName == "MyMirroredDatabase"
| where SourceSchemaName == "dbo" and SourceTableName == "Orders"
| where Timestamp > ago(7d) and isnotnull(ReplicatorBatchLatency)
| summarize P95LatencySeconds = percentile(ReplicatorBatchLatency, 95) by bin(Timestamp, 1h)
| render timechart
```

Microsoft publishes more [sample queries for mirrored database operations](https://github.com/microsoft/fabric-samples/tree/main/workspace-monitoring/Mirrored%20database%20operations).

## Alert on a saved query

You do not need a dashboard to alert. Activator can run a saved KQL query on a schedule and act on the results:

1. Write a query that returns one row per problem, such as the one below.
2. Save it in a KQL queryset, run it, and select **Set alert**.
3. Under **Monitor**, set how often the query runs. The default is every 5 minutes.
4. Choose an action: an email, a Teams message to people, a group chat or a channel, or a Fabric item to run, such as a pipeline or notebook.

```kusto
// Runs every 15 minutes, so it looks back 15 minutes
MirroredDatabaseTableExecution
| where ingestion_time() > ago(15m)
| where OperationName == "FailTable"
| summarize Failures = count(), arg_max(Timestamp, ErrorMessage)
    by ItemName, SourceSchemaName, SourceTableName
```

Design the alert around how Activator behaves:

* **One event per result row, on every run.** With the per-event action, a one-hour lookback on a 5-minute schedule can send about 12 notifications for one failure. Match the lookback to the schedule and test the rule's conditions.
* **Filter on** **`ingestion_time()`**, as Microsoft's examples do, so delayed source timestamps do not exclude a newly ingested row. Overlapping runs and scheduling delays can still duplicate or miss notifications.
* **Summarise** to one row per table, and define incident deduplication or a cooldown where required. A lookback filter alone does not guarantee one message per incident.
* **Use the longest interval you can.** A query every 1 or 5 minutes keeps the monitoring Eventhouse always on, which costs capacity; it idles only after 5 minutes without queries or ingestion.
* **Expect delays under load.** Alerts can be throttled with the capacity, even though logging continues.

The metrics table at the end of this chapter suggests other rules. You can also [alert from a Real-Time Dashboard tile](https://learn.microsoft.com/fabric/real-time-intelligence/data-activator/activator-get-data-real-time-dashboard), but not from a table visual.

## When data looks late

Trace one known, committed change by key. Record times in UTC and compare equivalent read permissions. Check these boundaries in order so that you don't restart a working mirror to fix an endpoint issue:

1. **Source:** confirm the commit, capture position and retention window. Use [change-feed diagnostics](../part-2-sources/12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md#change-feed-diagnostics) on supported SQL sources, or check the source's CDC jobs, streams or publisher checkpoint instead.
2. **Fabric replicator:** check the expected table in **Monitor replication** and correlate its **Last completed** time with workspace monitoring. A successful connection test or landing-zone upload does not prove a Delta commit.
3. **OneLake:** use a Delta-aware Spark read or a supported Lakehouse shortcut to look for that key and value. To locate the exact table folder, copy its OneLake URL from the endpoint's table properties; see [browsing mirrored files](09%20-%20Using%20Mirrored%20Data.md#browse-the-mirrored-files).
4. **SQL analytics endpoint:** if OneLake has the row but SQL does not, verify you're querying the right endpoint, schema and identity. Check metadata sync and refresh only the affected tables if needed. If SQL is current but a report is stale, check the semantic model's refresh or framing separately.

| Symptom                                                   | Where to look                                             | Likely fix                                                                                                            |
| --------------------------------------------------------- | --------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| A table stays in snapshotting                             | The "still snapshotting" query; source CPU, I/O and locks | Large tables take time; clear source blockers.                                                                        |
| **Running with warning** and rising latency               | The latency query; source load and network                | Fix source load, connectivity or throttling.                                                                          |
| `FailTable` in the logs                                   | The failed-operations query                               | Fix the cause in `ErrorMessage`.                                                                                      |
| Rows are in OneLake but not in the SQL analytics endpoint | Endpoint metadata sync                                    | Select **Refresh** in the SQL analytics endpoint; on new metadata sync, check `sys.dm_db_external_tables_log_status`. |
| **Paused** after the capacity resumed                     | The mirror's status                                       | Select **Resume replication**.                                                                                        |
| Row counts do not match the source                        | **Rows replicated** counts operations, not rows           | Compare counts directly (below).                                                                                      |

Use counts as a first check, under comparable permissions and at a consistent point in time. Matching counts do not prove that the values match; also check a known change by key:

```sql
-- Count one mirrored table
SELECT COUNT_BIG(*) AS row_count
FROM dbo.YourMirroredTable;

-- Last metadata sync per table (endpoints using the new metadata sync)
SELECT * FROM sys.dm_db_external_tables_log_status;
```

[The Anatomy of a Mirrored Database](04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) explains metadata sync and how to refresh an endpoint.

## Downstream and gateway monitoring

A healthy mirror can still feed a failing Copy job or eventstream, so monitor consumers in their own logs too.

For a source behind a gateway, record the gateway version, connection ID and error IDs with your alerts. Test the network from the gateway itself, with the on-premises data gateway's [network ports test](https://learn.microsoft.com/data-integration/gateway/service-gateway-communication#network-ports-test) or the VNet data gateway's [troubleshooting tests](https://learn.microsoft.com/data-integration/vnet/troubleshoot-data-gateway). For some sources, replication does not run through the gateway at all; [Appendix B: Data Gateway Reference](../appendix/gateway-reference.md) gives its role for each source.

## Metrics and habits

| Metric              | Where to get it                                      | Example alert                                                           |
| ------------------- | ---------------------------------------------------- | ----------------------------------------------------------------------- |
| Replication latency | `ReplicatorBatchLatency`; `lastSyncLatencyInSeconds` | Above your freshness target, or above three times the table's 7-day p95 |
| Failed tables       | `FailTable`; table status `Failed`                   | Any                                                                     |
| Snapshot time       | Time from `StartSnapshotting` to `StartReplicating`  | Track the trend; long snapshots can be normal                           |
| Reseeds             | `StartReseeding` (an event, not a status)            | Any you did not plan                                                    |

![1.00](../assets/diagrams/chapter-05/diagram-03.png)

*Figure 6.3: Monitoring habits for production mirrors.*

Record a baseline of latency, throughput and snapshot time soon after go-live, and have alerts working before it. Watch the source too: latency often starts with source CPU, I/O, locking or network problems. Track latency rather than status, and never make stop and start a routine fix.

## Further reading

* [Monitor Fabric mirrored database replication](https://learn.microsoft.com/fabric/mirroring/monitor)
* [Mirrored database operation logs](https://learn.microsoft.com/fabric/mirroring/monitor-logs)
* [What is workspace monitoring?](https://learn.microsoft.com/fabric/fundamentals/workspace-monitoring-overview)
* [Create Activator alerts from a KQL queryset](https://learn.microsoft.com/fabric/real-time-intelligence/data-activator/activator-alert-queryset)
* [Get tables mirroring status (REST API reference)](https://learn.microsoft.com/rest/api/fabric/mirroreddatabase/mirroring/get-tables-mirroring-status)
* [Troubleshoot Fabric mirrored databases](https://learn.microsoft.com/fabric/mirroring/troubleshooting)
* [Workspace monitoring sample queries for mirrored databases](https://github.com/microsoft/fabric-samples/tree/main/workspace-monitoring/Mirrored%20database%20operations)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 5: Securing Mirrored Data](05%20-%20Securing%20Mirrored%20Data.md) | **Next:** [Chapter 7: Automating Mirroring with the REST API](07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md)
