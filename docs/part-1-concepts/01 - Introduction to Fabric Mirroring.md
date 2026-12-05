# Chapter 1: Introduction to Fabric Mirroring

> **Part 1: Concepts and Architecture**
>
> **Purpose:** Explain what Fabric Mirroring is, why you would use it, what it costs, and how to find your way around this book.

**Part index:** [Chapters in Part 1](readme.md)

Fabric Mirroring makes data from systems you already run available in OneLake, the data lake at the heart of Microsoft Fabric. Spark, SQL, Power BI and the other Fabric workloads can then all use it, without an ingestion pipeline for each one.

Mirroring comes in three types. **Database mirroring** copies a source's tables into Delta tables in OneLake and keeps them up to date. **Metadata mirroring** copies only the catalog and reads the data where it lives, through shortcuts. **Open Mirroring** lets your own code, or a partner's, deliver changes for Fabric to apply. [Types of Mirroring in Fabric](02%20-%20Types%20of%20Mirroring%20in%20Fabric.md) explains each type and lists every source.

Two application-managed integrations take different routes. Dataverse Link to Fabric exposes a Dataverse-managed Delta replica through lakehouse shortcuts. Dynamics 365 Business Central publishes its selected tables to an open mirrored database. Set up publishing in the source application and configure reader access separately in Fabric.

> I avoid treating "near real-time" as a latency promise. The useful question is how fresh the data needs to be for your workload, and whether your chosen source and query path can meet that requirement.

## What is Microsoft Fabric?

Microsoft Fabric is a software-as-a-service (SaaS) data platform that covers the journey from ingestion to analysis and reporting, with integrated workloads instead of a separate service for each stage.

Microsoft runs the infrastructure, but you still choose capacity, configure access and networking, prepare your sources and operate your solutions. SaaS removes infrastructure work, not architecture, governance or cost decisions.

### One platform, several workloads

Each workload serves a different job. OneLake lets supported analytical engines share data without exporting a copy for each tool; transactional databases and other services can also have their own storage.

![1.00](../assets/setup/chapter-01/microsoft-fabric-platform-architecture.png)

*Figure 1.1: Microsoft Fabric's workloads and shared platform. Image: Microsoft, from* *[What is Microsoft Fabric?](https://learn.microsoft.com/fabric/fundamentals/microsoft-fabric-overview#microsoft-fabric-architecture), CC BY 4.0.*

| Workload               | What it provides                                                                                       |
| ---------------------- | ------------------------------------------------------------------------------------------------------ |
| Data Factory           | Ingestion, transformation and orchestration, with pipelines and Power Query.                           |
| Analytics              | Data Engineering (Spark and notebooks), Data Science and Data Warehouse.                               |
| Databases              | Transactional databases, plus the mirroring integrations that bring existing source data into Fabric.  |
| Real-Time Intelligence | Ingesting, exploring and acting on event and streaming data, such as logs and telemetry.               |
| Fabric IQ (Preview)    | Connecting data with business meaning, so applications and analytics tools share one business context. |
| Power BI               | Semantic models, reports, dashboards and business-facing analysis.                                     |

### OneLake and shortcuts

OneLake is Fabric's tenant-wide logical data lake, built on Azure Data Lake Storage Gen2. A workspace groups related items, such as lakehouses, warehouses, mirrored databases, notebooks and reports.

Mirrored tables use the open Delta Lake format, so compatible Spark, SQL and Power BI paths can read the same analytical data. Shortcuts go a step further: they point at data that lives somewhere else, without copying it. Database mirroring deliberately keeps a copy in OneLake, so queries of that replica do not touch the source.

Permissions in the source system do not follow the data into Fabric, so you design access again there. [Securing Mirrored Data](05%20-%20Securing%20Mirrored%20Data.md) shows how.

## The problem mirroring solves

Before mirroring, getting operational data into an analytics platform usually meant building ETL or ELT pipelines. Those pipelines tend to bring the same problems:

* Data arrives on a schedule rather than when it changes.
* Reporting and ad hoc analysis add read load to source systems.
* Pipelines need ongoing care for schema changes, failures, credentials and retries.
* Different tools produce different storage layouts and metadata conventions.
* Analysts need separate access paths to the same data.

Database mirroring keeps a managed Delta replica in OneLake that supported Fabric workloads can share. An engineer can explore it with Spark, and an analyst can query it through the SQL analytics endpoint. A report author can build a Power BI model over the same replica. You still need to plan any transformations, source administration, monitoring and access.

### Mirroring compared with custom ingestion

This comparison is for database mirroring on provisioned Fabric capacity.

