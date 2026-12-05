# Appendix A: Supported Sources, Which Chapter, and Glossary

> **Purpose:** Check each source's mirroring type and status, find the chapter you need, and look up the terms this book uses.

This appendix holds the book's one list of source status. Each source chapter repeats its own row once, in its At a glance table.

## Supported sources

**Last verified:** 27 November 2026.

| Source | Mirroring type | Status | How data reaches Fabric | Chapter |
| --- | --- | --- | --- | --- |
| Azure Cosmos DB (NoSQL API) | Database mirroring | GA | Initial copy from the continuous backup, then incremental changes | [Azure Cosmos DB and Cosmos DB in Fabric](../part-2-sources/24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md) |
| Azure Database for MySQL flexible server | Database mirroring | Preview | The server captures binlog changes and publishes Parquet files to OneLake | [Azure Database for MySQL](../part-2-sources/20%20-%20Azure%20Database%20for%20MySQL.md) |
| Azure Database for PostgreSQL flexible server | Database mirroring | GA | The server captures WAL changes and publishes Parquet files to OneLake | [Azure Database for PostgreSQL](../part-2-sources/19%20-%20Azure%20Database%20for%20PostgreSQL.md) |
| Azure SQL Database | Database mirroring | GA | Change feed: the database publishes its changes to OneLake | [Azure SQL Database](../part-2-sources/13%20-%20Azure%20SQL%20Database.md) |
| Azure SQL Managed Instance | Database mirroring | GA | Change feed, or CDC through a gateway on the SQL Server 2022 update policy (note 3) | [Azure SQL Managed Instance](../part-2-sources/14%20-%20Azure%20SQL%20Managed%20Instance.md) |
| Google BigQuery | Database mirroring | GA | Initial export through Google Cloud Storage, then polling with `CHANGES` | [Google BigQuery](../part-2-sources/23%20-%20Google%20BigQuery.md) |
| Oracle | Database mirroring | GA | LogMiner reads the archive logs; the Oracle Mirror Publisher runs on an on-premises data gateway | [Oracle](../part-2-sources/18%20-%20Oracle.md) |
| SAP via SAP Datasphere | Database mirroring | GA | A Datasphere replication flow writes to ADLS Gen2; Fabric mirrors from there | [SAP via SAP Datasphere](../part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md) |
| SharePoint List | Database mirroring (+ document-library shortcuts) | GA | List rows replicate to Delta tables; document libraries appear as shortcuts | [SharePoint List](../part-2-sources/32%20-%20SharePoint%20List.md) |
| Snowflake | Database mirroring (+ Iceberg shortcuts) | GA | Fabric polls Snowflake streams; supported Iceberg tables appear as shortcuts | [Snowflake](../part-2-sources/22%20-%20Snowflake.md) |
| SQL Server 2016–2022 | Database mirroring | GA | CDC, read through an on-premises or VNet data gateway | [SQL Server 2016–2022](../part-2-sources/15%20-%20SQL%20Server%202016%E2%80%932022.md) |
| SQL Server 2025 | Database mirroring | GA | Change feed, with Azure Arc providing the publishing identity | [SQL Server 2025](../part-2-sources/16%20-%20SQL%20Server%202025.md) |
| Cosmos DB in Microsoft Fabric | Database mirroring (automatic) | GA (since November 2025) | Every database is mirrored to OneLake automatically, with no setup | [Azure Cosmos DB and Cosmos DB in Fabric](../part-2-sources/24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md) |
| Fabric HorizonDB | Database mirroring (automatic) | Preview (announced at Ignite 2026) | Eligible tables are mirrored automatically (note 5) | [Fabric HorizonDB](../part-2-sources/21%20-%20Fabric%20HorizonDB.md) |
| SQL database in Fabric | Database mirroring (automatic) | GA | Built in: all supported tables by default, or the tables you pick with **Configure Replication** | [SQL Database in Fabric](../part-2-sources/17%20-%20SQL%20Database%20in%20Fabric.md) |
| Azure Databricks Unity Catalog | Metadata mirroring | GA | Fabric syncs Unity Catalog metadata and creates shortcuts to the table files | [Azure Databricks Unity Catalog](../part-2-sources/26%20-%20Azure%20Databricks%20Unity%20Catalog.md) |
| AWS Glue | Metadata mirroring (catalog federation) | GA announced (November 2026); setup guides still labelled Preview | Glue Iceberg REST catalog, with shortcuts to Amazon S3 | [AWS Glue](../part-2-sources/28%20-%20AWS%20Glue.md) |
| Azure Monitor | Metadata mirroring (catalog federation) | GA announced (November 2026); setup guides still labelled Preview | Shortcuts to Log Analytics data stored as Delta Parquet; nothing is replicated | [Azure Monitor](../part-2-sources/30%20-%20Azure%20Monitor.md) |
| CONNECT by AVEVA | Metadata mirroring (catalog federation) | GA announced (November 2026); no released setup guide identified | Catalog federation; no setup guide yet | [Catalog Federation: Mirroring Metadata, Not Data](../part-2-sources/25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) |
| Dremio | Metadata mirroring (catalog federation) | GA announced (November 2026); setup guides still labelled Preview | Dremio Iceberg REST catalog (credential vending or personal access token), with shortcuts to the table storage | [Dremio](../part-2-sources/27%20-%20Dremio.md) |
| Google Lakehouse Runtime Catalog | Metadata mirroring (catalog federation) | GA announced (November 2026); setup guides still labelled Preview | Iceberg REST catalog through Workload Identity Federation, with shortcuts to Google Cloud Storage | [Google Lakehouse Runtime Catalog](../part-2-sources/29%20-%20Google%20Lakehouse%20Runtime%20Catalog.md) |
| Open Mirroring | Open mirroring | GA | Your publisher writes change files to the landing zone; Fabric merges them into Delta tables | [What Open Mirroring Is and When to Use It](../part-3-open-mirroring/35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md) |
| Dynamics 365 Business Central | Application-managed Open Mirroring publisher | Preview (production-ready preview) | Business Central exports the tables you select to an open mirrored database (note 4) | [Dynamics 365 Business Central](../part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md) |
| Dataverse Link to Fabric | Application-managed (shortcuts to a Dataverse-managed replica) | GA; low-latency sync rolling out (existing links move with Migrate now) | Dataverse keeps a Delta replica; a Fabric lakehouse reads it through shortcuts (note 6) | [Dataverse Link to Fabric](../part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md) |
| SAP Business Data Cloud Connect for Microsoft Fabric | Announced data-product sharing | Not yet available (SAP now plans GA for end of Q1 2027) | Not available yet (note 6) | [SAP via SAP Datasphere](../part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md) |

