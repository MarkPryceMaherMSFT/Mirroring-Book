# Chapter 41: Troubleshooting Open Mirroring

> **Part 3: Open Mirroring**
>
> **Purpose:** Diagnose an Open Mirroring problem from its symptom, working from Fabric's table status back to the files and the publisher.

**Part index:** [Chapters in Part 3](readme.md)

An open mirrored database has no Fabric-managed source connection, so a problem sits in your publisher, the landing zone or Fabric's processing. Start with the affected table's status and error: a healthy database can hold a failed table. For connector-managed sources, see [Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md) and the source's chapter.

## Symptom index

| Symptom | Likely cause | Go to |
| --- | --- | --- |
| Table `Failed`; files stay in the table folder | Invalid file, metadata or schema | [Files are rejected](#files-are-rejected) |
| Later files never apply | A missing or rejected file blocks the sequence | [Repair a failed file](#repair-a-failed-file) |
| Table missing or empty after upload | Not started, capacity paused, no first file, or the endpoint is behind | [Empty or missing table](#the-table-is-empty-or-missing) |
| Duplicate keys | A batch published twice, marker `0`, or two writers | [Duplicate rows](#duplicate-rows) |
| Rows missing | Checkpoint advanced early, a gap, or the wrong marker | [Missing rows](#missing-rows) |
| Old values come back | An older batch applied after a newer one | [Stale values](#stale-values) |
| Counts differ from the source | Load still running, lag, or **Rows replicated** read as a count | [Row counts](#row-counts-do-not-match) |
| Upload returns `401` or `403` | Wrong token audience or missing permission | [Publisher errors](#publisher-errors) |
| **Running with warning** and growing lag | A table is failing or retrying | [Retries](#retries-and-growing-lag) |
| Throttling or table-count message; `Paused` after a capacity pause; text cut at 8,000 characters | A Fabric limit or capacity state | [Limits and capacity](#fabric-limits-and-capacity) |
| Replication is slow | Tiny files, wide keys or a slow publisher | [Slow replication](#slow-replication) |

## Read the table status first

1. In **Monitor replication**, check each table's status, **Rows replicated** and **Last completed** (empty means not mirrored yet).
2. In automation, call `getTablesMirroringStatus` (the poll script in [Tools, SDK and APIs](40%20-%20Tools%2C%20SDK%20and%20APIs.md) prints it); a failed table returns an `error` with `errorCode`, `message` and `isRetriable`.
3. With workspace monitoring (in preview), query the mirrored database operation logs (`MirroredDatabaseTableExecution`); `ReplicatorBatchLatency` shows processing latency. See [Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md).
4. Then open the table's landing-zone folder.

### What Rows replicated means

**Rows replicated** in the portal, and `processedRows` in the API, count the operations Fabric has applied: inserts, updates and deletes. They are not the table's row count: 100 inserts, 50 updates and 10 deletes give 160 rows replicated but leave 90 rows. Compare with the source using `COUNT(*)` in the SQL analytics endpoint.

## Files are rejected

| Cause | Fix |
| --- | --- |
| Corrupt or incomplete Parquet | Validate the whole file before the rename; repair a rejected file as below. |
| `_metadata.json` missing or wrong | Create it before the first data file, with `keyColumns` that match the file's columns. |
| `__rowMarker__` misplaced or invalid | Make it the last column, with value `0`, `1`, `2` or `4`. |
| Parquet logical and physical types differ | Cast before writing, for example `DATE` stored as `INT32`. |
| Delimited text does not match `_metadata.json` | Fix `SchemaDefinition`, `FileExtension`, delimiters, encoding and nulls. |
| Invalid file name or a missing number | Restore the assigned batch at its original number; never renumber to close a gap. |
| A type changed, or a non-nullable column is missing | Stop publishing the table and rebuild it. |

`LastUpdateTimeFileDetection` tables skip the 20-digit names, but their paths must still be unique and immutable; see [The Landing-Zone Contract](38%20-%20The%20Landing-Zone%20Contract.md).

### Repair a failed file

1. Pause publication to the affected table and use the table error and publisher journal to identify a file that failed ingestion. An absent path or a low row count alone does not establish that.
2. Preserve its source-batch assignment, then delete only that rejected zero-byte, corrupt or invalid file.
3. Publish a complete, valid replacement of the same logical batch under exactly the same name, through a temporary name and an atomic rename. Record the corrected content identity in the journal without skipping source progress.
4. Leave later files alone: they wait for that number, then continue. Confirm that the error clears before resuming publication.

Never use this to overwrite or replay a processed file. Fabric can move and later delete processed files, so reconcile the journal and retained `_ProcessedFiles` or `_FilesReadyToDelete` files before deciding an old batch is missing. If history is gone, stop for a planned reload rather than guessing a number. A valid Parquet file with zero rows is not a zero-byte file and needs no repair.

### Rebuild only for breaking changes

A type change, key change or rename needs a table rebuild: suspend the publisher, delete the table folder, wait for the table to disappear, then reload it. The procedure is in [The Landing-Zone Contract](38%20-%20The%20Landing-Zone%20Contract.md). Deleting the folder drops the mirrored table, so have a reload plan first.

![Two procedures: replace a failed file at the same index while later files wait; or suspend the publisher, delete the table folder, wait for the table to disappear, reload it and wait for it to reappear.](../assets/diagrams/chapter-37/walkthrough-repair-versus-rebuild.png)

*Figure 41.1: Repair a rejected file at its original number; rebuild only for a breaking change. Editable source: [Excalidraw](../assets/diagrams/chapter-37/walkthrough-repair-versus-rebuild.excalidraw).*

## The table is empty or missing

1. **Started?** An API-created item stays `Initialized` until you call `startMirroring`.
2. **Capacity running?** Replication stops while it is paused.
3. **Folder and first file?** Check the folder name, any `<schema>.schema` parent, `_metadata.json` and `00000000000000000001.parquet`, and look for a gap in the numbers.
4. **Table error?** If files have left the folder but no rows appear, read the table's `error` and `processedRows` before you republish anything.
5. **Endpoint behind?** If Spark or a shortcut shows the data in OneLake but the SQL analytics endpoint does not, metadata sync is behind; do not republish. Check it in the endpoint:

```sql
SELECT *
FROM sys.dm_db_external_tables_log_status;
```

`last_update_time_utc` shows each table's last new data, and `is_blocked = 1` flags a blocked update. Select **Refresh** in the endpoint, or run `EXEC sys.sp_dw_refresh_ext_table "dbo.customers";` for one table. Both need the new metadata sync (**Workspace settings** › **Data Warehouse**).

## Duplicate rows

| Cause | Fix |
| --- | --- |
| The same changes went into two files | Save the batch-to-file assignment before upload; on recovery, verify the existing file instead of republishing. |
| The extraction position was lost | Store the watermark or change token durably, outside the landing zone. |
| Two publishers wrote one table | Use one publisher per table, and assign each number once. |
| Replayable rows use marker `0` | Inserts never check keys. Use upserts (`4`), and keep batches in order. |

Find duplicates (use your own key columns):

```sql
SELECT id, COUNT(*) AS copies
FROM [dbo].[customers]
GROUP BY id
HAVING COUNT(*) > 1;
```

## Missing rows

| Cause | Fix |
| --- | --- |
| The checkpoint passed unpublished rows or late commits | Advance only after verified publication; timestamp polling also needs late-commit handling. |
| The source query misses rows | Look for implicit filters, such as excluded soft-deleted rows. |
| Fabric read a partial file | Upload under an underscore name, then rename atomically. |
| Wrong row operation, or a missing file number | Check `keyColumns` and `__rowMarker__`; restore a missing batch at its original number. |
| A late file overwrote newer data | `LastUpdateTimeFileDetection` orders by storage time; use sequential names when order matters. |

## Stale values

Updates must carry the complete row, with `__rowMarker__` `1` or `4` and the right `keyColumns`. Then check whether an older batch was published after a newer one; only ordered publication prevents that.

## Row counts do not match

1. Compare source and destination at the same stable checkpoint, after the initial load has finished.
2. Check that every table is `Replicating`, not `Failed`, and that the expected files match their assignments.
3. Count with `COUNT(*)`, not [Rows replicated](#what-rows-replicated-means).

Other causes are unsupported types, schema errors, and deletes that were never captured or lack `__rowMarker__ = 2`. Read the table error rather than assume Fabric skipped bad rows.

## Publisher errors

| Symptom | Fix |
| --- | --- |
| OneLake returns `401` or `403` | Use a token for `https://storage.azure.com/.default` and grant **Read and write** on the item; if 403 persists, test workspace Contributor. Only workspace Admins and Members can share the item. |
| `403` only from a publisher outside Fabric | Check the OneLake tenant setting for apps external to Fabric; see [Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md). |
| Fabric REST returns `429` | Wait `Retry-After` seconds, then retry. Log the status and `requestId` of other errors. |
| No new data and no Fabric error | The publisher, its source or its credentials failed. Alert when **Last completed** stops moving. |
| Source change history expired, or a slot or stream was dropped | Rebuild the table with a full reload; a new slot or stream cannot recover missed changes. |
| Uploads time out or cannot connect | Check outbound HTTPS and any private-link route; see [Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md). |

## Retries and growing lag

A lasting **Running with warning** with growing lag usually means a table is failing or being retried. Read the table's error and the publisher's logs, check the capacity is running and not throttled, then fix the cause.

## Before you stop and restart

Do not use stop and start as a retry. For Open Mirroring, stopping and restarting the mirrored database restarts replication from the beginning. Treat it as a full reload: your publisher must be able to republish every table, because Fabric's processed-file retention is not a backup of your source. To fix one table, repair its file or rebuild that table instead.

Resuming after a capacity pause is different: the database shows `Paused`; select **Resume replication** to continue from where it stopped. After a long pause, Fabric might reseed from the beginning.

## Fabric limits and capacity

| Message or symptom | Cause and fix |
| --- | --- |
| `The replication is being throttled and expected to continue at YYYY-MM-DDTHH:MM:ss.` | Over 1 TB of change data in a mirrored database in a day. Wait until the time shown; plan reloads around the limit. |
| `The tables count might exceed the limit, there could be some tables missing.` | Over 1,000 tables. Move the extra table folders to another mirrored database. |
| Item unavailable; replication stopped | Capacity paused (storage is still billed). Resume it, then select **Resume replication**. |
| Replication slow or stopped | Capacity throttled or trial expired. Wait, scale up, or buy a capacity. |
| Text cut off at 8,000 characters | Tables created before 18 November 2025 use `varchar(8000)`. Rebuild for `varchar(max)` up to 16 MB. |
| Item stops working after its owner leaves | Ownership cannot change. Recreate it with an automation identity. |

## Slow replication

1. **Measure each stage.** Time extraction, upload and Fabric processing apart; `lastSyncDateTime` and your publisher's logs show where time goes.
2. **Batch changes.** Tiny files slow processing; Microsoft gives no target size, so benchmark.
3. **Keep merge keys narrow.** Microsoft suggests fewer than five key columns. Fabric hashes the key to find candidate rows, then compares the full key, so wide keys cost more per change.
4. **Expect updates to cost more than inserts.** An update marks the old row deleted and writes a new one.
5. **Parallelise by table,** with one ordered publisher per table.

To spare the source, extract off-peak and filter watermarks on indexed or partition columns. No formula predicts elapsed time; measure with your own data.

## Frequently asked questions

**Can several applications write to one landing zone?** Yes, with one coordinated writer per table; two writers on a table can collide on file numbers or publish out of order.

**Can one publisher feed several mirrored databases?** Yes. Keep a checkpoint and acknowledgement per destination, so that one failed destination cannot hide missing data.

**Are schema changes supported?** Partly: added Parquet columns are, but type and key changes need a rebuild. The rules are in [The Landing-Zone Contract](38%20-%20The%20Landing-Zone%20Contract.md).

## Further reading

- [Troubleshoot Fabric mirrored databases](https://learn.microsoft.com/fabric/mirroring/troubleshooting)
- [Monitor Fabric mirrored database replication](https://learn.microsoft.com/fabric/mirroring/monitor)
- [Open Mirroring landing zone requirements and formats](https://learn.microsoft.com/fabric/mirroring/open-mirroring-landing-zone-format)
- [Open Mirroring best practices](https://learn.microsoft.com/fabric/mirroring/open-mirroring-best-practices)
- [Get Tables Mirroring Status API](https://learn.microsoft.com/rest/api/fabric/mirroreddatabase/mirroring/get-tables-mirroring-status)
- [SQL analytics endpoint metadata sync](https://learn.microsoft.com/fabric/data-engineering/sql-analytics-endpoint-metadata-sync)
- [Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 40: Tools, SDK and APIs](40%20-%20Tools%2C%20SDK%20and%20APIs.md) | **Next:** [Chapter 42: Open-Source Project Profiles](42%20-%20Open-Source%20Project%20Profiles.md)
