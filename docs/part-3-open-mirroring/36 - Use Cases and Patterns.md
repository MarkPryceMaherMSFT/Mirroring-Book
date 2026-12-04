# Chapter 36: Use Cases and Patterns

> **Part 3: Open Mirroring**
>
> **Purpose:** Choose an Open Mirroring pattern for legacy databases, other clouds, device data, files or an ISV product, and see how each one detects changes.

**Part index:** [Chapters in Part 3](readme.md)

Every publisher follows the same contract; what differs is how the source reveals its changes. This chapter works through five cases, then maps each pattern to a project you can study.

## Legacy databases

**Scenario.** A critical application runs on IBM Db2, Teradata, Sybase or mainframe VSAM files, which Fabric cannot mirror natively, and the business wants near-real-time reporting.

**Approach.**

1. **Capture** with the source's CDC facility, or a partner connector, for that exact version. A custom audit table works if it records every insert, update and delete.
2. **Stage** each batch as a Parquet file or an in-memory Arrow table.
3. **Publish**: durably record the batch's source range, content identity and file number, upload under a temporary name, then rename without overwriting.
4. **Checkpoint**: advance the source position only after verified publication is recorded; after a crash, reconcile the same batch and number before retrying. A source acknowledgement must cover only a contiguous published prefix, including every affected table.

[Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md) covers steps 3 and 4, where most publishers fail.

## Multi-cloud consolidation

**Scenario.** Business units run PostgreSQL on AWS RDS, Google BigQuery and Azure SQL Database, and the organisation wants all three in Fabric.

**Approach.** Mirror [Azure SQL Database](../part-2-sources/13%20-%20Azure%20SQL%20Database.md) and [Google BigQuery](../part-2-sources/23%20-%20Google%20BigQuery.md) natively, and use Open Mirroring for RDS PostgreSQL.

### PostgreSQL polling example

This function reads one page of changes by timestamp, with a soft-delete flag. It expects `id`, `name`, `updated_at` (`timestamptz`) and a non-null Boolean `is_deleted`, with `id` declared as the key.

```python
from contextlib import closing
from datetime import datetime

import psycopg2
from psycopg2 import sql
import pyarrow as pa

CHANGE_SCHEMA = pa.schema([
    pa.field("id", pa.int64(), nullable=False),
    pa.field("name", pa.string()),
    pa.field("updated_at", pa.timestamp("us", tz="UTC"), nullable=False),
    pa.field("is_deleted", pa.bool_(), nullable=False),
    pa.field("__rowMarker__", pa.int32(), nullable=False),
])

def extract_from_rds_postgres(
    connection_options: dict,
    source_schema: str,
    source_table: str,
    watermark: tuple[datetime, int],
    upper_bound: datetime,
) -> tuple[pa.Table, tuple[datetime, int]]:
    """Read one bounded page without advancing the durable source position."""
    query = sql.SQL("""
        SELECT id, name, updated_at, is_deleted
        FROM {}.{}
        WHERE (updated_at, id) > (%s, %s)
          AND updated_at <= %s
        ORDER BY updated_at, id
        LIMIT 100000
    """).format(sql.Identifier(source_schema), sql.Identifier(source_table))
    with closing(psycopg2.connect(**connection_options)) as conn:
        with conn.cursor() as cursor:
            cursor.execute(query, (*watermark, upper_bound))
            rows = cursor.fetchall()

    records = []
    for row_id, name, changed_at, deleted in rows:
        if row_id is None or changed_at is None or deleted is None:
            raise ValueError("The polling key, timestamp, and delete flag are required")
        records.append({
            "id": row_id,
            "name": name,
            "updated_at": changed_at,
            "is_deleted": deleted,
            "__rowMarker__": 2 if deleted else 4,
        })
    next_watermark = (rows[-1][2], rows[-1][0]) if rows else watermark
    return pa.Table.from_pylist(records, schema=CHANGE_SCHEMA), next_watermark
```

Keep the same upper bound while paging, skip empty pages, and save each watermark only after its page is published. The function opens a connection per call; for many pages, pass one in. Every row carries a marker, so the table is incremental from its first file; a large first load runs faster as a marker-free snapshot.

Timestamp polling misses late commits with older timestamps, hard deletes and rows that change while you page, and a safety lag does not cure this. For every change, use logical decoding (the mirror_postgres profile in [Open-Source Project Profiles](42%20-%20Open-Source%20Project%20Profiles.md) uses Debezium). For current state only, re-read an overlapping window and reconcile it. Either way, keep soft-deleted rows until they are published.