Notes:

1. **Status labels.** GA means generally available; Preview features can change and may carry extra limits. For catalog federation, Microsoft announced GA at Ignite 2026 while the Microsoft Learn setup guides still say Preview. Plan for GA, but treat the limits in each setup guide as current until the guide changes. A GA source can still have options in preview; each chapter says which. No row is a latency guarantee.
1. **Where the data lives.** Database mirroring and Open Mirroring keep a Delta replica in OneLake. Fabric includes 1 TB of mirrored storage free for each purchased capacity unit (CU): an F2 includes 2 TB and an F4 includes 4 TB. Metadata mirroring leaves the data in the source's storage and creates shortcuts, so no mirrored-storage allowance applies. See [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md).
1. **Azure SQL Managed Instance.** On the always-up-to-date or SQL Server 2025 update policy, mirroring uses the change feed. On the SQL Server 2022 update policy, follow [SQL Server 2016–2022](../part-2-sources/15%20-%20SQL%20Server%202016%E2%80%932022.md): mirroring uses CDC and always needs a gateway.
1. **Business Central** is not in Fabric's list of mirroring sources. You create an open mirrored database in Fabric, and Business Central publishes to it. The Business Central feature is in preview even though Open Mirroring itself is GA.
1. **Fabric HorizonDB** mirrors eligible tables when Federated Analytics is enabled. It is in Public Preview, unlike the separate Azure HorizonDB service's GA release; do not apply one's documentation to the other.
1. **Dataverse Link and SAP Business Data Cloud Connect** sit outside Microsoft's three mirroring types. Do not assume they share a mirrored database's APIs, monitoring, storage allowance or permissions. The Dataverse replica uses Dataverse database capacity, not the mirrored-storage allowance.

