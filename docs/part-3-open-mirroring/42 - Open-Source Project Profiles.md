# Chapter 42: Open-Source Project Profiles

> **Part 3: Open Mirroring**
>
> **Purpose:** Compare the public Open Mirroring projects on the same terms: what each does, how to run it, and what to fix before you rely on it.

**Part index:** [Chapters in Part 3](readme.md)

Every profile uses the same template: a summary table, **How to run it** and **Notes**. The notes list known gaps at the version reviewed, with fixes. They come from reading the code at the linked commit, not from incidents, so check them against the version you deploy. Most fixes apply three rules from [Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md): publish through a temporary name and an atomic rename, never overwrite a final file, and advance the source checkpoint only after publication.

[Choosing a Solution](43%20-%20Choosing%20a%20Solution.md) compares the projects and their licences. Microsoft's Python SDK is in [Tools, SDK and APIs](40%20-%20Tools%2C%20SDK%20and%20APIs.md).

## GenericMirroring

| Item | Detail |
| --- | --- |
| What it is | A Fabric Toolbox publisher, [GenericMirroring](https://github.com/microsoft/fabric-toolbox/tree/main/samples/open-mirroring/GenericMirroring): `mirrorconfig.json` drives source polling or file watching, then Parquet, local staging and upload to OneLake |
| Source systems | SQL Server (2008–2022, as the README states), Excel, CSV, Access and SharePoint Lists |
| Change detection | SQL Server: initial extract, then `CHANGETABLE(CHANGES ...)` polling. Files and Access: full re-read compared with a cached copy. SharePoint Lists: one Graph request |
| Language and runtime | C# on .NET 8 on Windows; Access needs the ACE OLE DB provider, and the AzCopy path needs AzCopy and PowerShell |
| Licence and authorship | [MIT](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/LICENSE) (Microsoft). The Excel adapter uses [EPPlus 7.5.3](https://github.com/EPPlusSoftware/EPPlus/blob/213a22d8c0f0fe98086b0240a1f8a12d56109483/license.md), under Polyform Noncommercial or commercial terms |
| Status and maintenance | Proof of concept: the [samples README](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/README.md) says it is not for production. Version reviewed: `b0183fb` |

**How to run it**

1. Read [Program.cs](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/GenericMirroring/Program.cs), [mirrorconfig.json](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/GenericMirroring/mirrorconfig.json) and [Upload.cs](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/GenericMirroring/Upload.cs) together; the configuration alone does not show the execution path.
2. Use a Windows test host with .NET 8, the source drivers and network access to the source and OneLake. Create the mirrored database and identity as in [Quick Start: Your First Open Mirrored Table](37%20-%20Quick%20Start%20-%20Your%20First%20Open%20Mirrored%20Table.md).
3. Configure one source table and one destination, and set every enable flag: some code paths check settings the example omits. Keep credentials out of source control.
4. Review the SQL before you enable Change Tracking on a source.

**Notes**

- **Progress runs ahead of delivery.** One database-level watermark advances around per-table extracts, and callers can advance state before an upload succeeds. Fix: bound each run by one source version, and record progress per table after publication.
- **Uploads overwrite.** The direct path writes final names with overwrite on, and the AzCopy path ignores the exit code. Fix: temporary name, atomic rename, checked result.
- **File sources lack stable keys and deletes.** Rows are keyed by position (`_id_`) against an in-memory cache. Fix: business keys, a persisted last snapshot, and `__rowMarker__ = 2` for missing keys.
- **Smaller gaps.** The CSV reader breaks quoted fields, the SharePoint adapter ignores continuation pages, the sample configuration does not always put `__rowMarker__` last, and one watermark cannot cover several destinations. The README's TODO adapters (dedicated SQL pool, BigQuery, Redshift, ODBC) do not exist yet.
- Test two SQL tables changing during extraction, a restart during upload, and nulls, decimals and large integers through [Parquet.cs](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/GenericMirroring/Parquet.cs). For files, reorder and remove rows and add a quoted field.

![SQL Server, Excel, CSV, Access and SharePoint List adapters feed Program.cs, which stages Parquet for Upload.cs; a note lists the hardening needed: stable keys, missing-key deletes and verified publication.](../assets/diagrams/chapter-39/walkthrough-generic-adapters.png)

*Figure 42.1: GenericMirroring's adapters share one upload path. Editable source: [Excalidraw](../assets/diagrams/chapter-39/walkthrough-generic-adapters.excalidraw).*

## Fabric Toolbox notebooks

| Item | Detail |
| --- | --- |
| What it is | Five [Toolbox notebooks](https://github.com/microsoft/fabric-toolbox/tree/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring) that each extract one source, write Parquet and publish it; custom publishers, not the native SharePoint, MySQL or Snowflake connectors |
| Source systems | Excel files in OneLake or SharePoint, SharePoint Lists, MySQL and Snowflake |
| Change detection | Excel and SharePoint: full read of current contents. MySQL: triggers fill a change table. Snowflake: snapshot, then Snowflake streams |
| Language and runtime | Python in Fabric notebooks, with Microsoft Graph for SharePoint; each embeds its own helper class, which differs from the SDK |
| Licence and authorship | [MIT](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/LICENSE) (Microsoft). Source licences and notebook compute cost extra |
| Status and maintenance | Proof of concept. Version reviewed: `b0183fb` |

| Notebook | Run once | Incremental step | Destructive or risky step |
| --- | --- | --- | --- |
| [Excel Mirroring](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/Excel%20Mirroring/excelmirroring.ipynb) | Setup cells | Scan a OneLake folder and publish each sheet | `clean="true"` removes and recreates the table |
| [SharePoint Excel](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/SharepointExcelMirroring/sharepoint-excel-mirroring.ipynb) | Setup cells | Download through Graph, then convert | Reads only the first `children` page |
| [SharePoint Lists](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/SharepointListMirroring/sharepoint-list-mirroring.ipynb) | Setup cells | Convert the returned list response | No paging or delta protocol |
| [MySQL](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/mysql%20Mirroring/mysqlmirroring.ipynb) | `setup_cdc_for_table` creates the change table and triggers | `export_cdc_to_parquet`, then a later upload cell | Setup can drop and recreate triggers; export marks rows moved before upload |
| [Snowflake](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/Snowflake%20Mirroring/snowflakeMirroring.ipynb) | Create streams, extract snapshots | Query stream changes, then upload | `CREATE OR REPLACE STREAM` runs before the upload |

**How to run it**

1. Import one notebook into a test workspace, install its dependencies and find every configuration and credential cell.
2. Grant source access and OneLake write access, and check that the notebook runtime can reach the source.
3. Create an empty mirrored database and choose one small keyed source object.
4. Read every setup and reset cell before running it, and run initialisation once.
5. Schedule only the incremental cells, after fixing the gaps below; none is safe to run unattended at the version reviewed.

**Notes**

- **Workbooks and lists are current state, not a change stream.** Positional IDs change when rows move, and removed rows are never deleted. Fix: stable keys, all pages and missing-key deletes, as in [Use Cases and Patterns](36%20-%20Use%20Cases%20and%20Patterns.md).
- **MySQL acknowledges before delivery,** marking every unmoved row as moved before the upload, including rows that arrived after the select. Fix: publish a bounded set of change IDs, then acknowledge exactly that set.
- **Snowflake resets the stream before delivery,** so a failed upload loses changes. Moving the reset after upload still loses changes committed between extraction and reset. Fix: do not replace the stream during routine polling; consume a bounded stream set into durable staging in a committed source transaction, retain that set until publication is confirmed, and do not rely on sorting by row ID for order. See [Snowflake's stream transaction semantics](https://docs.snowflake.com/en/user-guide/streams-intro#table-versioning).
- The Snowflake helper class is defined after the cells that use it, and notebook helpers are not the SDK. For a Fabric-hosted workbook, the notebook can read the saved file from a Lakehouse, convert each approved sheet to Parquet and publish it from a scheduled pipeline. Follow [the workbook example](36%20-%20Use%20Cases%20and%20Patterns.md#excel-and-csv-files) to use business keys and carry deletes across runs.

![Three notebook paths: Excel and SharePoint upload current rows without deletes; MySQL marks change rows as moved before a later upload; Snowflake replaces its stream before a later upload.](../assets/diagrams/edition-2/notebook-publication-and-acknowledgement.png)

*Figure 42.2: In the MySQL and Snowflake notebooks, source progress moves before the upload. Editable source: [Excalidraw](../assets/diagrams/edition-2/notebook-publication-and-acknowledgement.excalidraw). [SVG](../assets/diagrams/edition-2/notebook-publication-and-acknowledgement.svg).*

## MariaDBMirroring

| Item | Detail |
| --- | --- |
| What it is | A container-based [Toolbox sample](https://github.com/microsoft/fabric-toolbox/tree/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/MariaDBMirroring): MariaDB binary log, MaxScale KafkaCDC, Kafka, a Python consumer, Parquet, landing zone |
| Source systems | MariaDB |
| Change detection | Log-based. The binary log (binlog) records committed changes, and global transaction IDs (GTIDs) mark positions in it. A consistent snapshot comes first |
| Language and runtime | Docker Compose with MariaDB, MaxScale, Kafka and a Python consumer |
| Licence and authorship | Publisher: [MIT](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/LICENSE) (Microsoft). MaxScale has its own licence; see the notes |
| Status and maintenance | Proof of concept. Version reviewed: `b0183fb` |

**How to run it**

1. Review the [Compose file](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/MariaDBMirroring/docker-compose.yml), [MaxScale configuration](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/MariaDBMirroring/config/maxscale/maxscale.cnf) and [consumer configuration](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/MariaDBMirroring/consumer/config.example.yaml). Pin the images, replace the example passwords and restrict exposed ports.
2. Configure source permissions, the Kafka topic and partition, table keys, durable state storage and destination credentials.
3. Run with the supplied local-only output first and inspect the Parquet. The 120-second poll and 1,000-row upload cap are sample settings, not Fabric limits.
4. Turn on OneLake delivery with the identity from [Quick Start: Your First Open Mirrored Table](37%20-%20Quick%20Start%20-%20Your%20First%20Open%20Mirrored%20Table.md), and check that state survives replacing the container.

**Notes**

- **Runtime licence.** The Compose file uses `mariadb/maxscale:latest`. [MaxScale 24.02](https://github.com/mariadb-corporation/MaxScale/blob/844ab7ab5033a54c934757cefea05173ce50934e/licenses/LICENSE2402.TXT) is under the Business Source License (BSL) 1.1: production use with fewer than three server instances, converting to GPL-2.0-or-later on 10 April 2027. Other versions have other terms, so pin the image and read its licence.
- **Saved offsets can cover rows in memory.** A capped flush publishes a prefix, then the [consumer](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/MariaDBMirroring/consumer/consumer.py) saves offsets for everything buffered, so a crash loses the rest. Fix: save offsets only up to the last published row.
- **Snapshot and stream overlap.** The consumer reads the Kafka end offset before opening the snapshot, so changes in between arrive twice; publish them as upserts (`4`), never inserts (`0`).
- **Collisions and failover.** On an existing file name it picks a new number instead of checking that file against its batch; it reads one hand-assigned partition; and it can fall back to local-only output, so monitor Fabric delivery.
- Test multi-domain [GTID values](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/samples/open-mirroring/MariaDBMirroring/consumer/gtid_utils.py), a crash with more than one flush buffered, Kafka retention expiry and many events for one key.

![MariaDB binlog changes flow through MaxScale and one Kafka partition to a Python consumer that buffers rows, flushes a capped prefix to Parquet, optionally uploads it, then saves offsets.](../assets/diagrams/chapter-41/walkthrough-mariadb-buffer-state.png)

*Figure 42.3: A saved offset can cover rows that exist only in memory. Editable source: [Excalidraw](../assets/diagrams/chapter-41/walkthrough-mariadb-buffer-state.excalidraw).*

## FabricBQSync

Use it only if [native BigQuery mirroring](../part-2-sources/23%20-%20Google%20BigQuery.md) does not fit, for example when you need its configurable extraction strategies and scheduling, and you are ready to run and pay for the Spark jobs.

| Item | Detail |
| --- | --- |
| What it is | [FabricBQSync](https://github.com/microsoft/FabricBQSync), a Microsoft accelerator that extracts BigQuery tables with Fabric Spark and publishes to a mirrored database (`MIRRORED_DATABASE` target) or a Lakehouse |
| Source systems | Google BigQuery |
| Change detection | Configurable: BigQuery `CHANGES` or `APPENDS`, or watermark predicates, each with different prerequisites and completeness |
| Language and runtime | Python package and installer notebook on Fabric Spark; a Lakehouse holds its metadata; a GCP service account reads BigQuery |
| Licence and authorship | [MIT](https://github.com/microsoft/FabricBQSync/blob/a8bf1f1bf26de9fdb2818322ec41d182ce9b511a/LICENSE), published by Microsoft; publication is not a support commitment |
| Status and maintenance | Tagged releases; mirrored-database support since 2.1.0. Version reviewed: `a8bf1f1` ([release log](https://github.com/microsoft/FabricBQSync/blob/a8bf1f1bf26de9fdb2818322ec41d182ce9b511a/Docs/ReleaseLog.md) 2.2.0) |

**How to run it**

1. Follow the [installation guide](https://github.com/microsoft/FabricBQSync/blob/a8bf1f1bf26de9fdb2818322ec41d182ce9b511a/Docs/Installation.md): import the installer notebook, attach its metadata Lakehouse, configure GCP service-account access and choose the project and dataset.
2. Select the `MIRRORED_DATABASE` target and turn on schema support, which that target needs.
3. Record the installed version and turn off automatic upgrades for production.
4. Start with one small keyed table and one extraction strategy, and check the first file, key and values before you turn on discovery or scheduling.

**Notes**

- **Initialisation can drop a table:** its initialisation and overwrite paths can delete a table folder and reseed it.
- **Marker position.** The [mirror conversion](https://github.com/microsoft/FabricBQSync/blob/a8bf1f1bf26de9fdb2818322ec41d182ce9b511a/Packages/FabricSync/FabricSync/BQ/Mirror.py) puts `__rowMarker__` before the data columns.
- **Order and partial publication.** Spark output loses source order once ordering columns are dropped, and a multi-file batch is not one transaction, although the code checks each rename. Fail the second file in a test: the retry must reconcile the first, not renumber or reset.
- **Three kinds of progress.** [Schedule telemetry](https://github.com/microsoft/FabricBQSync/blob/a8bf1f1bf26de9fdb2818322ec41d182ce9b511a/Packages/FabricSync/FabricSync/BQ/SyncUtils.py#L723-L756) records `max_watermark` and `mirror_file_index`; neither shows that Fabric applied the data. Budget for BigQuery queries, Spark, storage and egress.

![BigQuery extraction feeds Spark and per-table scratch files; part A becomes file N, part B fails at file N+1, so a retry must reconcile part A. Separate boxes show max_watermark and mirror_file_index.](../assets/diagrams/chapter-42/walkthrough-bq-partial-publication.png)

*Figure 42.4: A multi-file batch can be published only in part. Editable source: [Excalidraw](../assets/diagrams/chapter-42/walkthrough-bq-partial-publication.excalidraw).*

## MongoDB_Fabric_Mirroring

| Item | Detail |
| --- | --- |
| What it is | [MongoDB's partner publisher](https://github.com/mongodb-partners/MongoDB_Fabric_Mirroring): an initial scan, then a change-stream listener writing typed Parquet. MongoDB is on Microsoft's Open Mirroring partner list |
| Source systems | MongoDB deployments that support change streams, such as MongoDB Atlas |
| Change detection | [Initial scan](https://github.com/mongodb-partners/MongoDB_Fabric_Mirroring/blob/033d9d11bde1f1b482edf05f7c1fa39f5c4ba6e0/init_sync.py) paged by `_id`, then [change streams](https://github.com/mongodb-partners/MongoDB_Fabric_Mirroring/blob/033d9d11bde1f1b482edf05f7c1fa39f5c4ba6e0/listening.py) with resume tokens |
| Language and runtime | A Python application you host; the README covers App Service, a virtual machine or Terraform |
| Licence and authorship | [Apache-2.0](https://github.com/mongodb-partners/MongoDB_Fabric_Mirroring/blob/033d9d11bde1f1b482edf05f7c1fa39f5c4ba6e0/LICENSE.txt), from the mongodb-partners organisation |
| Status and maintenance | Release notes for each version. Version reviewed: `033d9d1` (release 1.4.4) |

**How to run it**

1. Follow the repository's configuration and deployment instructions for your chosen version. Its README gives the service principal the workspace Admin role: test whether **Read and write** on the item is enough. The landing-zone URL may need a trailing `/`.
2. Supply the MongoDB connection, database and collections, landing-zone URL, Microsoft Entra application credentials, and batch and time thresholds.
3. Start with one small collection with stable `_id` values and representative BSON types, and size the host for the initial scan.

**Notes**

- **Keep the state files.** Scan position, cluster time, file counter and schema state live in underscore-prefixed files that Fabric ignores; they are recovery assets.
- **Scan and stream can overlap.** The scan is not a pinned snapshot, and stream inserts use marker `0`, so a document written during the scan can arrive twice. Use upserts where they overlap.
- **Mapping gaps.** Replacement documents may not be mapped, failed type conversions in the [schema utilities](https://github.com/mongodb-partners/MongoDB_Fabric_Mirroring/blob/033d9d11bde1f1b482edf05f7c1fa39f5c4ba6e0/schema_utils.py) can become nulls, and the listener puts `__rowMarker__` first.
- **HTTP failures can pass the checkpoint.** The [publication helper](https://github.com/mongodb-partners/MongoDB_Fabric_Mirroring/blob/033d9d11bde1f1b482edf05f7c1fa39f5c4ba6e0/push_file_to_lz.py) does not check response status before the resume token is saved. Fix: raise on any failure. Clearing a token after history loss does not recover events, so plan a resnapshot.
- Test overlap, replacement events, HTTP 403, 429 and 500, and a crash between rename and checkpoint; compare identities and values, not counts.

## mirror_postgres

> **Warning:** Startup recreates the Debezium connector and resets the target folders. Use a mirrored database you can throw away.

| Item | Detail |
| --- | --- |
| What it is | [mirror_postgres](https://github.com/DaSenf1860/mirror_postgres), a Docker-based demonstration: PostgreSQL logical replication, Debezium (`pgoutput`), Kafka, a Python transformation, Parquet in OneLake |
| Source systems | PostgreSQL with logical replication (`wal_level=logical`) |
| Change detection | Log-based through Debezium, including deletes; the connector uses `snapshot.mode=always` |
| Language and runtime | Python, with Docker Compose for PostgreSQL, Kafka and Debezium |
| Licence and authorship | [MIT](https://github.com/DaSenf1860/mirror_postgres/blob/b8ffc51513993386a17c3d3b5af0afe038ff4747/LICENSE); GitHub user DaSenf1860 |
| Status and maintenance | Demonstration. Version reviewed: `b8ffc51` |

**How to run it**

1. Prepare PostgreSQL, Kafka and the Debezium connector from the repository's Docker and configuration files, with logical replication and the connector's source permissions.
2. Set the source tables, workspace and mirrored database IDs, and service principal credentials; the README asks for the workspace Contributor role.
3. Read [mirrorpostgres.py](https://github.com/DaSenf1860/mirror_postgres/blob/b8ffc51513993386a17c3d3b5af0afe038ff4747/mirrorpostgres.py) before you start it.

For Azure Database for PostgreSQL flexible server, compare with [native mirroring](../part-2-sources/19%20-%20Azure%20Database%20for%20PostgreSQL.md) first.

**Notes**

- **Every start is a reseed:** a new consumer group, a recreated connector and reset folders. Fix: separate initialisation from resume.
- **Fixed key and timestamp ties.** The [transformation module](https://github.com/DaSenf1860/mirror_postgres/blob/b8ffc51513993386a17c3d3b5af0afe038ff4747/mirroring_postgres_utils.py) assumes the key is `id`, and keeps the event with the highest `ts_ms` per key, which millisecond ties can get wrong; keep Kafka's order instead.
- **Offsets and files.** [Kafka auto-commit](https://github.com/DaSenf1860/mirror_postgres/blob/b8ffc51513993386a17c3d3b5af0afe038ff4747/list_kafka_messages.py) moves offsets before publication, and the [OneLake writer](https://github.com/DaSenf1860/mirror_postgres/blob/b8ffc51513993386a17c3d3b5af0afe038ff4747/mirroring_utils.py) overwrites final paths. Fix: commit only a published prefix, and publish through a temporary name.
- Test rapid changes to one key and a OneLake outage after Kafka consumption. Other Debezium sources need their own tests.

## impulse_sync

| Item | Detail |
| --- | --- |
| What it is | [impulse_sync](https://github.com/srutz/impulse_sync), an `impulse-sync` command-line tool that runs a PostgreSQL query, writes local Parquet, uploads it to OneLake and saves a local progress marker |
| Source systems | PostgreSQL |
| Change detection | Query polling in full, timestamp or increasing-key mode; no write-ahead log decoding |
| Language and runtime | Node.js and TypeScript |
| Licence and authorship | [MIT](https://github.com/srutz/impulse_sync/blob/b5921324d7367c5d2c21c62dfefdce1ba112b417/LICENSE); GitHub user srutz |
| Status and maintenance | Package version 1.0.0. Version reviewed: `b592132` |

| Mode | What it reads | What it misses |
| --- | --- | --- |
| Full | All current query results on each run | Rows removed at the source stay in Fabric, because the [run code](https://github.com/srutz/impulse_sync/blob/b5921324d7367c5d2c21c62dfefdce1ba112b417/src/sync/run.ts) sends upserts |
| Timestamp | Rows after the saved timestamp | Ties, back-dated values, late commits and hard deletes |
| Increasing key | Rows after the saved key | Changes to older keys, and keys committed after the watermark moved |

**How to run it**

1. Follow the README's install and build steps, and check [package.json](https://github.com/srutz/impulse_sync/blob/b5921324d7367c5d2c21c62dfefdce1ba112b417/package.json) for the supported commands.
2. Configure the source query, tables, key and watermark columns, and Fabric credentials, against a new test destination.
3. Choose stable, non-null keys and fixed column types (the schema comes from the first row), and keep the output and marker files on durable storage.

**Notes**

- **Weak recovery.** It saves progress after upload but cannot reconcile an unknown outcome, [publishes](https://github.com/srutz/impulse_sync/blob/b5921324d7367c5d2c21c62dfefdce1ba112b417/src/azure/fabric.ts) straight to the final path, and treats missing [sync markers](https://github.com/srutz/impulse_sync/blob/b5921324d7367c5d2c21c62dfefdce1ba112b417/src/sync/syncmarkers.ts) as a fresh start. Fix: atomic publication, and fail loudly on lost state.
- **Avoid `singleFileMode` for repeated updates:** it reuses a file name, and Fabric does not reprocess an overwritten file.
- Test an update to an old key, a delete, two rows with one timestamp and a late commit. If you need every committed change, use a change stream such as [mirror_postgres](#mirror_postgres), or native mirroring.

## fabric-mirroring-synapse

This is my project. An Azure Synapse dedicated SQL pool has no native mirroring or change data capture, so it builds one.

| Item | Detail |
| --- | --- |
| What it is | [fabric-mirroring-synapse](https://github.com/MarkPryceMaherMSFT/fabric-mirroring-synapse): T-SQL procedures snapshot and diff tables on the pool, CETAS writes Parquet to ADLS Gen2 staging, and PowerShell copies files to the landing zone |
| Source systems | Azure Synapse Analytics dedicated SQL pool |
| Change detection | FULL: diff against a versioned shadow copy with `EXCEPT`. HIGHWATERMARK: rows beyond a saved watermark. Keyless: set-based inserts only |
| Language and runtime | T-SQL, PowerShell 7 (recommended), Azure CLI and `sqlcmd`; an optional C# WPF desktop app |
| Licence and authorship | My project; customers may use it. No LICENSE file yet; see [Choosing a Solution](43%20-%20Choosing%20a%20Solution.md) |
| Status and maintenance | Version reviewed: [`f9ce29f`](https://github.com/MarkPryceMaherMSFT/fabric-mirroring-synapse/tree/f9ce29f0e473a49e40dfc85c9eb2c349513b2386). Destinations: a mirrored database (Open Mirroring) or a Fabric Warehouse (`COPY INTO` and DML, not mirroring) |

| Mode | Use it for | Limitation |
| --- | --- | --- |
| FULL with a stable key | Inserts, updates and deletes between runs | Intermediate states between runs are not captured, and each diff scans the source and shadow on the pool |
| HIGHWATERMARK | Append-only data with an increasing column | No update or delete detection; late commits and ties need care |
| Keyless | Set-based ingestion only | No updates or deletes; identical rows collapse into one |

**How to run it**

Work in a local clone, with the [headless guide](https://github.com/MarkPryceMaherMSFT/fabric-mirroring-synapse/blob/f9ce29f0e473a49e40dfc85c9eb2c349513b2386/docs/HEADLESS.md) and the [configuration template](https://github.com/MarkPryceMaherMSFT/fabric-mirroring-synapse/blob/f9ce29f0e473a49e40dfc85c9eb2c349513b2386/config/mirroring.config.template.json):

```powershell
Copy-Item .\config\mirroring.config.template.json .\config\mirroring.config.json
```

Fill in the source SQL and ADLS staging settings, set `destination.type` to `MirroredDatabase`, and add the landing-zone URL and credentials; turn on destination sync after a source-only run works. Start in Copy mode: Shortcut mode works only when the ADLS account and the workspace share a tenant. The optional protection script uses Windows DPAPI, which ties the file to one account on one machine, so the scheduled-task identity must protect its own copy. Review the deployment SQL before running it against an existing pool.

```powershell
.\ps\Protect-MirrorConfigSecrets.ps1 -ConfigPath .\config\mirroring.config.json
.\deploy.ps1 -ConfigPath .\config\mirroring.config.json
```

Register one keyed table (your own schema and table), then read its `ControlID` from the list:

```powershell
.\ps\Manage-Mirroring.ps1 -Action AddTable `
    -SchemaName dbo -TableName Customer -KeyColumn CustomerId
.\ps\Manage-Mirroring.ps1 -Action ListTables
```

Run only that table. `8` is an example `ControlID`; a `Run` without one processes every due table, and `-SkipSync` stops before anything reaches Fabric:

```powershell
.\ps\Manage-Mirroring.ps1 -Action Run -ControlID 8 -SkipSync
.\ps\Manage-Mirroring.ps1 -Action Run -ControlID 8
.\ps\Manage-Mirroring.ps1 -Action FabricStatus
```

**Notes**

- **Row markers.** Non-delete rows get `4`, deletes `2`, and a soft delete `4` with `__softDelete__ = 1`; the marker is last. The [watermark procedure](https://github.com/MarkPryceMaherMSFT/fabric-mirroring-synapse/blob/f9ce29f0e473a49e40dfc85c9eb2c349513b2386/sql/14_ReplicateWatermark_Procedure.sql) emits `4`, although one README paragraph still says `0`.
- **Change metadata is optional.** A keyed FULL comparison can retain deleted rows with `__softDelete__` and stamp `__changeDateTime__` when a change is extracted. The stamp is not the transaction's commit time, and the diff cannot reconstruct intermediate updates. Enable the options before creating the destination schema, and decide whether readers should filter deleted rows. The Warehouse route applies the staged changes with `COPY INTO` and DML; its progress and verification are separate from Open Mirroring.
- **Ordering and extraction.** Upserts do not stop an old batch restoring stale values, and the initial load, shadow baseline and each shadow refresh are separate queries; test changes between them.
- **Publication is not atomic yet.** The [PowerShell module](https://github.com/MarkPryceMaherMSFT/fabric-mirroring-synapse/blob/f9ce29f0e473a49e40dfc85c9eb2c349513b2386/ps/MirroringLib.psm1) writes final paths with `Send-OneLakeFileBytes` under `LastUpdateTimeFileDetection`, and `LastSyncedUtc` is a file watermark, not proof that Fabric applied anything. Fix: a durable manifest of staged files, advanced only after confirmed publication.
- **Schema changes rebuild too quickly.** The tool deletes and re-snapshots a table in one run; the procedure in [The Landing-Zone Contract](38%20-%20The%20Landing-Zone%20Contract.md) waits for the table to disappear and reappear. `ResetTable` is destructive, not a retry.
- **Check Fabric, not the control table.** `FabricStatus` reads Fabric's status APIs and counts rows in the SQL analytics endpoint.
- **Testing.** The README records live tests, mostly for the Warehouse destination, while the module header says the OneLake REST helpers are not field-tested.
- Budget for dedicated pool compute, ADLS storage and Fabric. See the [README](https://github.com/MarkPryceMaherMSFT/fabric-mirroring-synapse#readme) and the [desktop app quick start](https://github.com/MarkPryceMaherMSFT/fabric-mirroring-synapse/blob/master/QUICKSTART.md).

## Fabric-OpenMirroring-for-files

| Item | Detail |
| --- | --- |
| What it is | [Fabric-OpenMirroring-for-files](https://github.com/nikunj11itdhm/Fabric-OpenMirroring-for-files), a Streamlit app: upload a workbook, archive it in a Lakehouse, publish each worksheet as Parquet |
| Source systems | Excel workbooks uploaded by hand; the workbook name becomes the schema and each worksheet a table |
| Change detection | None: each upload republishes current rows with positional `__rowid__` values |
| Language and runtime | Python and Streamlit |
| Licence and authorship | [MIT](https://github.com/nikunj11itdhm/Fabric-OpenMirroring-for-files/blob/1ce00cc401fde89404d981b620179184bbb9de55/LICENSE); GitHub user nikunj11itdhm. Its helper carries Microsoft attribution, so it is not a separate SDK |
| Status and maintenance | One commit. Version reviewed: `1ce00cc` |

**How to run it**

1. Follow the [README](https://github.com/nikunj11itdhm/Fabric-OpenMirroring-for-files/blob/1ce00cc401fde89404d981b620179184bbb9de55/README.md), run the app on an approved host, and configure the archive Lakehouse and the mirrored database as two different resources.

**Notes**

- In the [application](https://github.com/nikunj11itdhm/Fabric-OpenMirroring-for-files/blob/1ce00cc401fde89404d981b620179184bbb9de55/app.py), clean mode drops and recreates the table, and other uploads send no deletes, so reordered or shortened workbooks need business keys and reconciliation. The [publishing helper](https://github.com/nikunj11itdhm/Fabric-OpenMirroring-for-files/blob/1ce00cc401fde89404d981b620179184bbb9de55/openmirroring_operations.py) uses a temporary name and checks the rename, but keeps no durable batch assignment.

## OpenMirroringFaker

| Item | Detail |
| --- | --- |
| What it is | [OpenMirroringFaker](https://github.com/lmoloney/OpenMirroringFaker), a test tool with an `omf` command line that turns YAML scenarios into inserts, updates and deletes in typed Parquet |
| Source systems | None: synthetic data |
| Change detection | Not applicable: it generates changes on configured keys |
| Language and runtime | Python |
| Licence and authorship | [MIT](https://github.com/lmoloney/OpenMirroringFaker/blob/main/LICENSE); GitHub user lmoloney |
| Status and maintenance | Early (two commits), with a dry-run mode. Version reviewed: `main` |

**How to run it**

1. Point it at an isolated mirrored database and use a repeatable seed.

**Notes**

- The [generator](https://github.com/lmoloney/OpenMirroringFaker/blob/main/src/open_mirroring_faker/data_generator.py) keeps rows and counters in memory, so a restart starts a new history. It writes GUID file names with timestamp-based detection, so test ordering. Record expected final rows yourself, not from the tool's logs.

## Shape

| Item | Detail |
| --- | --- |
| What it is | [Shape](https://github.com/sqllocks/shape), a data tool whose `fabric-mirror` sink publishes Arrow batches to a landing zone; its README also covers profiling, data contracts and drift |
| Source systems | Whatever the calling code supplies as Arrow batches |
| Change detection | None: the caller supplies the changes |
| Language and runtime | Python |
| Licence and authorship | [MIT](https://github.com/sqllocks/shape/blob/d09731e59b630fac11b7127c812c47ccca8ab64f/LICENSE); GitHub account sqllocks |
| Status and maintenance | Early access. Version reviewed: 0.9.1 (`d09731e`); newer releases are on PyPI |

**How to run it**

1. Read the [usage guide](https://github.com/sqllocks/shape/blob/d09731e59b630fac11b7127c812c47ccca8ab64f/docs/FABRIC_MIRROR.md) for sink options and Azure dependencies.

**Notes**

- The [sink](https://github.com/sqllocks/shape/blob/d09731e59b630fac11b7127c812c47ccca8ab64f/src/shape/builtins/sinks/fabric_mirror.py) supports Parquet and CSV, validates markers, puts the marker last and requires keys for non-insert operations. Its [contract tests](https://github.com/sqllocks/shape/blob/d09731e59b630fac11b7127c812c47ccca8ab64f/tests/io/test_fabric_mirror.py) are good examples, but they mock the file system, so test against OneLake that `fs.mv` is an atomic rename. The caller still owns the source starting point, checkpoints, delete capture and recovery.

## fabric-open-mirroring-benchmark

| Item | Detail |
| --- | --- |
| What it is | [fabric-open-mirroring-benchmark](https://github.com/mdrakiburrahman/fabric-open-mirroring-benchmark), a harness that generates data with DuckDB, publishes it and measures publication and query visibility |
| Source systems | None: generated data |
| Change detection | Not applicable |
| Language and runtime | Python |
| Licence and authorship | [MIT](https://github.com/mdrakiburrahman/fabric-open-mirroring-benchmark/blob/main/LICENSE); GitHub user mdrakiburrahman. Its publishing helper derives from the Toolbox SDK |
| Status and maintenance | Test harness. Version reviewed: `main` |

**How to run it**

1. Follow the [Python instructions](https://github.com/mdrakiburrahman/fabric-open-mirroring-benchmark/blob/main/projects/python/README.md), on capacity and sources approved for load testing.

**Notes**

- The README's item definition uses `compactionFrequency` and partition options that are not in Microsoft's item definition reference; leave them out unless Microsoft adds them. Keep four measures apart: generated rows, uploaded files and bytes, applied Delta changes and rows visible in SQL. A throughput figure means nothing without its workload, configuration and method, and says nothing about recovery.

## A reusable lab

Whichever project you choose, start with stable keys, known initial rows and a declared schema. Apply an update, an insert and a delete; interrupt publication and rerun the same assigned batch; then try an empty input, a key change, a new column and several changes to one key. Compare values after Fabric applies the files, not straight after upload. [Choosing a Solution](43%20-%20Choosing%20a%20Solution.md) turns this into full acceptance exercises.

## Further reading

- [Fabric Toolbox Open Mirroring samples](https://github.com/microsoft/fabric-toolbox/tree/main/samples/open-mirroring)
- [Open Mirroring best practices](https://learn.microsoft.com/fabric/mirroring/open-mirroring-best-practices)
- [Open Mirroring landing zone requirements and formats](https://learn.microsoft.com/fabric/mirroring/open-mirroring-landing-zone-format)
- [Open Mirroring partner ecosystem](https://learn.microsoft.com/fabric/mirroring/open-mirroring-partners-ecosystem)
- [Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md)
- [Choosing a Solution](43%20-%20Choosing%20a%20Solution.md)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 41: Troubleshooting Open Mirroring](41%20-%20Troubleshooting%20Open%20Mirroring.md) | **Next:** [Chapter 43: Choosing a Solution](43%20-%20Choosing%20a%20Solution.md)