## IoT and device data

**Start with Real-Time Intelligence.** For append-only telemetry, an eventstream feeding an eventhouse is usually the better fit. Choose Open Mirroring when readings are keyed and updated, such as each device's latest state, or when consumers need a mirrored database.

**Scenario.** A manufacturer collects readings from thousands of sensors through Azure IoT Hub.

**Approach.** Azure Stream Analytics, or an Azure Function with an IoT Hub trigger, writes each micro-batch, such as a five-minute window, as one Parquet file. The window is only part of the end-to-end latency, so measure it.

- Key each event uniquely, for example device ID plus event ID.
- Send replayable events as upserts (marker `4`), because insert marker `0` does not deduplicate.
- If events are never replayed, omit `__rowMarker__`: eligible marker-free Parquet files take a faster direct-staging path.
- For custom retention or layout, copy the data into a lakehouse or warehouse table.

## Excel and CSV files

**Scenario.** Finance keeps master data in a weekly-updated Excel workbook that analysts join with transactions in Power BI.

**Approach.** When the workbook changes in SharePoint Online or Azure Blob Storage, a Power Automate flow or Azure Logic App downloads it, and a Python Azure Function converts it to Parquet; Excel is not a landing-zone format. The publisher compares keys with the last published workbook, then publishes upserts and deletes.

You can also run the entire publishing job in Fabric. Keep the workbook in a Lakehouse's **Files** area (where OneLake file explorer can expose it for editing), and schedule a Fabric pipeline to call the conversion and publisher notebook. Read a complete saved version before converting it. For a workbook with several sheets, use `pandas.ExcelFile` to enumerate them, read each approved sheet by name and map it to its own table, schema, keys and sequence. A SharePoint-hosted workbook can instead be downloaded through Microsoft Graph with the approved connection identity. In either case, publish the **converted Parquet**, not the workbook, to the mirror's landing zone. The schedule and publisher processing time are part of the freshness budget.

### Workbook conversion example

This helper validates the workbook against a declared schema and writes its current rows. It needs `openpyxl`, and the cleaned column names must match the schema and `_metadata.json`.

```python
import pandas as pd
import pyarrow as pa
import pyarrow.parquet as pq
from io import BytesIO

def excel_to_parquet(
    excel_bytes: bytes,
    schema: pa.Schema,
    key_columns: list[str],
    incremental: bool = True,
) -> bytes:
    """Encode a full workbook or its current rows with an explicit schema."""
    df = pd.read_excel(BytesIO(excel_bytes), engine="openpyxl")
    df.columns = [str(col).strip().replace(" ", "_").lower() for col in df.columns]
    if df.columns.duplicated().any() or "__rowMarker__" in schema.names:
        raise ValueError("Require unique names and a schema without the row marker")
    if set(df.columns) != set(schema.names):
        raise ValueError("Workbook columns must match the declared schema")
    if not key_columns or not set(key_columns).issubset(schema.names):
        raise ValueError("Declare valid key columns")
    if df[key_columns].isna().any().any() or df.duplicated(key_columns).any():
        raise ValueError("Workbook keys must be non-null and unique")
    table = pa.Table.from_pandas(df, schema=schema, preserve_index=False, safe=True)
    if incremental:
        table = table.append_column(
            "__rowMarker__", pa.array([4] * table.num_rows, type=pa.int32())
        )
    buf = BytesIO()
    pq.write_table(table, buf)
    return buf.getvalue()
```

Call it with `incremental=False` for the first file, so that the snapshot has no `__rowMarker__`.

### Deleting rows that left the workbook

Upserts never remove a row, so compare the last published keys with the new ones and send a delete (marker `2`) for each key that has gone. Here, `payload` is the output of `excel_to_parquet`:

```python
def delete_rows(last_keys: set, current_keys: set,
                key_columns: list[str], schema: pa.Schema) -> pa.Table:
    """Marker-2 rows for keys published before but missing from the new workbook."""
    if (not key_columns or len(set(key_columns)) != len(key_columns)
            or not set(key_columns).issubset(schema.names)
            or "__rowMarker__" in schema.names):
        raise ValueError("Require unique key columns and an unmarked schema")
    if any(not field.nullable for field in schema
           if field.name not in key_columns):
        raise ValueError("Delete-only rows need nullable non-key columns")
    keys = last_keys - current_keys
    if any(not isinstance(key, tuple) or len(key) != len(key_columns)
           or any(value is None for value in key) for key in keys):
        raise ValueError("Every removed key must be a complete, non-null tuple")
    marked = schema.append(pa.field("__rowMarker__", pa.int32(), nullable=False))
    rows = []
    for key in sorted(keys):
        row = {name: None for name in schema.names}
        row.update(zip(key_columns, key))
        row["__rowMarker__"] = 2
        rows.append(row)
    return pa.Table.from_pylist(rows, schema=marked)

current = pq.read_table(BytesIO(payload), columns=key_columns)
current_keys = set(zip(*(current.column(k).to_pylist() for k in key_columns)))
```

