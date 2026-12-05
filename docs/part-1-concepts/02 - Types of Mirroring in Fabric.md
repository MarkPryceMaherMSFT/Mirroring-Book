# Chapter 2: Types of Mirroring in Fabric

> **Part 1: Concepts and Architecture**
>
> **Purpose:** Explain the three mirroring types and the application-managed integrations, and show which one each source uses, so you plan setup and operations for the right pattern.

**Part index:** [Chapters in Part 1](readme.md)

Fabric groups mirroring into three types. The type tells you what Fabric creates, whether data is copied into OneLake, and who keeps it current.

* **Database mirroring** replicates data into OneLake. *(Moves data.)*
* **Metadata mirroring** syncs the catalog and points Fabric at data that stays in the source. *(Does not move data.)*
* **Open Mirroring** lets you, or a partner, build the publisher that feeds Fabric. *(Moves data.)*

Some applications also manage their own copy for Fabric. This book calls them **application-managed integrations**, not a fourth mirroring type. The application may expose its replica through shortcuts or publish to an Open Mirroring destination. Microsoft defines the three types in [Types of mirroring](https://learn.microsoft.com/fabric/mirroring/overview#types-of-mirroring). [How Data Moves: Push, Pull and Shortcuts](03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md) explains the transport.

## Every source and its type

| Source and chapter                                                                                                                                                  | Mirroring type                                                 | Status                                                                  |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------- | ----------------------------------------------------------------------- |
| [Azure SQL Database](../part-2-sources/13%20-%20Azure%20SQL%20Database.md)                                                                                          | Database mirroring                                             | GA                                                                      |
| [Azure SQL Managed Instance](../part-2-sources/14%20-%20Azure%20SQL%20Managed%20Instance.md)                                                                        | Database mirroring                                             | GA                                                                      |
| [SQL Server 2016–2022](../part-2-sources/15%20-%20SQL%20Server%202016%E2%80%932022.md)                                                                              | Database mirroring                                             | GA                                                                      |
| [SQL Server 2025](../part-2-sources/16%20-%20SQL%20Server%202025.md)                                                                                                | Database mirroring                                             | GA                                                                      |
| [SQL Database in Fabric](../part-2-sources/17%20-%20SQL%20Database%20in%20Fabric.md)                                                                                | Database mirroring (automatic)                                 | GA                                                                      |
| [Oracle](../part-2-sources/18%20-%20Oracle.md)                                                                                                                      | Database mirroring                                             | GA                                                                      |
| [Azure Database for PostgreSQL](../part-2-sources/19%20-%20Azure%20Database%20for%20PostgreSQL.md) flexible server                                                  | Database mirroring                                             | GA                                                                      |
| [Azure Database for MySQL](../part-2-sources/20%20-%20Azure%20Database%20for%20MySQL.md) flexible server                                                            | Database mirroring                                             | Preview                                                                 |
| [Fabric HorizonDB](../part-2-sources/21%20-%20Fabric%20HorizonDB.md)                                                                                                | Database mirroring (automatic)                                 | Preview (announced at Ignite 2026)                                      |
| [Snowflake](../part-2-sources/22%20-%20Snowflake.md)                                                                                                                | Database mirroring (+ Iceberg shortcuts)                       | GA                                                                      |
| [Google BigQuery](../part-2-sources/23%20-%20Google%20BigQuery.md)                                                                                                  | Database mirroring                                             | GA                                                                      |
| Azure Cosmos DB (NoSQL API): [Azure Cosmos DB and Cosmos DB in Fabric](../part-2-sources/24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md)         | Database mirroring                                             | GA                                                                      |
| Cosmos DB in Microsoft Fabric: [Azure Cosmos DB and Cosmos DB in Fabric](../part-2-sources/24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md)       | Database mirroring (automatic)                                 | GA (since November 2025)                                                |
| [Azure Databricks Unity Catalog](../part-2-sources/26%20-%20Azure%20Databricks%20Unity%20Catalog.md)                                                                | Metadata mirroring                                             | GA                                                                      |
| [Dremio](../part-2-sources/27%20-%20Dremio.md)                                                                                                                      | Metadata mirroring (catalog federation)                        | GA announced (November 2026); setup guides still labelled Preview       |
| [AWS Glue](../part-2-sources/28%20-%20AWS%20Glue.md)                                                                                                                | Metadata mirroring (catalog federation)                        | GA announced (November 2026); setup guides still labelled Preview       |
| [Google Lakehouse Runtime Catalog](../part-2-sources/29%20-%20Google%20Lakehouse%20Runtime%20Catalog.md)                                                            | Metadata mirroring (catalog federation)                        | GA announced (November 2026); setup guides still labelled Preview       |
| [Azure Monitor](../part-2-sources/30%20-%20Azure%20Monitor.md)                                                                                                      | Metadata mirroring (catalog federation)                        | GA announced (November 2026); setup guides still labelled Preview       |
| CONNECT by AVEVA: [Catalog Federation: Mirroring Metadata, Not Data](../part-2-sources/25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) | Metadata mirroring (catalog federation)                        | GA announced (November 2026); no released setup guide identified        |
| [SAP via SAP Datasphere](../part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md)                                                                                | Database mirroring                                             | GA                                                                      |
| SAP Business Data Cloud Connect for Microsoft Fabric: [SAP via SAP Datasphere](../part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md)                          | Announced data-product sharing                                 | Not yet available (SAP now plans GA for end of Q1 2027)                 |
| [SharePoint List](../part-2-sources/32%20-%20SharePoint%20List.md)                                                                                                  | Database mirroring (+ document-library shortcuts)              | GA                                                                      |
| [Dataverse Link to Fabric](../part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md)                                                                            | Application-managed (shortcuts to a Dataverse-managed replica) | GA; low-latency sync rolling out (existing links move with Migrate now) |
| [Dynamics 365 Business Central](../part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md)                                                                  | Application-managed Open Mirroring publisher                   | Preview (production-ready preview)                                      |
| Open Mirroring: [What Open Mirroring Is and When to Use It](../part-3-open-mirroring/35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md)         | Open mirroring                                                 | GA                                                                      |

## Database mirroring

Database mirroring is the standard pattern. Changes are captured from the source, written to OneLake and merged into Delta tables. Fabric creates a mirrored database item (with a landing zone in OneLake), the Delta tables and a SQL analytics endpoint.

* It replicates supported tables, their schema and row data, then ongoing inserts, updates and deletes. It does not copy every database object or security policy.
* Eligible replica storage counts towards the allowance on provisioned capacity. F0 bills storage and core replication; see [Cost and Capacity](11%20-%20Cost%20and%20Capacity.md#on-demand-billing).
* Fabric runs replication; you look after source prerequisites, credentials and monitoring.
* Schema changes follow source-specific rules.

Database mirroring is replication, not transformation. For custom extraction or transformation logic, use a pipeline, a streaming solution or an Open Mirroring publisher.

### Automatic mirroring for Fabric databases

Three databases that run inside Fabric mirror themselves; Fabric creates and runs the mirror:

* **SQL database in Fabric** mirrors all supported tables by default. You can choose tables with **Configure Replication** on the Replication tab. Mirroring is always on, but you can pause it with the stop and start mirroring APIs.
* **Cosmos DB in Microsoft Fabric** mirrors every database with no setup. Replication status is in the database's replication section, and you query the data with T-SQL in the SQL analytics endpoint (including `OPENJSON` over nested arrays) or with Spark.
* **Fabric HorizonDB**, Fabric's own PostgreSQL database, mirrors eligible tables once Federated Analytics is enabled on the database. It is a different service from Azure Database for PostgreSQL flexible server. Federated Analytics also covers read-only queries of Fabric data and reverse-ETL delivery; neither is a fourth mirroring type or a two-way replica.

### Sources that combine copying and shortcuts

* **SharePoint List** copies list rows into Delta tables and surfaces document library content through OneLake shortcuts.
* **Snowflake** copies managed tables and exposes Iceberg tables through shortcuts to their storage. It can also mirror views as a paid extended capability; mirrored views refresh every 12 hours ([Extended Capabilities](10%20-%20Extended%20Capabilities.md)).

## Metadata mirroring

Metadata mirroring copies the catalog, not the data. Fabric syncs catalog, schema and table metadata and creates OneLake shortcuts to tables in the source's storage. Supported catalog integrations expose these through a mirrored catalog and SQL analytics endpoint. Azure Monitor uses an Eventhouse endpoint instead.

* Nothing is replicated, so the free mirrored-storage allowance does not apply. The source keeps storing, and billing for, the data.
* No copy does not mean no delay. A change still has to reach the catalog, then the SQL analytics endpoint's metadata; Microsoft's Dremio guide puts that at a few seconds to several minutes.
* Source row and column permissions do not carry over.
* It suits data already in an open table format, such as Delta or Iceberg.

Two groups of sources use this type:

* **Azure Databricks Unity Catalog** mirrors Unity Catalog metadata and reads the Delta tables in place.
* **Catalog federation** covers Dremio, AWS Glue, Google Lakehouse Runtime Catalog, Azure Monitor and CONNECT by AVEVA. The first three connect to an Iceberg REST catalog and need access to both the catalog and its storage. Azure Monitor instead exposes a Log Analytics workspace's storage through shortcuts and an Eventhouse endpoint. CONNECT by AVEVA has no setup guide yet.

[Catalog Federation: Mirroring Metadata, Not Data](../part-2-sources/25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) covers what these sources share. The Dremio, AWS Glue and Google Lakehouse Runtime Catalog setup guides ask a Fabric administrator to turn on the tenant setting **Enable new mirrored catalog items (Preview)**.

## Open Mirroring

Open Mirroring is the extensibility model. Your publisher, or a partner's, writes data and metadata files into the landing zone of an open mirrored database. Fabric merges them into Delta tables behind a SQL analytics endpoint.

![1.00](../assets/setup/chapter-02/open-mirroring-file-to-table-flow.png)

*Figure 2.1: The destination side of Open Mirroring. Image: Microsoft, from* *[Open mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/open-mirroring#why-use-open-mirroring-in-fabric), CC BY 4.0.*

What matters is the file contract, not the source. The "CDC Processing" label in Figure 2.1 means applying the changes your files describe, not SQL Server CDC.

You decide what to publish: a publisher can add audit columns, implement soft deletes or read from a view. In return, you own ordering, recovery, schema compatibility and source load. The landing zone carries data, not permissions. [The Landing-Zone Contract](../part-3-open-mirroring/38%20-%20The%20Landing-Zone%20Contract.md) defines the files, and [Building a Reliable Publisher](../part-3-open-mirroring/39%20-%20Building%20a%20Reliable%20Publisher.md) lists the duties.

Use it for sources without a native connector, such as older databases, SaaS applications and event streams. The [Fabric Toolbox](https://github.com/microsoft/fabric-toolbox) has examples, and the [open mirroring partner ecosystem](https://learn.microsoft.com/fabric/mirroring/open-mirroring-partners-ecosystem) lists vendors if you would rather not build a publisher.

> I have built a Mirroring solution using Open Mirroring to mirror data from sources like [SQL Server 1.0](https://youtu.be/Q86zvv2cQ4M?si=PQ58nP8JqztDTnVr), [SQL Server 2008, Access](https://github.com/microsoft/fabric-toolbox/tree/main/samples/open-mirroring/GenericMirroring), [Excel, Snowflake Views and Dynamic tables, MySQL, SharePoint](https://github.com/microsoft/fabric-toolbox/tree/main/samples/open-mirroring).

## Application-managed integrations

Some applications manage the copy themselves, so you set them up in the application, not in Fabric. Plan them from the application's documentation: Fabric's mirroring APIs, monitoring and free-storage allowance may not apply.

* **Dataverse Link to Fabric** is zero-copy only from Fabric's side. Dataverse creates and refreshes the Delta replica; Fabric reads it through lakehouse shortcuts. Dataverse source privileges control link setup, not each Fabric reader's row access. See [Dataverse Link to Fabric](../part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md) for both access boundaries.
* **Dynamics 365 Business Central** publishes the tables you select to an open mirrored database, through the Business Central Mirroring to Fabric extension. You choose companies, tables and sync settings in Business Central, and an administrator approves its Fabric privacy notice.
* **SAP Business Data Cloud Connect for Microsoft Fabric** is an announced way to share SAP data products with Fabric. Until you can use it, mirror SAP through SAP Datasphere; [SAP via SAP Datasphere](../part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md) covers both routes.

## Comparing the types

| Attribute                       | Database mirroring                                                                  | Metadata mirroring             | Open Mirroring                            |
| ------------------------------- | ----------------------------------------------------------------------------------- | ------------------------------ | ----------------------------------------- |
| Data copied into OneLake        | Yes                                                                                 | No                             | Yes                                       |
| Source connector run by         | Fabric                                                                              | Fabric                         | You or a partner                          |
| Source coverage                 | Fixed list of sources                                                               | Fixed list of catalogs         | Any source you can publish from           |
| SQL analytics endpoint          | Yes                                                                                 | Yes, for catalog sources       | Yes                                       |
| Free mirrored-storage allowance | Eligible storage on provisioned capacity                                            | Does not apply                 | Eligible on provisioned capacity          |
| Freshness                       | Continuous; depends on the source                                                   | Typically seconds to minutes   | Shortly after your publisher writes files |
| Private networking              | Source-specific: see the [Data Gateway Reference](../appendix/gateway-reference.md) | Source-specific                | Your publisher needs a route to OneLake   |
| Who operates it                 | Mostly Fabric                                                                       | Fabric and the source platform | You or your partner                       |

## Choosing a type

Work through these questions in order:

1. Does the application offer its own link to Fabric, as Dataverse and Business Central do? Use it.
2. Is the source on the database mirroring list? Use database mirroring.
3. Is a supported metadata mirroring integration available? Use metadata mirroring.
4. Can you, or a partner, write Open Mirroring files for the source? Use Open Mirroring.
5. None of these? Use another Fabric ingestion pattern, such as a pipeline.

![1.00](../assets/diagrams/chapter-02/diagram-01.png)

*Figure 2.2: Choosing a mirroring type.*

If your data could be reached either way, choose database mirroring when you need it physically in OneLake. Choose metadata mirroring when it already sits in an open table format. Check the [source table](#every-source-and-its-type) before you commit: preview features change faster than GA ones.

## Further reading

* [Types of mirroring](https://learn.microsoft.com/fabric/mirroring/overview#types-of-mirroring)
* [Mirroring overview for SQL database in Fabric](https://learn.microsoft.com/fabric/database/sql/mirroring-overview)
* [Cosmos DB in Fabric: mirroring to OneLake](https://learn.microsoft.com/fabric/database/cosmos-db/mirror-onelake)
* [Fabric HorizonDB mirroring overview](https://learn.microsoft.com/fabric/database/horizondb/mirroring-overview)
* [Dremio catalog mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/dremio)
* [Open mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/open-mirroring)
* [Open mirroring partner ecosystem](https://learn.microsoft.com/fabric/mirroring/open-mirroring-partners-ecosystem)
* [Fabric Toolbox](https://github.com/microsoft/fabric-toolbox)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 1: Introduction to Fabric Mirroring](01%20-%20Introduction%20to%20Fabric%20Mirroring.md) | **Next:** [Chapter 3: How Data Moves: Push, Pull and Shortcuts](03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md)