## Which chapter do I need?

Start with your source:

- **A SQL Server-family database** (Azure SQL Database, Azure SQL Managed Instance, SQL Server 2016–2022, SQL Server 2025 or SQL database in Fabric): read [The SQL Server Family: Shared Setup and Comparison](../part-2-sources/12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md) first. Its decision table sends you to the right source chapter.
- **Oracle, PostgreSQL, MySQL or HorizonDB:** [Oracle](../part-2-sources/18%20-%20Oracle.md), [Azure Database for PostgreSQL](../part-2-sources/19%20-%20Azure%20Database%20for%20PostgreSQL.md), [Azure Database for MySQL](../part-2-sources/20%20-%20Azure%20Database%20for%20MySQL.md) or [Fabric HorizonDB](../part-2-sources/21%20-%20Fabric%20HorizonDB.md).
- **Snowflake, BigQuery or Cosmos DB:** [Snowflake](../part-2-sources/22%20-%20Snowflake.md), [Google BigQuery](../part-2-sources/23%20-%20Google%20BigQuery.md) or [Azure Cosmos DB and Cosmos DB in Fabric](../part-2-sources/24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md).
- **A catalog** (Azure Databricks, Dremio, AWS Glue, Google Lakehouse Runtime Catalog or Azure Monitor): read [Catalog Federation: Mirroring Metadata, Not Data](../part-2-sources/25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md), then [Azure Databricks Unity Catalog](../part-2-sources/26%20-%20Azure%20Databricks%20Unity%20Catalog.md), [Dremio](../part-2-sources/27%20-%20Dremio.md), [AWS Glue](../part-2-sources/28%20-%20AWS%20Glue.md), [Google Lakehouse Runtime Catalog](../part-2-sources/29%20-%20Google%20Lakehouse%20Runtime%20Catalog.md) or [Azure Monitor](../part-2-sources/30%20-%20Azure%20Monitor.md).
- **A business application:** [SAP via SAP Datasphere](../part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md), [SharePoint List](../part-2-sources/32%20-%20SharePoint%20List.md), [Dataverse Link to Fabric](../part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md) or [Dynamics 365 Business Central](../part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md).
- **A source that is not listed:** read [What Open Mirroring Is and When to Use It](../part-3-open-mirroring/35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md), then [Choosing a Solution](../part-3-open-mirroring/43%20-%20Choosing%20a%20Solution.md) for open-source projects and partner products.

Then add the chapters for your task:

- **Understand the moving parts:** [Types of Mirroring in Fabric](../part-1-concepts/02%20-%20Types%20of%20Mirroring%20in%20Fabric.md), [How Data Moves: Push, Pull and Shortcuts](../part-1-concepts/03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md) and [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md).
- **Design the network:** the source chapter's Network section and [Appendix B: Data Gateway Reference](gateway-reference.md).
- **Control who can read what:** [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md).
- **Watch replication and set alerts:** [Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md).
- **Estimate the cost:** [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md).
- **Automate and deploy:** [Automating Mirroring with the REST API](../part-1-concepts/07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md) and [Deploying Mirrored Databases with CI/CD](../part-1-concepts/08%20-%20Deploying%20Mirrored%20Databases%20with%20CICD.md).
- **Query, report and feed other systems:** [Using Mirrored Data](../part-1-concepts/09%20-%20Using%20Mirrored%20Data.md) and [Extended Capabilities](../part-1-concepts/10%20-%20Extended%20Capabilities.md).
- **Build your own publisher:** [Quick Start: Your First Open Mirrored Table](../part-3-open-mirroring/37%20-%20Quick%20Start%20-%20Your%20First%20Open%20Mirrored%20Table.md), [The Landing-Zone Contract](../part-3-open-mirroring/38%20-%20The%20Landing-Zone%20Contract.md), [Building a Reliable Publisher](../part-3-open-mirroring/39%20-%20Building%20a%20Reliable%20Publisher.md) and [Troubleshooting Open Mirroring](../part-3-open-mirroring/41%20-%20Troubleshooting%20Open%20Mirroring.md).

