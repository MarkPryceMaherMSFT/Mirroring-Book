# Chapter 38: The Landing-Zone Contract

> **Part 3: Open Mirroring**
>
> **Purpose:** The reference for what Fabric expects in the landing zone: folders, `_metadata.json`, file names, row markers, schema changes and table rebuilds.

**Part index:** [Chapters in Part 3](readme.md)

Your publisher writes the landing zone and Fabric reads it. This chapter is the contract; [Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md) covers delivering it safely. Fabric needs nothing more: no `settings.json`, commit markers or watermark folders. Keep publisher state elsewhere, or in files whose names start with `_`, which Fabric ignores.

## Folder layout

```text
Files/LandingZone/
    orders/
        _metadata.json
        00000000000000000001.parquet
        00000000000000000002.parquet
    dbo.schema/
        customers/
            _metadata.json
            00000000000000000001.parquet
```

Each table folder becomes one Delta table, and Fabric looks for new folders on every pass. Folders directly under `Files/LandingZone` belong to the `dbo` schema; for another schema, nest them in a `<schema>.schema` folder.

### Table folders are identities

Fabric tracks each table folder by its ETag. Delete a folder and Fabric drops the table; re-create it and Fabric drops and reloads the table from the new files. So create each folder once, after an `exists()` check, never as part of a routine retry.

## The `_metadata.json` file

Every table folder needs a `_metadata.json`, created before the first data file. For Parquet, the minimum is the key:

```json
{
  "keyColumns": ["order_id", "line_id"]
}
```

Without `keyColumns`, Fabric can only insert. You can add a key to an insert-only table later, but you cannot change it once it is declared.

| Field | Use |
| --- | --- |
| `keyColumns` | Columns that match updates, deletes and upserts; the names must match the file exactly |
| `fileDetectionStrategy` | `SequentialFileName` (the default) or `LastUpdateTimeFileDetection` |
| `isUpsertDefaultRowMarker` | `true` treats marker-free rows as upserts, not inserts |
| `SchemaDefinition` | Columns, types and nullability for delimited text |
| `FileFormat` | Defaults to CSV; set `DelimitedText` for other delimited formats |
| `FileExtension` | Such as `csv`, `tsv` or `psv`; required for delimited text |
| `FileFormatTypeProperties` | Header, separators, quoting, escaping, nulls and encoding for delimited text |

### Delimited text

A complete `_metadata.json` for a CSV table:

```json
{
  "keyColumns": ["id"],
  "SchemaDefinition": {
    "Columns": [
      { "Name": "id", "DataType": "Int32" },
      { "Name": "name", "DataType": "String", "IsNullable": true },
      { "Name": "joined", "DataType": "IDate", "IsNullable": true }
    ]
  },
  "FileExtension": "csv",
  "FileFormatTypeProperties": {
    "FirstRowAsHeader": true,
    "ColumnSeparator": ",",
    "NullValue": "",
    "Encoding": "UTF-8"
  }
}
```