| Feature        | Fabric Mirroring                                                                              | Traditional ETL                                        |
| -------------- | --------------------------------------------------------------------------------------------- | ------------------------------------------------------ |
| Setup          | Guided connector setup, plus source permissions and network preparation                       | Pipeline design, configuration and deployment          |
| Data freshness | Continuous replication; latency depends on the source                                         | Batch or streaming, depending on the implementation    |
| Maintenance    | Fabric runs replication; you manage prerequisites, credentials and monitoring                 | You own the pipeline and its operation                 |
| Storage format | Delta Lake in OneLake                                                                         | Varies by tool and destination                         |
| Consumption    | Native access from SQL, Spark and Power BI                                                    | Often needs extra modelling or connectors              |
| Cost           | Free replication compute; free mirrored storage up to a capacity-based limit; queries charged | Ingestion compute, destination storage and query costs |

## What mirroring costs

On provisioned Fabric capacity (F2 or higher), database mirroring and Open Mirroring generally have the following costs:

* **Replication is free.** The background compute that copies data into OneLake does not consume your capacity units (CUs).
* **Storage is free up to a limit.** Each CU you buy comes with 1 TB of free mirrored storage. The allowance belongs to the capacity, not to the mirror: an F64 gives you 64 TB for all its mirrored databases combined.
* **Using the data is charged.** SQL, Spark and Power BI queries are charged at regular rates, and direct OneLake requests for mirrored data consume CUs.
* **Extras and other systems have their own bills.** The optional extended capabilities, Delta change data feed and mirrored views, are charged. Your source, network and gateway have their own costs.

