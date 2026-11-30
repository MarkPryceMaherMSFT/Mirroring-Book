# Chapter 43: Choosing a Solution

> **Part 3: Open Mirroring**
>
> **Purpose:** Choose between a native connector, a partner product, an open-source project and your own publisher, then prove the choice with acceptance exercises.

**Part index:** [Chapters in Part 3](readme.md)

Use this chapter to pick a starting point, not a certified product. Every project here is public, so you can read its code, and its licence says whether you may reuse it. Neither says whether anyone supports it or whether it recovers from failures; the acceptance exercises test that.

## Decide in four questions

| Question | Answer | What to do |
| --- | --- | --- |
| Does Fabric mirror the source natively? | Yes | Start with the native connector; see [Appendix A: Supported Sources, Which Chapter, and Glossary](../appendix/source-matrix.md). |
| Do you need every update and hard delete? | Yes | Use retained log-based capture or an equivalent complete change stream. A snapshot diff captures net changes, not intermediate updates or a row inserted and deleted between reads. |
| | Current state is enough | A tested snapshot diff or polling design can fit. |
| | The data is append-only | A watermark extractor fits. |
| Where will the publisher run? | A Fabric notebook | It uses Spark in your capacity. |
| | Your own host or containers | You run the host, its state storage and upgrades. |
| | A Kafka pipeline | You also run Kafka, its connectors and retention. |
| Who will operate it? | A vendor | Choose a [partner product](#commercial-and-partner-options). |
| | Your team | Start from a project or your own build, and budget for hardening. |

Then test the exact version against your failure cases. A small, clear demonstration can be a better start than a larger project whose state model you cannot explain, but neither belongs in production until it passes the [acceptance exercises](#acceptance-exercises). Some applications publish for you, as [Dynamics 365 Business Central](../part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md) does.

## Project directory

Profiles are in [Open-Source Project Profiles](42%20-%20Open-Source%20Project%20Profiles.md); the SDK is in [Tools, SDK and APIs](40%20-%20Tools%2C%20SDK%20and%20APIs.md).

### What each project covers

| Source or need | Project | Capture method |
| --- | --- | --- |
| Your own publisher | [Open Mirroring Python SDK](https://github.com/microsoft/fabric-toolbox/tree/main/tools/OpenMirroringPythonSDK) | OneLake table and file helper; no capture |
| SQL Server (2008–2022, as the sample states); Excel, CSV, Access, SharePoint Lists | [GenericMirroring](https://github.com/microsoft/fabric-toolbox/tree/main/samples/open-mirroring/GenericMirroring) | Change Tracking polling; current-state reads for the [other adapters](https://github.com/microsoft/fabric-toolbox/tree/main/samples/open-mirroring/GenericMirroring/sources) |
| Excel, SharePoint, MySQL, Snowflake | [Toolbox notebooks](https://github.com/microsoft/fabric-toolbox/tree/main/samples/open-mirroring) | Workbook and list snapshots; [MySQL](https://github.com/microsoft/fabric-toolbox/tree/main/samples/open-mirroring/mysql%20Mirroring) triggers; [Snowflake](https://github.com/microsoft/fabric-toolbox/tree/main/samples/open-mirroring/Snowflake%20Mirroring) streams |
| MariaDB | [MariaDBMirroring](https://github.com/microsoft/fabric-toolbox/tree/main/samples/open-mirroring/MariaDBMirroring) | Binlog, MaxScale and Kafka |
| BigQuery | [FabricBQSync](https://github.com/microsoft/FabricBQSync) | Spark extraction: `CHANGES`, `APPENDS` or a watermark |
| MongoDB | [MongoDB_Fabric_Mirroring](https://github.com/mongodb-partners/MongoDB_Fabric_Mirroring) | Initial scan and change streams |
| PostgreSQL, log-based | [mirror_postgres](https://github.com/DaSenf1860/mirror_postgres) | Debezium and Kafka |
| PostgreSQL, polling | [impulse_sync](https://github.com/srutz/impulse_sync) | Full, timestamp or increasing-key queries |
| Synapse dedicated SQL pool | [fabric-mirroring-synapse](https://github.com/MarkPryceMaherMSFT/fabric-mirroring-synapse) (my project) | Snapshot diff or append-only watermark |
| Excel, interactive | [Fabric-OpenMirroring-for-files](https://github.com/nikunj11itdhm/Fabric-OpenMirroring-for-files) | Streamlit upload to Parquet |
| Testing | [OpenMirroringFaker](https://github.com/lmoloney/OpenMirroringFaker), [Shape](https://github.com/sqllocks/shape), [benchmark](https://github.com/mdrakiburrahman/fabric-open-mirroring-benchmark) | Synthetic changes, sink tests, benchmarks |

### Licence and maturity

| Project | Licence | Published by | Maturity signal |
| --- | --- | --- | --- |
| Open Mirroring Python SDK | MIT | Microsoft (Fabric Toolbox) | Sample, best-effort support |
| GenericMirroring | MIT; EPPlus (Excel) has commercial terms | Microsoft (Fabric Toolbox) | Proof of concept |
| Toolbox notebooks | MIT | Microsoft (Fabric Toolbox) | Proof of concept |
| MariaDBMirroring | MIT; MaxScale runtime under BSL 1.1 | Microsoft (Fabric Toolbox) | Proof of concept |
| FabricBQSync | MIT | Microsoft | Accelerator with tagged releases |
| MongoDB_Fabric_Mirroring | Apache-2.0 | mongodb-partners | Versioned releases with notes |
| mirror_postgres | MIT | DaSenf1860 | Demonstration |
| impulse_sync | MIT | srutz | Version 1.0.0 |
| fabric-mirroring-synapse | No LICENSE file yet | Me (MarkPryceMaherMSFT) | Live-tested mainly against Fabric Warehouse |
| Fabric-OpenMirroring-for-files | MIT | nikunj11itdhm | One commit |
| OpenMirroringFaker | MIT | lmoloney | Early (two commits) |
| Shape | MIT | sqllocks | Early access (0.9.x) |
| fabric-open-mirroring-benchmark | MIT | mdrakiburrahman | Test harness |

### How each project meets the contract

The rules most often missed, at the versions in the profiles:

| Project | Marker last | Temp name and rename | Never overwrites | Checkpoint after publish | Sends deletes | Detection |
| --- | --- | --- | --- | --- | --- | --- |
| GenericMirroring | Not always | No (direct path) | No | No | SQL Server only | Not stated |
| Toolbox notebooks | Not stated | Not stated | Not stated | No (MySQL, Snowflake) | MySQL, Snowflake | Not stated |
| MariaDBMirroring | Yes | Not stated | Partly | No | Yes | Sequential |
| FabricBQSync | No | Yes | Not stated | Partly | Depends on strategy | Sequential |
| MongoDB_Fabric_Mirroring | No | Partly | Not stated | No | Yes | Sequential |
| mirror_postgres | Yes | No | No | No | Yes | Not stated |
| impulse_sync | Not stated | No | No | Partly | No | Sequential |
| fabric-mirroring-synapse | Yes | No | Not stated | Partly | FULL mode only | Timestamp |
| Fabric-OpenMirroring-for-files | Not stated | Yes | Not stated | Not applicable | No | Not stated |

Each column is a rule from [Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md), which also explains the lessons behind them.

## Licences: what to check

| Resource | What to check before you adopt it |
| --- | --- |
| Open-source implementation | Publisher code with an open-source licence that covers it. Check recovery in the code, not just the README. |
| Source-available example | Readable code with no licence or a restrictive one. Do not assume you may modify or redistribute it. |
| Blog or walkthrough | An explanation, not maintainable code, unless it links to licensed code. |

Check the whole stack: GenericMirroring's Excel adapter uses EPPlus, and MariaDBMirroring runs on MaxScale, both under their own terms. A licensed repository can still be a sample, so pin the version, record its dependencies and run the acceptance exercises. No licence covers hosting, storage or maintenance costs.

### My Synapse project

fabric-mirroring-synapse is my project, and customers may use it. Its repository does not have a LICENSE file yet, so its reuse terms are not written down.

## Acceptance exercises

Run these against the version you plan to deploy.

| Exercise | Pass when | Expected result in Fabric |
| --- | --- | --- |
| Write during the initial scan | The result matches a defined snapshot point plus later changes | Keys and values in the SQL analytics endpoint match the source |
| Delete a row and change a key | The old key disappears; the new key is correct | A query for both keys returns only the new one |
| Make rapid changes to one key | The final value follows source order | The row matches the last committed source value |
| Fail the temporary upload | No incomplete final file appears | Only the underscore-prefixed file exists; no table error |
| Lose the response to a successful rename | The retry recognises the same assigned batch and bytes | One immutable final file; keys and values match, with no duplicate rows |
| Crash after publication, before the checkpoint | Recovery checks the same assigned file before advancing the contiguous source prefix | No duplicate rows, stale values, gaps or reused file numbers |
| Fail the second file of a batch | The first file stays; nothing is skipped | The table is not blocked; both files' rows arrive after the retry |
| Lose local state or source history | The publisher stops and reloads on purpose | An alert fires; after the rebuild, counts and values match |
| Change the schema or the key | Compatible changes apply; breaking ones follow a planned rebuild | A new column appears; a type change shows a table error until rebuilt |
| Start two publishers | Ownership prevents conflicting files | The second refuses to run; no file number is used twice |

Measure extraction cost, publication latency and query visibility apart. [Troubleshooting Open Mirroring](41%20-%20Troubleshooting%20Open%20Mirroring.md) explains why **Rows replicated** is not a row count and gives the duplicate-key query.

Also test a crash with buffered rows for several tables or partitions: a shared source acknowledgement must not pass any unpublished row. An empty folder, an expired processed file or missing local state must never silently reset the sequence to 1. Upserts can hide a duplicate replay in a row-count check, so compare final values after a newer batch as well.

## Other public projects

Licence notes describe the versions reviewed.

| Project | What it is | Note |
| --- | --- | --- |
| [Debezium-Fabric-Open-Mirror-Sink](https://github.com/enekazo/Debezium-Fabric-Open-Mirror-Sink) | Java sink for Debezium Server, with an Oracle source | No licence found; check how it acknowledges buffered events |
| [fabric-open-mirroring-sample](https://github.com/cmaneu/fabric-open-mirroring-sample) | .NET and SQLite example | Its README links an MIT licence, but no licence file was found |
| [session-open-mirroring](https://github.com/metxito/session-open-mirroring) | SQL Server CDC and control-table examples | No licence found |
| [debezium-fabric-mirror](https://github.com/lmoloney/debezium-fabric-mirror) | MIT bridge from Debezium through Event Hubs; Oracle first, SQL Server planned | A recovery case study: its [consumer](https://github.com/lmoloney/debezium-fabric-mirror/blob/main/src/open_mirroring_debezium/consumer.py) can advance a shared checkpoint when only some tables publish |
| [kafka-sink-ms-fabric](https://github.com/microsoft/kafka-sink-ms-fabric) | Kafka sink | Writes to Eventhouse (Kusto), not to an Open Mirroring landing zone |

Read unlicensed projects for ideas only, until a licence is added.

## Commercial and partner options

If you would rather buy than build, Microsoft's [Open Mirroring partner ecosystem](https://learn.microsoft.com/fabric/mirroring/open-mirroring-partners-ecosystem) lists products that publish to the landing zone. Confirm source coverage, pricing and support with the vendor, and still run the acceptance exercises.

| Focus | Partners (products) |
| --- | --- |
| SAP | AecorSoft (Data Integrator), ASAPIO (Integration Add-on), dab (dab Nexus), Simplement (Roundhouse), SNP (Glue), Theobald (Xtract Universal) |
| Databases and change data capture | CData (Sync), Informatica, Oracle GoldenGate 23ai, Qlik (Replicate), Quadrant Technologies (QMigrator), Stelo Data, Striim, Tessell |
| Applications and master data | Cloud Services (Salesforce), CluedIn, MongoDB (Atlas), Profisee |

Partner write-ups include Striim's [Mirroring SQL Server Database to Microsoft Fabric](https://www.striim.com/blog/mirroring-sql-server-database-microsoft-fabric/), [Qlik + Microsoft Fabric Open Mirroring](https://www.qlik.com/blog/qlik-microsoft-fabric-open-mirroring-the-fast-track-to-real-time-data), Theobald's [Microsoft Fabric & Open Mirroring: Efficient SAP Data Integration Without ODP](https://theobald-software.com/en/blog/microsoft-fabric-open-mirroring) and [Open Mirroring for SAP sources - dab and Simplement](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/open-mirroring-for-sap-sources---dab-and-simplement/5172935).

## Further reading

- [Open Mirroring partner ecosystem](https://learn.microsoft.com/fabric/mirroring/open-mirroring-partners-ecosystem)
- [Open Mirroring best practices](https://learn.microsoft.com/fabric/mirroring/open-mirroring-best-practices)
- [What Open Mirroring Is and When to Use It](35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md)
- [Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md)
- [Open-Source Project Profiles](42%20-%20Open-Source%20Project%20Profiles.md)
- [Appendix A: Supported Sources, Which Chapter, and Glossary](../appendix/source-matrix.md)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 42: Open-Source Project Profiles](42%20-%20Open-Source%20Project%20Profiles.md) | **Next:** [Appendix A: Supported Sources, Which Chapter, and Glossary](../appendix/source-matrix.md)
