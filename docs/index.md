# Contents

> **Purpose:** Find any chapter of *Fabric Mirroring: A Practical Guide* and see what it covers.

The first edition has 43 chapters across three parts and two appendices. Part 1 explains how mirroring works. Part 2 has a chapter for every source, grouped by family. Part 3 covers Open Mirroring, for sources that Fabric does not mirror natively.

## Before you start

- [About this book](../README.md): who the book is for, how it is organised and how to read it.
- [Foreword](foreword.md): by Wee Hyong Tok.
- [About the First Edition](whats-new.md): what changed during drafting and where to find topics from the working draft.

## Part 1: Concepts and Architecture

- [Chapter 1: Introduction to Fabric Mirroring](part-1-concepts/01%20-%20Introduction%20to%20Fabric%20Mirroring.md): what mirroring is, the problem it solves, how it works and what it costs.
- [Chapter 2: Types of Mirroring in Fabric](part-1-concepts/02%20-%20Types%20of%20Mirroring%20in%20Fabric.md): database, metadata and open mirroring, and related integrations such as Dataverse Link.
- [Chapter 3: How Data Moves: Push, Pull and Shortcuts](part-1-concepts/03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md): how each source moves or exposes its data, and what that means for networks and latency.
- [Chapter 4: The Anatomy of a Mirrored Database](part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md): what Fabric creates, where the data lives, how the replicator behaves and how the SQL analytics endpoint stays current.
- [Chapter 5: Securing Mirrored Data](part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md): workspace and item permissions, OneLake security, SQL permissions and network controls.
- [Chapter 6: Monitoring a Mirrored Database](part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md): replication status, workspace monitoring, alerts and what to collect when something fails.
- [Chapter 7: Automating Mirroring with the REST API](part-1-concepts/07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md): create, start, stop and check mirrored databases from code.
- [Chapter 8: Deploying Mirrored Databases with CI/CD](part-1-concepts/08%20-%20Deploying%20Mirrored%20Databases%20with%20CICD.md): Git integration, deployment pipelines and repeatable releases across environments.
- [Chapter 9: Using Mirrored Data](part-1-concepts/09%20-%20Using%20Mirrored%20Data.md): querying with T-SQL, Spark and Power BI, and combining mirrored data with other items.
- [Chapter 10: Extended Capabilities](part-1-concepts/10%20-%20Extended%20Capabilities.md): Delta change data feed and mirrored views, and how they are billed.
- [Chapter 11: Cost and Capacity](part-1-concepts/11%20-%20Cost%20and%20Capacity.md): what is free, what you pay for and how to size a capacity, with a worked example.

## Part 2: Source Guides

Every source chapter follows the same order: At a glance, How it works, Before you start, Network, Set up, Verify, Limits and data types, Operate and Troubleshoot. [Appendix A](appendix/source-matrix.md) gives the status of every source.

### SQL Server family

- [Chapter 12: The SQL Server Family: Shared Setup and Comparison](part-2-sources/12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md): which SQL chapter you need, the shared scripts and tests, and a side-by-side comparison.
- [Chapter 13: Azure SQL Database](part-2-sources/13%20-%20Azure%20SQL%20Database.md): managed identity, permissions, network routes and limits.
- [Chapter 14: Azure SQL Managed Instance](part-2-sources/14%20-%20Azure%20SQL%20Managed%20Instance.md): update policies, virtual network connectivity and permissions.
- [Chapter 15: SQL Server 2016–2022](part-2-sources/15%20-%20SQL%20Server%202016%E2%80%932022.md): change data capture read through an on-premises or VNet data gateway.
- [Chapter 16: SQL Server 2025](part-2-sources/16%20-%20SQL%20Server%202025.md): the change feed with Azure Arc and a managed identity.
- [Chapter 17: SQL Database in Fabric](part-2-sources/17%20-%20SQL%20Database%20in%20Fabric.md): automatic mirroring, choosing tables with Configure Replication, and pausing mirroring.

### Other relational databases

- [Chapter 18: Oracle](part-2-sources/18%20-%20Oracle.md): LogMiner, archive logs, supported data types and the on-premises data gateway.
- [Chapter 19: Azure Database for PostgreSQL](part-2-sources/19%20-%20Azure%20Database%20for%20PostgreSQL.md): server parameters, table ownership, WAL and data types.
- [Chapter 20: Azure Database for MySQL](part-2-sources/20%20-%20Azure%20Database%20for%20MySQL.md): binlog settings, the user-assigned managed identity and data types.
- [Chapter 21: Fabric HorizonDB](part-2-sources/21%20-%20Fabric%20HorizonDB.md): automatic mirroring for the PostgreSQL database that runs inside Fabric.

### Analytics platforms and NoSQL