Keys are tuples, so composite keys work. Delete rows carry the full typed schema with null non-key values; declare those columns as nullable, and remember that an empty workbook still needs its deletes. The two files never share a key, so either can go first; durably assign both files before publishing, save the new key set only after both publications are confirmed, and never let a late trigger apply an older workbook over a newer one. Keep the workbook version and each file's assignment so a partial run can reconcile the already-published file instead of renumbering it.

![The last published workbook (K100, K200, K300) is compared by key with the current one (K100, K300, K400): current rows become marker 4 upserts and the missing K200 becomes a marker 2 delete](../assets/diagrams/chapter-35/walkthrough-workbook-key-diff.png)

*Figure 36.1: Re-reading a workbook needs a key diff: upserts for current rows, deletes for missing keys. Editable source: [Excalidraw](../assets/diagrams/chapter-35/walkthrough-workbook-key-diff.excalidraw).*

## ISV and partner integrations

**Scenario.** An independent software vendor (ISV) wants a "Connect to Microsoft Fabric" feature in its SaaS product.

**Approach.** Customers switch on a Fabric module and authorise a dedicated Microsoft Entra application on their mirrored database; never collect a user's Fabric password. The module writes to the customer's landing zone. Then:

- Use one identity per customer, scoped to that customer's mirrored database.
- Document the tables, keys, column types and row-marker behaviour that customers should expect.
- Test every schema change against [The Landing-Zone Contract](38%20-%20The%20Landing-Zone%20Contract.md), and reset tables with its rebuild procedure.
- Run one ordered publisher per customer table.
- Add `_partnerEvents.json` at the landing-zone root to identify your product and source type; Microsoft strongly recommends it.

Microsoft's [open mirroring partner ecosystem](https://learn.microsoft.com/fabric/mirroring/open-mirroring-partners-ecosystem) lists existing integrations, such as MongoDB Atlas, Oracle GoldenGate 23ai, Qlik and CData; confirm versions and support with each vendor.

## Patterns and projects

Choose the pattern by what your source can tell you, then study a project that implements it in [Open-Source Project Profiles](42%20-%20Open-Source%20Project%20Profiles.md).

| Pattern | Detects changes from | Misses | Example projects |
| --- | --- | --- | --- |
| Log-based CDC | The log or change stream, in commit order | Nothing, if the log is retained | mirror_postgres; MongoDB_Fabric_Mirroring; MariaDBMirroring |
| Change tracking or streams | A change table or stream kept by the source | Intermediate values | GenericMirroring (SQL Server); Snowflake notebook |
| Trigger-based change table | Triggers that log each change | Changes that bypass triggers, such as `TRUNCATE` | MySQL notebook |
| Timestamp or key polling | `updated_at` or an increasing key | Hard deletes and late commits; key polling also misses updates | impulse_sync |
| Snapshot and diff | A full read compared with the last one | Changes between reads | fabric-mirroring-synapse (my project) |
| Files | Each new file | Removed rows, unless you compare keys | Fabric-OpenMirroring-for-files; GenericMirroring file adapters |
| Micro-batched events | Each event | Nothing, for append-only data | None profiled |

All of these use sequential file names; timestamp-based detection suits only independent files whose order does not matter. No publishing SDK can repair a capture gap, so choose the pattern first.

## Further reading

- [Open mirroring landing zone requirements and format](https://learn.microsoft.com/fabric/mirroring/open-mirroring-landing-zone-format)
- [Best practices for open mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/open-mirroring-best-practices)
- [Fabric Toolbox open mirroring samples](https://github.com/microsoft/fabric-toolbox/tree/main/samples/open-mirroring)
- [What is Real-Time Intelligence?](https://learn.microsoft.com/fabric/real-time-intelligence/overview)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 35: What Open Mirroring Is and When to Use It](35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md) | **Next:** [Chapter 37: Quick Start: Your First Open Mirrored Table](37%20-%20Quick%20Start%20-%20Your%20First%20Open%20Mirrored%20Table.md)