## Glossary

### Terms

| Term | Meaning | Where it is explained |
| --- | --- | --- |
| Backoff | A connector checks less often during quiet periods, transient errors or throttling. It also applies to push sources, but source exceptions exist; it is not a status value. | [How Data Moves](../part-1-concepts/03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md) |
| Business Central mirroring | Business Central's built-in publisher. It exports the companies and tables you select to a Fabric open mirrored database. | [Dynamics 365 Business Central](../part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md) |
| Capacity unit (CU) | A unit of Fabric compute. Each provisioned Fabric CU includes 1 TB of eligible replica storage. F0 has no provisioned CUs or replica storage allowance. | [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md) |
| Catalog federation | Mirroring an external catalog: Fabric syncs its metadata and creates shortcuts, and the data stays in the source's storage. | [Catalog Federation](../part-2-sources/25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) |
| Change data capture (CDC) | A database feature that records inserts, updates and deletes in change tables. SQL Server 2016–2022 mirroring reads it. | [SQL Server 2016–2022](../part-2-sources/15%20-%20SQL%20Server%202016%E2%80%932022.md) |
| Change feed | The engine feature that Azure SQL Database, Azure SQL Managed Instance and SQL Server 2025 use to publish changes directly to OneLake. | [The SQL Server Family](../part-2-sources/12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md) |
| Continuous backup | The Azure Cosmos DB backup mode that mirroring requires. The initial copy reads the latest backup; backup retention sets the restore window, not the refresh frequency. | [Azure Cosmos DB and Cosmos DB in Fabric](../part-2-sources/24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md) |
| Database mirroring | Fabric copies a source's tables into Delta tables in OneLake and keeps them up to date. | [Types of Mirroring in Fabric](../part-1-concepts/02%20-%20Types%20of%20Mirroring%20in%20Fabric.md) |
| Dataverse Link to Fabric | The Power Apps feature that keeps a Delta replica of Dataverse tables and links it to a Fabric lakehouse with shortcuts. Also called Link to Fabric. | [Dataverse Link to Fabric](../part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md) |
| DefaultReader | A OneLake security role that gives data access to everyone with ReadAll on a mirrored database (Read on a mirrored catalog). Without it, ReadAll alone grants no data access. | [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md) |
| Delegated identity mode | The default SQL analytics endpoint mode. SQL authorises the reader, then reads OneLake as the item owner, so the reader's OneLake roles do not apply. | [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md) |
| Delta change data feed (CDF) | An extended capability that records row-level changes to mirrored tables. Readers must read it more often than the mirror's retention period. | [Extended Capabilities](../part-1-concepts/10%20-%20Extended%20Capabilities.md) |
| Delta table | The Delta Parquet table in OneLake that database mirroring and Open Mirroring write, and that readers query. | [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) |
| Direct Lake | A Power BI storage mode that reads Delta tables in OneLake on demand. Direct Lake on OneLake does not apply RLS defined on the SQL analytics endpoint; use OneLake security. | [Using Mirrored Data](../part-1-concepts/09%20-%20Using%20Mirrored%20Data.md) |
| Eventhouse | A Fabric item for event and log data, queried with KQL. Workspace monitoring writes its logs to one. | [Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md) |
| Extended capabilities | Optional, billed features on top of mirroring: Delta change data feed and mirrored views. | [Extended Capabilities](../part-1-concepts/10%20-%20Extended%20Capabilities.md) |
| Fabric Mirroring | The Fabric feature that keeps a copy of a source's data in OneLake, or links its catalog there. | [Introduction to Fabric Mirroring](../part-1-concepts/01%20-%20Introduction%20to%20Fabric%20Mirroring.md) |
| Iceberg | An open table format. Fabric reads Iceberg tables from federated catalogs by translating their metadata to Delta, without copying the data. | [Catalog Federation](../part-2-sources/25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) |
| Incremental replication | Applying inserts, updates and deletes after the initial snapshot. | [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) |
| Landing zone | The OneLake folder where change files arrive before the replicator processes them. In Open Mirroring, your publisher writes there. | [The Landing-Zone Contract](../part-3-open-mirroring/38%20-%20The%20Landing-Zone%20Contract.md) |
| Low-latency sync | Dataverse's engine that syncs tables to Delta without an intermediate CSV stage. Existing links move to it with **Migrate now**. The name is not a latency guarantee. | [Dataverse Link to Fabric](../part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md) |
| Managed identity (SAMI, UAMI) | An Azure identity a source uses to publish to OneLake without a stored secret: system-assigned (SAMI) or user-assigned (UAMI). | [The SQL Server Family](../part-2-sources/12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md) |
| `_metadata.json` | The per-table Open Mirroring file that names the key columns and any optional file settings. | [The Landing-Zone Contract](../part-3-open-mirroring/38%20-%20The%20Landing-Zone%20Contract.md) |
| Metadata mirroring | Microsoft's mirroring type for catalogs: Fabric syncs metadata and reads the data in place through shortcuts. Covers Azure Databricks and catalog federation. | [Types of Mirroring in Fabric](../part-1-concepts/02%20-%20Types%20of%20Mirroring%20in%20Fabric.md) |
| Metadata sync | Keeps the SQL analytics endpoint current. `sys.dm_db_external_tables_log_status` diagnoses endpoints using new metadata sync; Explorer Refresh is available with either implementation. | [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) |
| Mirrored catalog | The Fabric item that metadata mirroring creates. It holds shortcuts to the source's tables, not copies. | [Catalog Federation](../part-2-sources/25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) |
| Mirrored database | The Fabric item that holds a mirrored source's tables, its SQL analytics endpoint and its replication settings. | [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) |
| OneLake | Fabric's single data lake. Mirrored tables, shortcuts and landing zones all live there. | [Introduction to Fabric Mirroring](../part-1-concepts/01%20-%20Introduction%20to%20Fabric%20Mirroring.md) |
| OneLake security | Data-access roles defined on an item. They limit the tables, folders, rows and columns a user can read. Mirrored items support Read roles. | [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md) |
| On-premises data gateway | Windows software, on-premises or on a cloud VM, that lets Fabric reach private sources. Mirroring needs standard mode. | [Appendix B: Data Gateway Reference](gateway-reference.md) |
| Open Mirroring | The mirroring type in which your application, or a partner's, writes change files to a landing zone and Fabric merges them into Delta tables. | [What Open Mirroring Is and When to Use It](../part-3-open-mirroring/35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md) |
| Open mirrored database | The Fabric item for Open Mirroring. It has a landing zone and waits for an external publisher. | [Quick Start: Your First Open Mirrored Table](../part-3-open-mirroring/37%20-%20Quick%20Start%20-%20Your%20First%20Open%20Mirrored%20Table.md) |
| Publisher | Whatever writes change files to a landing zone: a source engine, an application such as Business Central, or your own code. | [Building a Reliable Publisher](../part-3-open-mirroring/39%20-%20Building%20a%20Reliable%20Publisher.md) |
| Replicator | The Fabric service that takes snapshots, applies changes, retries failures and updates the Delta tables. | [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) |
| Reseed | Copying a table or source again. External SQL mirrors and Snowflake reseed after stop/start; other source and native-control contracts can differ. Plan recovery from the source chapter. | [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) |
| Row marker | The `__rowMarker__` column in an Open Mirroring change file. It says whether each row is an insert, update, delete or upsert. | [The Landing-Zone Contract](../part-3-open-mirroring/38%20-%20The%20Landing-Zone%20Contract.md) |
| SAP Business Data Cloud Connect | SAP's announced integration for sharing data products with Fabric. It is not the SAP Datasphere replication route. | [SAP via SAP Datasphere](../part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md) |
| Security sync | The background process that turns OneLake roles into SQL analytics endpoint roles in user identity mode. It is separate from metadata sync. | [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md) |
| Shortcut | A OneLake pointer to data stored elsewhere. Reading through it does not copy the data. | [How Data Moves](../part-1-concepts/03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md) |
| Snapshot | The initial full copy of each mirrored table. | [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) |
| Source-managed replica | An analytical copy that the source platform keeps current, such as Dataverse's Delta tables. Fabric reads it through shortcuts. | [Types of Mirroring in Fabric](../part-1-concepts/02%20-%20Types%20of%20Mirroring%20in%20Fabric.md) |
| SQL analytics endpoint | The read-only T-SQL endpoint that Fabric creates for a mirrored database or a supported mirrored catalog. | [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) |
| User identity mode | A SQL analytics endpoint mode that passes the reader's identity to OneLake, so OneLake security roles apply. SQL still controls non-data objects. | [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md) |
| VNet data gateway | A Microsoft-managed gateway that runs in a delegated subnet of your Azure virtual network. There is nothing to install. | [Appendix B: Data Gateway Reference](gateway-reference.md) |
| Watermark | A timestamp, token or log position. Recovery checkpoints must cover the contiguous acknowledged source prefix; file publication alone does not prove changes were applied. | [Building a Reliable Publisher](../part-3-open-mirroring/39%20-%20Building%20a%20Reliable%20Publisher.md) |
| Workload Identity Federation | A Google Cloud feature that lets Microsoft Entra identities use Google Cloud without a stored service-account key. | [Google Lakehouse Runtime Catalog](../part-2-sources/29%20-%20Google%20Lakehouse%20Runtime%20Catalog.md) |
| Workspace identity | A Microsoft Entra identity that Fabric manages for a workspace. Some connections can use it instead of a user account or service principal. | [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md) |
| Workspace monitoring | Workspace-level logging to an Eventhouse, including the mirrored database operation logs. | [Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md) |