**F0 is different.** On zero-provisioned F0 capacity (Preview), [Microsoft bills core mirroring compute and mirrored storage](https://learn.microsoft.com/fabric/enterprise/on-demand-billing-meters-multipliers#mirroring-on-f0), even without extended capabilities. The provisioned storage allowance does not apply.

Metadata mirroring does not copy data, so the mirrored-storage allowance does not apply. Queries still incur compute and any applicable storage-access charges.

### Watch for the paused-capacity traps

* **Included replica storage becomes billable during a pause.** For replicas covered by the provisioned-capacity allowance, storage is billed from the first byte while the capacity is paused.
* **A paused capacity does not replicate.** Mirroring needs a running capacity, and nothing replicates while it is paused or deleted. After you resume the capacity, check each mirror and resume replication if it is still paused. A long pause can force a full reseed.
* **Scaling down shrinks the allowance.** Moving from F64 to F32 halves the free storage, and anything above the new limit is billed.

[Cost and Capacity](11%20-%20Cost%20and%20Capacity.md) has worked examples.

## Where mirroring fits best

| Use case                      | Why mirroring fits                                                                                                    |
| ----------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| Operational analytics         | Report on current business data without querying the source directly.                                                 |
| Cross-system analysis         | Combine data from several source systems in one Fabric workspace.                                                     |
| Reducing read load            | Move reporting and analytical reads off production databases.                                                         |
| Access control separation     | Analysts work in Fabric without source access. Source row and column security is not copied, so rebuild it in Fabric. |
| Historical change analysis    | Use Delta change data feed or downstream history tables; a current-state replica alone is not an archive.             |
| Validation and reconciliation | Compare the analytical copy with the source, allowing for replication lag.                                            |

## How database mirroring works

Database mirroring starts with a snapshot of each table, then applies changes as they happen. Changes arrive as files in a landing zone and are merged into Delta tables. Who sends the changes depends on the source, as [How Data Moves: Push, Pull and Shortcuts](03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md) explains.

![1.00](../assets/diagrams/chapter-01/diagram-01.png)

*Figure 1.2: Database mirroring, from source to Fabric workloads.*

These terms appear throughout the book:

* **Replicator:** Fabric's managed replication engine (the Fabric Replication Engine in Figure 1.2), which applies incoming changes to the mirrored tables.
* **Landing zone:** the OneLake folder where snapshot and change files arrive before they are merged into Delta tables.
* **SQL analytics endpoint:** the read-only T-SQL endpoint that Fabric creates over the mirrored tables.
* **Metadata sync:** the background process that keeps the SQL analytics endpoint in step with the Delta tables; SQL queries see a change only after it has run.
* **Shortcut:** a OneLake pointer to data stored somewhere else. Metadata mirroring is built on shortcuts.

The full glossary is in [Appendix A: Supported Sources, Which Chapter, and Glossary](../appendix/source-matrix.md).

### A first mirror in five steps

These are the usual steps for an external database mirror. [Azure SQL Database](../part-2-sources/13%20-%20Azure%20SQL%20Database.md) walks through them in full.

1. In a Fabric workspace, create a mirrored database and connect it to your source.
2. Choose what to mirror: all supported tables, or a selection.
3. Open **Monitor replication** and wait until your tables show **Running**.
4. Open the SQL analytics endpoint, run `SELECT COUNT(*)` against a table, and compare the count with the source.
5. Use the data: add a shortcut to the mirrored tables in a lakehouse for Spark, or build a Power BI semantic model.

[SQL Database in Fabric](../part-2-sources/17%20-%20SQL%20Database%20in%20Fabric.md) is mirrored automatically, so you can go straight to step 3.

## Before you start

You will need:

* A running Fabric capacity, or a trial capacity.
* Admin or Member rights on the workspace. With less, some sources fail with "User does not have permission to reshare" when you create the mirror.
* Any tenant settings your source needs: each source chapter lists them, and [The SQL Server Family: Shared Setup and Comparison](../part-2-sources/12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md) has a checklist.
* A source owner who can grant permissions and turn on change capture.
* A network route between the source and Fabric. [Appendix B: Data Gateway Reference](../appendix/gateway-reference.md) shows which sources support which gateway.

If the mirrored database tile is missing, first check the workspace's capacity and your role. Ask a Fabric administrator whether [Users can create Fabric items](https://learn.microsoft.com/fabric/admin/fabric-switch) applies to your security group and capacity. Then check the chosen source's region, availability and tenant switches. A missing tile and a failed connection test are different problems.

Know these limits from day one:

* The shared native-mirroring limits describe up to 1,000 tables and throttling above 1 TB of change data per mirrored database per day. Check your source chapter for narrower limits or a different integration contract.
* Removing a table from a mirror deletes its replica where the connector supports table removal. Plan downstream dependencies and any new snapshot before changing the selection.

[The Anatomy of a Mirrored Database](04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) covers the other limits and behaviours.

## How this book is organised

The book has three parts, and the [book's contents page](../index.md) lists every chapter.

* **Part 1: Concepts and Architecture** explains how mirroring works and how to run it, from types and data movement to security, monitoring, automation and cost.
* **Part 2: Source Guides** has one chapter per source, grouped into families: the SQL Server family, other relational databases, analytics platforms and NoSQL, catalog federation, and business applications. Every source chapter has the same layout, from At a glance to Troubleshoot.
* **Part 3: Open Mirroring** is for building your own connector, from a quick start to choosing an open-source or partner solution.

Suggested reading paths:

* **New to mirroring:** this chapter, then [Types of Mirroring in Fabric](02%20-%20Types%20of%20Mirroring%20in%20Fabric.md), [How Data Moves: Push, Pull and Shortcuts](03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md) and [The Anatomy of a Mirrored Database](04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md).
* **Setting up a source:** your source's chapter, then [Securing Mirrored Data](05%20-%20Securing%20Mirrored%20Data.md), [Monitoring a Mirrored Database](06%20-%20Monitoring%20a%20Mirrored%20Database.md) and [Cost and Capacity](11%20-%20Cost%20and%20Capacity.md).
* **Automating:** [Automating Mirroring with the REST API](07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md), then [Deploying Mirrored Databases with CI/CD](08%20-%20Deploying%20Mirrored%20Databases%20with%20CICD.md).
* **Building a custom connector:** [What Open Mirroring Is and When to Use It](../part-3-open-mirroring/35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md), then [Quick Start: Your First Open Mirrored Table](../part-3-open-mirroring/37%20-%20Quick%20Start%20-%20Your%20First%20Open%20Mirrored%20Table.md), [The Landing-Zone Contract](../part-3-open-mirroring/38%20-%20The%20Landing-Zone%20Contract.md) and [Building a Reliable Publisher](../part-3-open-mirroring/39%20-%20Building%20a%20Reliable%20Publisher.md).

See [About the First Edition](../whats-new.md) for what changed during drafting.

## Further reading

* [What is Microsoft Fabric?](https://learn.microsoft.com/fabric/fundamentals/microsoft-fabric-overview)
* [What is Mirroring in Fabric?](https://learn.microsoft.com/fabric/mirroring/overview)
* [Cost of mirroring](https://learn.microsoft.com/fabric/mirroring/overview#cost-of-mirroring)
* [Troubleshoot Fabric mirrored databases](https://learn.microsoft.com/fabric/mirroring/troubleshooting)
* [OneLake shortcuts](https://learn.microsoft.com/fabric/onelake/onelake-shortcuts)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Foreword](../foreword.md) | **Next:** [Chapter 2: Types of Mirroring in Fabric](02%20-%20Types%20of%20Mirroring%20in%20Fabric.md)