- [Chapter 22: Snowflake](part-2-sources/22%20-%20Snowflake.md): replicated tables, Iceberg shortcuts, key-pair authentication and Snowflake cost.
- [Chapter 23: Google BigQuery](part-2-sources/23%20-%20Google%20BigQuery.md): change history, staging storage, keys and Google Cloud cost.
- [Chapter 24: Azure Cosmos DB and Cosmos DB in Fabric](part-2-sources/24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md): continuous backup, schema inference, private networks and the automatic mirror for Cosmos DB in Fabric.

### Catalog federation

- [Chapter 25: Catalog Federation: Mirroring Metadata, Not Data](part-2-sources/25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md): how metadata mirroring works across catalogs, how Iceberg tables are read, and how to validate and cost it.
- [Chapter 26: Azure Databricks Unity Catalog](part-2-sources/26%20-%20Azure%20Databricks%20Unity%20Catalog.md): mirroring Unity Catalog metadata and reading tables through shortcuts.
- [Chapter 27: Dremio](part-2-sources/27%20-%20Dremio.md): the Dremio Iceberg catalog, credential vending and access tokens.
- [Chapter 28: AWS Glue](part-2-sources/28%20-%20AWS%20Glue.md): the Glue Iceberg catalog, IAM access keys and Amazon S3 access.
- [Chapter 29: Google Lakehouse Runtime Catalog](part-2-sources/29%20-%20Google%20Lakehouse%20Runtime%20Catalog.md): Workload Identity Federation and Google Cloud Storage access.
- [Chapter 30: Azure Monitor](part-2-sources/30%20-%20Azure%20Monitor.md): Log Analytics data exposed in Fabric through OneLake shortcuts.

### Business applications

- [Chapter 31: SAP via SAP Datasphere](part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md): a Datasphere replication flow to ADLS Gen2, then mirroring, with a sidebar on SAP Business Data Cloud Connect.
- [Chapter 32: SharePoint List](part-2-sources/32%20-%20SharePoint%20List.md): list rows replicated to Delta tables and document libraries exposed as shortcuts.
- [Chapter 33: Dataverse Link to Fabric](part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md): the Dataverse-managed replica, low-latency sync and moving existing links with Migrate now.
- [Chapter 34: Dynamics 365 Business Central](part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md): Business Central's built-in publisher to an open mirrored database.

## Part 3: Open Mirroring

- [Chapter 35: What Open Mirroring Is and When to Use It](part-3-open-mirroring/35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md): the contract, who does what, and when another route fits better.
- [Chapter 36: Use Cases and Patterns](part-3-open-mirroring/36%20-%20Use%20Cases%20and%20Patterns.md): legacy databases, SaaS applications, files, IoT data and ISV connectors.
- [Chapter 37: Quick Start: Your First Open Mirrored Table](part-3-open-mirroring/37%20-%20Quick%20Start%20-%20Your%20First%20Open%20Mirrored%20Table.md): a portal smoke test and a short Python publisher, end to end.
- [Chapter 38: The Landing-Zone Contract](part-3-open-mirroring/38%20-%20The%20Landing-Zone%20Contract.md): file formats, folder layout, `_metadata.json`, row markers, sequence numbers and table rebuilds.
- [Chapter 39: Building a Reliable Publisher](part-3-open-mirroring/39%20-%20Building%20a%20Reliable%20Publisher.md): ordering, idempotency, checkpoints, retries, deletes, schema changes and monitoring, as one checklist.
- [Chapter 40: Tools, SDK and APIs](part-3-open-mirroring/40%20-%20Tools%2C%20SDK%20and%20APIs.md): the REST calls, the Microsoft Python SDK and the Fabric Toolbox samples.
- [Chapter 41: Troubleshooting Open Mirroring](part-3-open-mirroring/41%20-%20Troubleshooting%20Open%20Mirroring.md): a symptom index that leads from what monitoring shows to the fix.
- [Chapter 42: Open-Source Project Profiles](part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md): public publishers and test tools, each profiled with the same template.
- [Chapter 43: Choosing a Solution](part-3-open-mirroring/43%20-%20Choosing%20a%20Solution.md): build, adopt or buy, with comparison tables, licences and acceptance tests.

## Appendices

- [Appendix A: Supported Sources, Which Chapter, and Glossary](appendix/source-matrix.md): the status of every source, a guide to the chapter you need, and the glossary.
- [Appendix B: Data Gateway Reference](appendix/gateway-reference.md): which gateway each source needs, and the requirements for each kind of gateway.

## About the repository

- [Changelog](../CHANGELOG.md): the full history of changes to the book.
- [Credits](../CREDITS.md): image sources and licences.
- [Contributing](../CONTRIBUTING.md): how to report an error or propose a change.
