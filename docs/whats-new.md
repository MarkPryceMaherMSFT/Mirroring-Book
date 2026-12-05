# About the First Edition

> **Purpose:** See how the first edition is organised, what changed during drafting, and where to find topics from the working draft.

The earlier 49-chapter version was a working draft. This first edition organises the book around how readers use it: one chapter per source, grouped by family, and one home for each topic. The full record of changes is in the [changelog](../CHANGELOG.md).

## How the book changed

The first edition has 43 chapters and two appendices.

- **Part 1: Concepts and Architecture** has 11 chapters. Security has its own chapter, [Securing Mirrored Data](part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md), built from the security sections of the draft's anatomy and usage chapters.
- **Part 2: Source Guides** is grouped into five families: the SQL Server family, other relational databases, analytics platforms and NoSQL, catalog federation, and business applications.
- **Two new family chapters** hold what the members of a family share, so the source chapters no longer repeat it: [The SQL Server Family: Shared Setup and Comparison](part-2-sources/12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md) and [Catalog Federation: Mirroring Metadata, Not Data](part-2-sources/25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md).
- **Every source chapter follows one template**: At a glance, How it works, Before you start, Network, Set up, Verify, Limits and data types, Operate and Troubleshoot. In the SQL Server family, step numbers mean the same thing in every chapter.
- **Part 3: Open Mirroring** has nine chapters, arranged in the order you build a publisher. The draft's nine project chapters are combined in [Open-Source Project Profiles](part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md).
- **SAP Business Data Cloud Connect** is now a sidebar in [SAP via SAP Datasphere](part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md), and **Cosmos DB in Microsoft Fabric** joins [Azure Cosmos DB and Cosmos DB in Fabric](part-2-sources/24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md).
- **The appendix is now two**: [Appendix A: Supported Sources, Which Chapter, and Glossary](appendix/source-matrix.md) and [Appendix B: Data Gateway Reference](appendix/gateway-reference.md).
- **Status is stated once.** Each source chapter gives GA or Preview in its At a glance table, and Appendix A holds the status of every source.
- **Chapter files have numbered, descriptive titles**, and chapters link to each other by title. Use the [chapter map](#old-to-new-chapter-map) to find a topic from the draft.
- **The update history and image records moved** to the [changelog](../CHANGELOG.md) and the [credits](../CREDITS.md) in the repository.
- **The text is shorter.** Research notes, dated announcement sections and repeated caveats are gone.

## Corrections

Each line names the chapter that now carries the corrected fact.

- [SQL Database in Fabric](part-2-sources/17%20-%20SQL%20Database%20in%20Fabric.md): all supported tables are mirrored by default, but you can choose tables with **Configure Replication**. Mirroring cannot be turned off, but you can pause it with the stop and start mirroring APIs.
- [Dataverse Link to Fabric](part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md): move existing links to low-latency sync with **Migrate now**, and fix a broken connection with **Update connection**. Never unlink and relink: unlinking removes the lakehouse and its shortcuts.
- [Dynamics 365 Business Central](part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md): mirroring needs Business Central online version 29.1 or later. Business Central does not charge an extra fee for mirroring, and exports run every five minutes by default.
- [Snowflake](part-2-sources/22%20-%20Snowflake.md): `TYPE = SERVICE` users cannot use passwords; broader enforcement is account-specific. Use a service user's key pair or the documented Microsoft Entra ID user SSO route.
- [Oracle](part-2-sources/18%20-%20Oracle.md): the ARCHIVELOG steps run in the right order (`STARTUP MOUNT` before the RMAN backup), and a pre-check query finds unsupported types such as plain `TIMESTAMP`, LOBs, `XMLTYPE` and `LONG`.
- [Azure Database for PostgreSQL](part-2-sources/19%20-%20Azure%20Database%20for%20PostgreSQL.md): an unconstrained `numeric` column is projected to Decimal128(38,0), unlike an explicitly scaled decimal. Disputed type lists require readiness and value probes. The limitations page and tutorial disagree on primaries with read replicas; confirm support for that topology.
- [Azure Database for MySQL](part-2-sources/20%20-%20Azure%20Database%20for%20MySQL.md): JSON and spatial types are not supported, and TEXT and BLOB columns are dropped. Memory Optimized is the new name of the Business Critical tier.
- [Azure SQL Database](part-2-sources/13%20-%20Azure%20SQL%20Database.md): Microsoft Entra server logins are generally available.
- [The Anatomy of a Mirrored Database](part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md): the new SQL analytics endpoint metadata sync is no longer a preview feature; migration APIs remain Preview. On upgraded/new endpoints, `sys.dm_db_external_tables_log_status` reports table freshness.
- [The Anatomy of a Mirrored Database](part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md): shared native-mirroring limits describe up to 1,000 tables and throttling above 1 TB of change data a day. Source-specific limits and table-removal behaviour take precedence.
- [Cost and Capacity](part-1-concepts/11%20-%20Cost%20and%20Capacity.md): a paused capacity still bills storage and stops replication, and scaling down shrinks the free storage allowance.
- [Cost and Capacity](part-1-concepts/11%20-%20Cost%20and%20Capacity.md): on-demand billing is in preview. F0 bills core replication compute and replica storage, without the provisioned capacity's storage allowance. Provisioned capacities go up to F8192.
- [Using Mirrored Data](part-1-concepts/09%20-%20Using%20Mirrored%20Data.md): Direct Lake on OneLake does not apply row-level security defined on the SQL analytics endpoint. Protect those models with OneLake security.
- [Monitoring a Mirrored Database](part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md): the current monitoring item supports workspace Private Link, and you can set an alert on the results of a saved KQL query.
- [Extended Capabilities](part-1-concepts/10%20-%20Extended%20Capabilities.md): read the Delta change data feed more often than the mirror's retention period (one day by default for mirrors created in the portal), or you lose changes.
- [How Data Moves: Push, Pull and Shortcuts](part-1-concepts/03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md): backoff also applies to push sources such as SQL Server 2025. It is not universal; Azure Cosmos DB documents no backoff for live increments.
- [Google BigQuery](part-2-sources/23%20-%20Google%20BigQuery.md): turning on change history makes DML on recently streamed rows fail. The warning now comes before the `ALTER TABLE`.
- [Azure Cosmos DB and Cosmos DB in Fabric](part-2-sources/24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md): every Cosmos DB in Microsoft Fabric database is mirrored to OneLake automatically, with no setup.
- [Automating Mirroring with the REST API](part-1-concepts/07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md): the tenant settings have their current names, **Service principals can call Fabric public APIs** and **Service principals can create workspaces, connections, and deployment pipelines**.
- [Appendix A](appendix/source-matrix.md): AWS Glue, Azure Monitor, Dremio and Google Lakehouse Runtime Catalog are GA announced (November 2026), while their setup guides retain Preview labels. CONNECT by AVEVA has an announcement but no released setup guide identified.
- [Appendix B](appendix/gateway-reference.md): run one of the last six monthly releases of the on-premises data gateway; the November 2026 release is 3000.342. VNet data gateway clusters can have up to 11 members.
- [Changelog](../CHANGELOG.md): Oracle and SAP Datasphere mirroring became generally available in March 2026, not 2025.

## New practical material

- **Verification kits** in the source chapters: a pre-check query for keys and unsupported types, a probe table to test inserts, updates and deletes, and a freshness check against the SQL analytics endpoint.
- **Troubleshoot tables** that start from the exact error text, then give the cause and the fix.
- **Shared SQL Server family tools**: connection scripts, the probe-table test, change-feed diagnostics and a handover checklist, in [The SQL Server Family: Shared Setup and Comparison](part-2-sources/12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md).
- **A worked cost example** in [Cost and Capacity](part-1-concepts/11%20-%20Cost%20and%20Capacity.md).
- **REST and CI/CD examples** in [Automating Mirroring with the REST API](part-1-concepts/07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md) and [Deploying Mirrored Databases with CI/CD](part-1-concepts/08%20-%20Deploying%20Mirrored%20Databases%20with%20CICD.md).
- **An Open Mirroring quick start**, with a portal smoke test and a short Python publisher, in [Quick Start: Your First Open Mirrored Table](part-3-open-mirroring/37%20-%20Quick%20Start%20-%20Your%20First%20Open%20Mirrored%20Table.md).
- **One publisher responsibilities checklist** in [Building a Reliable Publisher](part-3-open-mirroring/39%20-%20Building%20a%20Reliable%20Publisher.md).

## Old to new chapter map

| Draft chapter | Draft title | First-edition chapter | First-edition title |
| --- | --- | --- | --- |
| 1 | Introduction to Fabric Mirroring | 1 | [Introduction to Fabric Mirroring](part-1-concepts/01%20-%20Introduction%20to%20Fabric%20Mirroring.md) |
| 2 | Types of Mirroring in Fabric | 2 | [Types of Mirroring in Fabric](part-1-concepts/02%20-%20Types%20of%20Mirroring%20in%20Fabric.md) |
| 3 | Methods of Mirroring: Push, Pull or Polling, and Shortcuts | 3 | [How Data Moves: Push, Pull and Shortcuts](part-1-concepts/03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md) |
| 4 | The Anatomy of a Mirrored Database | 4, 5 | [The Anatomy of a Mirrored Database](part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md); security sections in [Securing Mirrored Data](part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md) |
| 5 | Monitoring a Mirrored Database | 6 | [Monitoring a Mirrored Database](part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md) |
| 6 | Using the Fabric REST API | 7 | [Automating Mirroring with the REST API](part-1-concepts/07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md) |
| 7 | Deploying a Mirrored Database Using CI/CD | 8 | [Deploying Mirrored Databases with CI/CD](part-1-concepts/08%20-%20Deploying%20Mirrored%20Databases%20with%20CICD.md) |
| 8 | Using a Mirrored Database | 9, 5 | [Using Mirrored Data](part-1-concepts/09%20-%20Using%20Mirrored%20Data.md); security sections in [Securing Mirrored Data](part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md) |
| 9 | Extended Capabilities | 10 | [Extended Capabilities](part-1-concepts/10%20-%20Extended%20Capabilities.md) |
| 10 | Billing and Capacity Management | 11 | [Cost and Capacity](part-1-concepts/11%20-%20Cost%20and%20Capacity.md) |
| — | Not in the draft | 12 | [The SQL Server Family: Shared Setup and Comparison](part-2-sources/12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md) |
| 11 | Azure SQL Database | 13 | [Azure SQL Database](part-2-sources/13%20-%20Azure%20SQL%20Database.md) |
| 12 | Azure SQL Managed Instance | 14 | [Azure SQL Managed Instance](part-2-sources/14%20-%20Azure%20SQL%20Managed%20Instance.md) |
| 13 | Azure Cosmos DB | 24 | [Azure Cosmos DB and Cosmos DB in Fabric](part-2-sources/24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md) |
| 14 | Azure Databricks (Unity Catalog) | 26 | [Azure Databricks Unity Catalog](part-2-sources/26%20-%20Azure%20Databricks%20Unity%20Catalog.md) |
| 15 | Azure Monitor | 30 | [Azure Monitor](part-2-sources/30%20-%20Azure%20Monitor.md) |
| 16 | Google BigQuery | 23 | [Google BigQuery](part-2-sources/23%20-%20Google%20BigQuery.md) |
| 17 | Oracle | 18 | [Oracle](part-2-sources/18%20-%20Oracle.md) |
| 18 | PostgreSQL | 19 | [Azure Database for PostgreSQL](part-2-sources/19%20-%20Azure%20Database%20for%20PostgreSQL.md) |
| 19 | MySQL | 20 | [Azure Database for MySQL](part-2-sources/20%20-%20Azure%20Database%20for%20MySQL.md) |
| 20 | SAP | 31 | [SAP via SAP Datasphere](part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md) |
| 21 | SharePoint List | 32 | [SharePoint List](part-2-sources/32%20-%20SharePoint%20List.md) |
| 22 | Snowflake | 22 | [Snowflake](part-2-sources/22%20-%20Snowflake.md) |
| 23 | SQL Server 2016–2022 | 15 | [SQL Server 2016–2022](part-2-sources/15%20-%20SQL%20Server%202016%E2%80%932022.md) |
| 24 | SQL Server 2025 | 16 | [SQL Server 2025](part-2-sources/16%20-%20SQL%20Server%202025.md); the comparison section is now in [The SQL Server Family](part-2-sources/12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md) |
| 25 | Fabric SQL Database | 17 | [SQL Database in Fabric](part-2-sources/17%20-%20SQL%20Database%20in%20Fabric.md) |
| — | Not in the draft | 25 | [Catalog Federation: Mirroring Metadata, Not Data](part-2-sources/25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) |
| 26 | Dremio Catalog Mirroring | 27 | [Dremio](part-2-sources/27%20-%20Dremio.md) |
| 27 | AWS Glue Catalog Mirroring | 28 | [AWS Glue](part-2-sources/28%20-%20AWS%20Glue.md) |
| 28 | Dataverse Link to Microsoft Fabric and Low-Latency Sync | 33 | [Dataverse Link to Fabric](part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md) |
| 29 | SAP Business Data Cloud Connect for Microsoft Fabric | 31 | Sidebar in [SAP via SAP Datasphere](part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md) |
| 30 | Google Lakehouse Runtime Catalog Mirroring | 29 | [Google Lakehouse Runtime Catalog](part-2-sources/29%20-%20Google%20Lakehouse%20Runtime%20Catalog.md) |
| 31 | Dynamics 365 Business Central Mirroring | 34 | [Dynamics 365 Business Central](part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md) |
| 32 | Microsoft Fabric HorizonDB Mirroring | 21 | [Fabric HorizonDB](part-2-sources/21%20-%20Fabric%20HorizonDB.md) |
| 33 | What is Open Mirroring and Why It's Useful | 35 | [What Open Mirroring Is and When to Use It](part-3-open-mirroring/35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md) |
| 34 | Setting Up Open Mirroring: Step-by-Step Configuration | 37, 38, 39 | Setup steps in [Quick Start](part-3-open-mirroring/37%20-%20Quick%20Start%20-%20Your%20First%20Open%20Mirrored%20Table.md); file format in [The Landing-Zone Contract](part-3-open-mirroring/38%20-%20The%20Landing-Zone%20Contract.md); publisher steps in [Building a Reliable Publisher](part-3-open-mirroring/39%20-%20Building%20a%20Reliable%20Publisher.md) |
| 35 | Code Samples and the Fabric Toolbox | 40 | [Tools, SDK and APIs](part-3-open-mirroring/40%20-%20Tools%2C%20SDK%20and%20APIs.md) |
| 36 | Use Cases and Examples | 36 | [Use Cases and Patterns](part-3-open-mirroring/36%20-%20Use%20Cases%20and%20Patterns.md) |
| 37 | Metadata and Change Files | 38 | [The Landing-Zone Contract](part-3-open-mirroring/38%20-%20The%20Landing-Zone%20Contract.md) |
| 38 | Common Issues and Troubleshooting | 41 | [Troubleshooting Open Mirroring](part-3-open-mirroring/41%20-%20Troubleshooting%20Open%20Mirroring.md) |
| 39 | The Microsoft Open Mirroring Python SDK | 40, 37 | [Tools, SDK and APIs](part-3-open-mirroring/40%20-%20Tools%2C%20SDK%20and%20APIs.md); the worked example in [Quick Start](part-3-open-mirroring/37%20-%20Quick%20Start%20-%20Your%20First%20Open%20Mirrored%20Table.md) |
| 40 | GenericMirroring - A Multi-Source C# Publisher | 42 | [Open-Source Project Profiles](part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md) |
| 41 | Toolbox Notebook Solutions - Excel, SharePoint, MySQL, and Snowflake | 42 | [Open-Source Project Profiles](part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md) |
| 42 | MariaDB Through MaxScale and Kafka | 42 | [Open-Source Project Profiles](part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md) |
| 43 | BigQuery with FabricBQSync | 42 | [Open-Source Project Profiles](part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md) |
| 44 | MongoDB Through Change Streams | 42 | [Open-Source Project Profiles](part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md) |
| 45 | PostgreSQL Through Debezium and Kafka | 42 | [Open-Source Project Profiles](part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md) |
| 46 | PostgreSQL Polling with impulse_sync | 42 | [Open-Source Project Profiles](part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md) |
| 47 | Synapse Dedicated SQL Pool Open Mirroring | 42 | [Open-Source Project Profiles](part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md) |
| 48 | File Publishing and Open Mirroring Test Tools | 42 | [Open-Source Project Profiles](part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md) |
| 49 | Choosing a Solution, Shared Lessons, and Further Reading | 43, 39 | [Choosing a Solution](part-3-open-mirroring/43%20-%20Choosing%20a%20Solution.md); shared lessons in [Building a Reliable Publisher](part-3-open-mirroring/39%20-%20Building%20a%20Reliable%20Publisher.md) |
| Appendix | Supported Sources, Mirroring Types, and Reference Tables | A, B | [Appendix A](appendix/source-matrix.md) (sections 1–4); [Appendix B](appendix/gateway-reference.md) (section 5) |
| History | Book Update History | Repository | [Changelog](../CHANGELOG.md) |
| Records | Illustration Source Records | Repository | [Credits](../CREDITS.md) |