### Acronyms

| Acronym | Meaning |
| --- | --- |
| ADLS | Azure Data Lake Storage |
| CDC | Change data capture |
| CDF | Delta change data feed |
| CLS | Column-level security |
| CU | Capacity unit |
| GA | Generally available |
| KQL | Kusto Query Language |
| MD Sync | Metadata sync for the SQL analytics endpoint |
| NSP | Network security perimeter (Azure) |
| OAP | Outbound access protection (a Fabric workspace setting) |
| OCMT | Oracle Client for Microsoft Tools, used by the gateway for Oracle |
| PITR | Point-in-time restore |
| RLS | Row-level security |
| SAMI | System-assigned managed identity |
| UAMI | User-assigned managed identity |
| WAL | Write-ahead log (PostgreSQL) |

## Further reading

- [Mirroring in Microsoft Fabric: overview](https://learn.microsoft.com/fabric/mirroring/overview)
- [Open mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/open-mirroring)
- [Mirrored database REST API](https://learn.microsoft.com/fabric/mirroring/mirrored-database-rest-api)
- [Troubleshoot mirrored databases](https://learn.microsoft.com/fabric/mirroring/troubleshooting)
- [OneLake security access control model](https://learn.microsoft.com/fabric/onelake/security/data-access-control-model)
- [Open mirroring partner ecosystem](https://learn.microsoft.com/fabric/mirroring/open-mirroring-partners-ecosystem)
- [Microsoft Fabric release notes and new features](https://learn.microsoft.com/fabric/fundamentals/whats-new)
- [Fabric Toolbox open mirroring samples](https://github.com/microsoft/fabric-toolbox/tree/main/samples/open-mirroring)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 43: Choosing a Solution](../part-3-open-mirroring/43%20-%20Choosing%20a%20Solution.md) | **Next:** [Appendix B: Data Gateway Reference](gateway-reference.md)
