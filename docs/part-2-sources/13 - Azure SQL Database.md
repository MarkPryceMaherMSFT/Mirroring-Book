# Chapter 13: Azure SQL Database

> **Part 2: Source Guides**
>
> **Purpose:** Use this chapter to mirror an Azure SQL Database into Fabric: plan the server identity, permissions and network route, set the mirror up, and keep it healthy.

**Part index:** [Chapters in Part 2](readme.md)

Azure SQL Database is Microsoft's fully managed relational database service, built on the SQL Server engine. Mirroring copies a database's tables into OneLake as Delta tables and keeps them current, so you can analyse operational data without building pipelines. The engine publishes its own changes, so there is no CDC to manage.

## At a glance

| Item | Detail |
| --- | --- |
| Status | [GA](https://blog.fabric.microsoft.com/en-us/blog/announcing-mirroring-azure-sql-database-in-fabric-now-generally-available-ga) |
| Mirroring type | Database mirroring |
| How data moves | Push: the database's change feed publishes the snapshot and every change to the OneLake landing zone |
| Gateway | Not needed if Fabric can reach the server's public endpoint; for private access, a VNet data gateway or an on-premises data gateway (standard mode) |
| Publishing identity | The logical server's system-assigned managed identity (SAMI), or a user-assigned managed identity (UAMI) in preview |
| Key limits | 1,000 tables per mirror; no CDC or Azure Synapse Link on the database; DTU tiers below 100 DTUs are not supported |
| Last verified | 5 December 2026 |

## How it works

The database engine publishes the initial snapshot and every committed change to a landing zone in OneLake, signing in as the logical server's managed identity. Fabric's replicator merges those files into Delta tables, which you query through the SQL analytics endpoint, Spark or Power BI. This change feed is built into the engine. It is not the CDC feature you turn on yourself, and a database that already uses CDC or Azure Synapse Link for SQL cannot be mirrored.

![Vertical flow. Azure SQL Database, the change-feed publisher with its primary managed identity, publishes snapshot and change files to the OneLake landing zone. The Fabric replicator reads them and applies the changes to managed Delta tables, which feed the SQL analytics endpoint, Spark notebooks and Power BI.](../assets/diagrams/chapter-11/diagram-01.png)

*Figure 13.1: Azure SQL Database mirroring data flow.*

Two network paths must both work. Fabric connects in to the server, directly or through a gateway, to sign in, find tables and manage the mirror. The server pushes the data out to OneLake on its own. A gateway carries only the first path, so a green connection test tells you nothing about the second. [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md) compares this design with the other SQL sources.

![Two boxes. First: a Fabric connection reaches the Azure SQL endpoint directly or through a VNet or standard gateway. Second: the Azure SQL engine signs in with its primary SAMI or UAMI and publishes snapshot and change files to the OneLake landing zone for the Fabric replicator; resource instance rules admit the server when OneLake inbound access is restricted.](../assets/diagrams/chapter-11/walkthrough-network-paths.png)

*Figure 13.2: The two network paths to approve. Editable source: [Excalidraw](../assets/diagrams/chapter-11/walkthrough-network-paths.excalidraw).*

Automatic reseed is always on. If mirroring holds the transaction log close to its limit and the [reseed conditions](https://learn.microsoft.com/fabric/mirroring/azure-sql-database-automatic-reseed) are met, the database takes a fresh snapshot to release that log space.

## Before you start

### Owners

| Owner | Before you open the wizard |
| --- | --- |
| Source DBA | Confirm the writable primary, service tier, table list, snapshot window and normal log use. Approve the probe table. |
| Azure administrator | Turn on the server's managed identity. Confirm that the server and the workspace share a Microsoft Entra tenant. |
| Network or gateway administrator | Approve public access or a gateway route. Check private DNS and both network paths. |
| Release owner | Review `.dacpac` and other schema deployments before mirroring starts. |
| Fabric administrator | Turn on the tenant settings in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). |
| Workspace Admin or Member | Create the mirror on an active capacity. A Contributor cannot. |
| Data owner | Approve which data leaves the database, and who can read it in Fabric. |

### Prerequisites

- **Service tier.** All vCore tiers and elastic pools are supported, and DTU tiers from 100 DTUs. DTU Free, Basic and Standard below 100 DTUs are not. The vCore free offer is a vCore tier, so it is supported. See [tier and purchasing model support](https://learn.microsoft.com/fabric/mirroring/azure-sql-database#tier-and-purchasing-model-support).
- **No conflicting features.** CDC, Azure Synapse Link for SQL, delayed durability, a read-only replica, or a mirror of the same database in another workspace blocks mirroring. Do not turn off another team's CDC or Synapse Link just to make the wizard pass; agree a plan with its owners.
- **Same tenant.** The server and the Fabric workspace must be in the same Microsoft Entra tenant. A guest account or an extra workspace role does not make a cross-tenant mirror work.
- **Tenant settings and roles.** Follow the checklist in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md).
- **Schema deployments.** If releases use SqlPackage with `.dacpac` files, they need `/p:DoNotAlterReplicatedObjects=False` to change mirrored tables. Review the generated script in a test environment first.

### Pre-check

Connect straight to the source database, because `USE` cannot switch databases in Azure SQL Database, and run:

```sql
SELECT name, is_read_only, is_cdc_enabled,
       delayed_durability_desc, log_reuse_wait_desc
FROM sys.databases
WHERE database_id = DB_ID();

SELECT s.name AS schema_name, t.name AS table_name
FROM sys.tables AS t
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
WHERE t.is_ms_shipped = 0
ORDER BY s.name, t.name;
```

Stop if `is_read_only` or `is_cdc_enabled` is 1, or if `delayed_durability_desc` is not `DISABLED`. Then run the column and key checks in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md), and compare the results with [Limits and data types](#limits-and-data-types).

## Network

Pick the route for Fabric's inbound connection first:

| Your server | Route for Fabric's connection | What to configure |
| --- | --- | --- |
| Public endpoint that Fabric may reach | No gateway (**None**) | A server firewall rule that admits Fabric |
| Public network access disabled; private endpoint only | VNet data gateway or on-premises data gateway (standard mode) | Private DNS and routing from the gateway's network |
| Associated with a network security perimeter | Either of the above | The rules in [Network security perimeter](#network-security-perimeter) |

Then check these:

- **Allow Azure services and resources to access this server** admits any Azure-hosted client, not just your tenant's. Get security approval before you rely on it. It does not help when public network access is disabled; see [network access controls](https://learn.microsoft.com/azure/azure-sql/database/network-access-controls-overview#allow-azure-services).
- **Private endpoints.** Connect with the normal name, `<server>.database.windows.net`, which must resolve to the private address from the gateway's network. Logins to the private IP address or to `<server>.privatelink.database.windows.net` fail by design.
- **Connection policy.** Microsoft recommends Redirect for private endpoints, which needs ports 1433–65535 open between the gateway's network and the endpoint's virtual network. If you cannot open that range, use Proxy, which slows every connection to the server. Do not use Default with private endpoints. See [Azure Private Link for Azure SQL Database](https://learn.microsoft.com/azure/azure-sql/database/private-endpoint-overview).
- **Restricted OneLake inbound access.** Azure SQL Database is listed for [workspace-level Private Link with public access blocked](https://learn.microsoft.com/fabric/security/security-workspace-level-private-links-support#mirrored-database-support), not the equivalent [tenant-level configuration](https://learn.microsoft.com/fabric/security/security-private-links-overview#mirrored-database). A workspace administrator adds the logical server's Azure resource ID to the workspace's [resource instance rules](https://learn.microsoft.com/fabric/onelake/onelake-manage-inbound-access-trusted-resources) so that the server can publish.
- **Workspace outbound access protection.** Add a [data connection rule](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-mirrored-databases) for the source. A gateway does not bypass it.

A private endpoint or a gateway does not make the server's publishing to OneLake private. Test both paths before the snapshot window.

### Network security perimeter

Skip this section unless the logical server is associated with a network security perimeter. Mirroring through a perimeter is in preview. The rules belong on the perimeter profile associated with the logical server, not on the Fabric workspace. Validate in a development or test environment using transition mode, and check replication before you enforce them.

1. Follow [Network security perimeter for Azure SQL Database](https://learn.microsoft.com/azure/azure-sql/database/network-security-perimeter). Add an inbound rule with source type **Service tags** for `DataFactory`, `PowerBI` and `PowerQueryOnline`. If you use the regional tags `DataFactory.<region>` and `PowerBI.<region>`, include the Fabric home region, the capacity region if it differs, and each region's paired region. Keep `PowerQueryOnline`.
2. After you create the mirror, an administrator runs `EXEC sys.sp_help_change_feed;` in the source database and copies `destination_fqdn`, which looks like `<item-id>.<workspace-id>.<onelake-domain>`. Before configuration, there is no destination to inspect. If setup fails with 22651, take the evaluated FQDN from that error and retry only after the outbound rule is approved. If the procedure returns no `destination_fqdn` column, use the 22651 entry in `sys.dm_change_feed_errors` instead. Do not build it from `destination_location`.
3. Add an outbound rule with destination type **FQDN** for that exact name. The broader `<workspace-id>.<onelake-domain>` covers every mirror in the workspace. Never use a wildcard.
4. Check table freshness in **Monitor replication** and the [perimeter diagnostic logs](https://learn.microsoft.com/azure/private-link/network-security-perimeter-diagnostic-logs) before you switch to enforced mode.

When public network access is **Secured by Perimeter**, the outbound rule applies even in transition mode. Adding an existing mirror's server to an enforced perimeter can stop replication while the portal still looks healthy, so check freshness and `sys.dm_change_feed_errors`. Traffic that arrives through a private endpoint is exempt from the perimeter's inbound rules, but publishing to OneLake still needs the outbound rule.

## Set up

For a quick lab with a public endpoint, the short path is Step 2, Step 3 with SQL authentication, a firewall rule in Step 5, then Steps 6 and 7 and the probe test in [Verify](#verify).

### Step 1: Check the source and agree owners

Agree the owners in [Before you start](#before-you-start), run the pre-check, and record the results. Mirror a recoverable non-production database first. Each mirror covers one database, not every database on the server.

### Step 2: Prepare the publishing identity

1. In the Azure portal, open the logical SQL server, not the database.
2. Select **Security** › **Identity**, set **System assigned managed identity** to **On**, and select **Save**.
3. Check that it is the primary identity with the `sys.dm_server_managed_identities` query in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md), run in `master`. Record its `client_id` and `tenant_id`.

To use a UAMI instead, add it on the same page and make it primary. The query then shows it with `is_primary = 1` and an `identity_type` of `User-assigned`. To move an existing mirror from its SAMI to a UAMI, keep this order: grant the UAMI **Read** and **Write** on the mirrored database, make it primary, and keep the old identity's permissions for at least 15 minutes.

### Step 3: Create the connection principal

Run the SQL authentication or Microsoft Entra scripts in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). Run the `CREATE LOGIN` block in `master`, then open a new connection to the source database for the rest.

The connection can use any of these authentication kinds:

- **Basic:** use the login name, `fabric_login`.
- **Organizational account** or **Service principal:** create a Microsoft Entra server login. These logins are generally available in Azure SQL Database; review their [limitations](https://learn.microsoft.com/azure/azure-sql/database/authentication-azure-ad-logins). A service principal also needs its tenant ID, client ID and secret.
- **Workspace identity:** a workspace administrator [creates the workspace identity](https://learn.microsoft.com/fabric/security/workspace-identity) first. Use its name, not the name of a person.

Then reconnect as the principal and run the permission check from the same chapter.

### Step 4: Prepare change capture

Not needed for this source: the engine manages its own change feed. Make sure CDC and Azure Synapse Link stay off.

### Step 5: Open the network path

1. Copy the server's FQDN from the Azure portal, for example `example.database.windows.net`. Never use an IP address.
2. For public access, add a server firewall rule that lets Fabric in.
3. For private access, set up a VNet data gateway or an on-premises data gateway with the steps in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). From the gateway's network, check that the FQDN resolves to the private address and that an encrypted login to the database works.
4. Add the resource instance rule and the outbound data connection rule if your workspace uses those controls, and the perimeter rules if the server is in a perimeter.

A laptop outside the gateway's network does not test this route. Test from where the gateway runs.

### Step 6: Create a probe table

Create `dbo.MirrorSetupProbe` with the script in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). Connect to the source database first, because the script has no `USE`.

### Step 7: Create and start the mirror

1. In the workspace, select **Create** or **+ New item**, then **Mirrored Azure SQL Database**, and name the item.
2. Under **New sources**, select **Azure SQL Database**, or reuse a connection that you have checked.
3. Enter the **Server** FQDN, the **Database** name and a clear **Connection name**. For the gateway, select **None** on the public route, or your gateway on the private route.
4. Choose the authentication kind from Step 3, then select **Connect**.
5. On **Configure mirroring**, turn off **Mirror all data** for a pilot, and select `dbo.MirrorSetupProbe` and the approved tables. Expand the warnings and record skipped columns.
6. Select **Mirror database**, then open **Monitor replication**.

## Verify

Run the probe test and the SQL analytics endpoint freshness check in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). Then check two things that are specific to this source:

- On the mirrored database, open **Manage permissions**. The logical server's identity must have **Read** and **Write**, and its app ID must match the `client_id` from Step 2.
- If the server is in a network security perimeter, check the perimeter's diagnostic logs for denied traffic.

Record the probe's latency as your baseline, together with the `latency` value from the log-scan query in the same chapter.

## Limits and data types

| Topic | Detail |
| --- | --- |
| Tables | Up to 1,000. **Mirror all data** takes the first 1,000 by schema name, then table name. |
| Primary keys | Not required. An unsupported type in the primary key, or in the clustered-index key when there is no primary key, blocks the table. |
| Skipped columns | `image`, `text`, `ntext`, `xml`, `rowversion` (`timestamp`), `sql_variant`, user-defined types, `geometry`, `geography`, and computed columns, even persisted ones. |
| Blocked tables | Tables with a `json` or `vector` column; views; external, in-memory, graph, clustered columnstore and Always Encrypted tables; temporal and ledger history tables. |
| Blocked key types | In the applicable key above: computed columns, user-defined types, `geometry`, `geography`, `hierarchyid`, `sql_variant`, `timestamp`, `datetime2(7)`, `datetimeoffset(7)`, `time(7)`. |
| Precision and size | `datetime2(7)` keeps six digits and `datetimeoffset` loses its time zone. Large object values over 1 MB are truncated to 1 MB. |
| Schema changes | Adding, dropping, altering or renaming a column, truncating or renaming a table, or adding a nonclustered primary key reseeds that table. Partition switching and primary-key changes are blocked. |
| Replicas | Mirroring reads the primary, never a read replica. |

A non-key `datetime2(7)` column is mirrored with its seventh digit trimmed, but the same type in the primary key blocks the whole table. Omitting an unsupported ordinary column does not let you skip an unsupported key column.

### Tables without a primary key

Azure SQL Database mirrors tables without a primary key. Eligibility depends on the key that identifies the rows:

| Table layout | What to check |
| --- | --- |
| Has a primary key, clustered or not | The primary-key columns |
| No primary key, but a rowstore clustered index, such as a unique clustered index | The clustered-index key columns |
| Heap without a primary key | Neither key restriction applies; check the other table and column limits, then the wizard's warnings |

Mirrors created before support for tables without primary keys arrived in April 2025 do not pick those tables up on their own. With a manual selection, add them to the selection. With **Mirror all data**, the [limitations page](https://learn.microsoft.com/fabric/mirroring/azure-sql-database-limitations#table-level) recommends stopping and starting replication, which reseeds every table. The documented alternative is to create an approved empty test table to trigger discovery, then drop that same table after confirming the inventory refreshed.

## Operate

### Handover

Complete the handover checklist in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). For this source, also record the identity type (SAMI or UAMI) and its client ID, the server firewall and perimeter rules, and any resource instance rule.

### Schema changes and deployments

Most column changes reseed only the affected table, but the reseed rereads the whole table. Schedule large schema changes outside busy hours, and watch the table in **Monitor replication** afterwards. Before a `.dacpac` release, check the generated script for partition switches and primary-key changes, which remain blocked.

### Identity and credentials

Never turn the server identity off and on: the new identity loses the mirror's permission. When you rotate a SQL password or client secret, update the Fabric connection at the same time. When you switch to a UAMI, keep the old identity's permissions for 15 minutes.

### Log use and automatic reseed

Mirroring can hold transaction log truncation until it publishes the changes. If log use passes the threshold while mirroring is holding the log, the database can reseed the mirror to free space, and you cannot turn this protection off. Long transactions, publishing errors and long capacity pauses can all contribute. Use the log-reuse and latency checks in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md), and the [automatic reseed guide](https://learn.microsoft.com/fabric/mirroring/azure-sql-database-automatic-reseed) for the log-space script. Connect directly to the source database instead of using the guide's `USE` statement to switch databases.

### Pauses, restarts and cost

Stopping and starting a mirror reseeds every table. After a capacity pause, select **Resume replication** if the mirror shows **Paused**. On provisioned Fabric capacity, core replication compute is free and eligible storage is included up to the capacity's allowance. Queries, a VNet data gateway and the snapshot load on the source do cost; see [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md).

## Troubleshoot

Start with the change-feed diagnostics in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). Its common-errors table covers the reshare, tenant-setting and Microsoft Entra permission errors. These errors are specific to Azure SQL Database:

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| Error 22651 in `sys.dm_change_feed_errors` | The perimeter blocks publishing to the OneLake destination | Add an outbound FQDN rule for that destination to the server's perimeter profile |
| Error 22652 in `sys.dm_change_feed_errors` | Public network access is **Secured by Perimeter**, but no perimeter is associated | Associate the perimeter, or change the public network access setting |
| `Login failed because the network security perimeter denied inbound access` | The perimeter blocks Fabric's connection | Add the inbound service-tag rule for `DataFactory`, `PowerBI` and `PowerQueryOnline` |
| Replication stops after the server joins a perimeter, but the portal looks healthy | The outbound rule is missing; **Secured by Perimeter** ignores transition mode | Add the outbound FQDN rule, then check freshness |
| Mirroring will not start | CDC or Azure Synapse Link is on | Agree a plan with the feature's owners before you change anything |
| Managed identity error | The server identity is off, or is not primary | Turn it on and make it primary (Step 2) |
| Login fails through a private endpoint | The connection uses the IP address or the `privatelink` name | Use `<server>.database.windows.net` |
| Timeouts through a private endpoint | Redirect needs ports 1433–65535 | Open the range, or switch the server to Proxy |
| A table is missing from the mirror | Not selected, a blocked key type, or an older mirror | Check the selection, the key types and [Tables without a primary key](#tables-without-a-primary-key) |
| The mirror shows **Paused** after a capacity pause | The capacity was paused and resumed | Select **Resume replication** |

## Further reading

- [Tutorial: Configure mirroring from Azure SQL Database](https://learn.microsoft.com/fabric/mirroring/azure-sql-database-tutorial)
- [Mirroring Azure SQL Database overview](https://learn.microsoft.com/fabric/mirroring/azure-sql-database)
- [Limitations of mirroring Azure SQL Database](https://learn.microsoft.com/fabric/mirroring/azure-sql-database-limitations)
- [Troubleshoot mirroring from Azure SQL Database](https://learn.microsoft.com/fabric/mirroring/azure-sql-database-troubleshoot)
- [Secure mirrored Azure SQL Database data, including the network security perimeter](https://learn.microsoft.com/fabric/mirroring/azure-sql-database-how-to-data-security)
- [Mirroring Azure SQL Database FAQ](https://learn.microsoft.com/fabric/mirroring/azure-sql-database-mirroring-faq)
- [Azure Private Link for Azure SQL Database](https://learn.microsoft.com/azure/azure-sql/database/private-endpoint-overview)
- [Microsoft Entra server principals for Azure SQL](https://learn.microsoft.com/azure/azure-sql/database/authentication-azure-ad-logins)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 12: The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md) | **Next:** [Chapter 14: Azure SQL Managed Instance](14%20-%20Azure%20SQL%20Managed%20Instance.md)