- A header row is required, and `FirstRowAsHeader` must be `true`.
- `DataType` accepts `Double`, `Single`, `Int16`, `Int32`, `Int64`, `DateTime`, `IDate`, `ITime`, `String`, `Boolean` and `ByteArray`.
- The defaults are `\r\n` row ends, comma separators, `"` quotes, `\` escapes and UTF-8.
- For `.tsv`, `.psv` and other formats, set `"FileFormat": "DelimitedText"` and the matching `FileExtension` and `ColumnSeparator`.
- The schema cannot evolve: rebuild the table to change its columns.

### Parquet

Parquet files carry their own schema. Use valid pairs of logical and physical types (`DATE` must be stored as `INT32`, not `INT64`) and simple types: complex values as JSON strings, and images or geography as binary. Both formats can be uncompressed or use Snappy, GZIP or ZSTD. Excel is not a landing-zone format; [Use Cases and Patterns](36%20-%20Use%20Cases%20and%20Patterns.md) shows a conversion.

### Nonsequential detection

For files with unique, non-numeric names, switch to timestamp detection:

```json
{
  "keyColumns": ["id"],
  "fileDetectionStrategy": "LastUpdateTimeFileDetection",
  "isUpsertDefaultRowMarker": true
}
```

The two settings are independent. Timestamp detection applies each visible set of unprocessed files in storage `LastModified` order, not source order: equal timestamps have no defined order, a late file can apply after newer ones, and a rewritten processed path is never read again. Keep sequential names for order-sensitive change data.

### Identifying the publisher

Partners should put a `_partnerEvents.json` file at the landing-zone root, not in each table folder; Microsoft strongly recommends it. It holds a `partnerName`, kept the same across all your mirrored databases, and a `sourceInfo` object with `sourceType`, `sourceVersion` and `additionalInformation`.

## Row markers

Change files carry an integer `__rowMarker__` column; this book uses Arrow `int32`.

| Value | Operation | If the key exists | If the key does not exist |
| --- | --- | --- | --- |
| `0` | Insert | Inserts another row, with no duplicate check | Inserts the row |
| `1` | Update | Updates the row | Inserts the row |
| `2` | Delete | Deletes the row | Does nothing |
| `4` | Upsert | Updates the row | Inserts the row |

- Make `__rowMarker__` the last column. Some projects put it first; follow Microsoft's requirement, which puts it last.
- Fabric applies files in order and rows from top to bottom, so keep each key's changes in commit order.
- Updates and upserts carry every column; deletes need only the key.
- In a Parquet file that mixes operations, keep the full typed schema, with typed nulls in unused nullable columns.
- To change a key, delete the old key, then insert the new row.

![The target holds E0001 in Bellevue; the change file deletes E0001 (null location, marker 2), then inserts E0002 in Bellevue (marker 0); afterwards the target holds E0002 and E0001 is gone](../assets/diagrams/chapter-36/walkthrough-key-change-operations.png)

*Figure 38.1: Changing a key takes two ordered rows: delete the old key, then insert the new one. Editable source: [Excalidraw](../assets/diagrams/chapter-36/walkthrough-key-change-operations.excalidraw).*

This is one change file for a table keyed on `id`:

| id | name | `__rowMarker__` |
| --- | --- | --- |
| 1 | Ada | 4 |
| 1 | Ada Lovelace | 1 |
| 2 | Grace | 4 |
| 2 | NULL | 2 |

The result is key `1` named Ada Lovelace, and no key `2`. Replayed after a newer batch, these rows would overwrite newer data: upserts do not make replays safe.

### Initial load

Leave `__rowMarker__` out of the initial snapshot: Fabric inserts every row of a marker-free file, unless `isUpsertDefaultRowMarker` is `true`. Once any file has the marker, the table is incremental. A later marker-free file still uses the configured default operation: insert, or upsert when `isUpsertDefaultRowMarker` is `true`; it never replaces the table. To reload, [rebuild the table](#rebuilding-a-table).

### Insert-only tables

For a genuinely insert-only Parquet stream, omit the marker from every file: eligible marker-free files use faster direct staging. A file with markers takes the row-based path, even if every marker is `0`. Never drop the marker from CSV files, or from a stream that can update or delete rows.

## File names and delivery

Sequential file names have 20 digits, zero-padded, starting at 1:

```text
00000000000000000001.parquet
00000000000000000002.parquet
00000000000000000003.parquet
```

- Add exactly one for each file. Never skip, reuse or go back, even after a restart. A missing number blocks every later file.
- Numbers count within a partition. Treat each table folder as one partition with one writer, as this book does, unless your producer's documentation says otherwise.
- Upload under a `_` name, such as `_00000000000000000003.parquet`, then rename the file to its final name with the ADLS Gen2 rename operation. Parallel or multistep publishers can stage files in the reserved `_scratchPad` folder instead. Copying and then deleting is not atomic.
- Before the rename, check that the file is complete and valid. Never publish a partial, corrupt or zero-byte file; a valid Parquet file with zero rows is fine.
- Never append to, overwrite or reuse a final name.
- Microsoft recommends no file size. Fewer, larger files merge more efficiently, so benchmark with your own data.

Fabric moves processed files to `_ProcessedFiles` or `_FilesReadyToDelete` and deletes them after seven days. It leaves the latest file in place as a reference, not as your checkpoint. A missing final path is not proof that its batch was never applied: reconcile the durable journal and retained processed files, and stop for a planned reload if the publication history is lost. Replacing a confirmed failed file at the same number is a separate recovery procedure, not permission to replay a processed file.

## Schema changes

Classify each source schema change before you publish data after it:

| Change | What Fabric does | What to do |
| --- | --- | --- |
| Add a column | Adds it to the table | Keep publishing |
| Drop a nullable column | Stores NULL in new rows; old rows keep their values | Keep publishing; rebuild only to remove the column |
| Drop a non-nullable column | Schema merge fails | Rebuild, or keep publishing the column |
| Change a column's type | Stops replication for that table with an error | Rebuild, then republish |
| Rename a column | Treats it as a drop plus an add | Rebuild to retire the old name |
| Rename a table | Treats the new folder as a new table | Rebuild under the new name |
| Change the key | Not allowed once declared | Rebuild with the new key |
| Change a delimited-text schema | Not supported | Rebuild |

### Rebuilding a table

1. Stop publishing to the table.
2. Delete its whole landing-zone folder. If Fabric is still reading the folder and the delete fails, retry it.
3. Wait until the table disappears from the mirrored database.
4. Re-create the folder (under the new name, for a rename) with `_metadata.json` and a complete initial load.
5. Resume incremental files only after the table reappears.

Never stop and restart the mirrored database to fix one table: that restarts every table. To repair a single failed file instead, see [Troubleshooting Open Mirroring](41%20-%20Troubleshooting%20Open%20Mirroring.md).

## Checklist

Microsoft's [publication and recovery checklist](https://learn.microsoft.com/fabric/mirroring/open-mirroring-best-practices#publication-and-recovery-checklist) covers this contract. This book adds two rules, both in the checklist in [Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md): keep the source checkpoint apart from the file sequence, and give each table one coordinated writer.

## Further reading

- [Open mirroring landing zone requirements and format](https://learn.microsoft.com/fabric/mirroring/open-mirroring-landing-zone-format)
- [Best practices for open mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/open-mirroring-best-practices)
- [Parquet logical types](https://github.com/apache/parquet-format/blob/master/LogicalTypes.md)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 37: Quick Start: Your First Open Mirrored Table](37%20-%20Quick%20Start%20-%20Your%20First%20Open%20Mirrored%20Table.md) | **Next:** [Chapter 39: Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md)
