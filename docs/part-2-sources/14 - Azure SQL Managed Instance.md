# Chapter 14: Azure SQL Managed Instance

> **Part 2: Source Guides**
>
> **Purpose:** Use this chapter to mirror an Azure SQL Managed Instance database: check the instance's update policy, then set up the change feed, its identity and its network route.

**Part index:** [Chapters in Part 2](readme.md)

Azure SQL Managed Instance is a fully managed SQL Server instance in Azure, with near-complete compatibility with SQL Server, including SQL Server Agent and cross-database queries. It is a common target for SQL Server workloads that move to Azure. You mirror one database at a time, and the instance's update policy decides how.

## At a glance

| Item | Detail |
| --- | --- |
| Status | [GA](https://blog.fabric.microsoft.com/en-us/blog/announcing-the-general-availability-ga-of-mirroring-for-azure-sql-managed-instance-in-microsoft-fabric) |
| Mirroring type | Database mirroring |
| How data moves | Push on the Always-up-to-date or SQL Server 2025 update policy: the change feed publishes to the OneLake landing zone. Pull through CDC on the SQL Server 2022 policy |
| Gateway | Change feed: not needed for an approved public endpoint, needed for private access. SQL Server 2022 policy: always |
| Publishing identity | The instance's system-assigned managed identity (SAMI) only; none on the SQL Server 2022 policy |
| Key limits | 1,000 tables per mirror; column ALTER and rename blocked while mirrored; no network security perimeter or OneLake resource instance rule |
| Last verified | 5 December 2026 |

## How it works

Your instance's update policy decides the path, so check it first:

- On **Always-up-to-date** or **SQL Server 2025**, create a **Mirrored Azure SQL Managed Instance**. The instance pushes its snapshot and changes to OneLake through its change feed, signing in with its SAMI. This chapter covers that route.
- On **SQL Server 2022**, Fabric pulls changes through CDC and always needs a gateway, even if the instance has a public endpoint. Follow [SQL Server 2016–2022](15%20-%20SQL%20Server%202016%E2%80%932022.md), with the notes in [SQL Server 2022 update policy](#sql-server-2022-update-policy) below.

![Flow diagram. A managed instance branches by update policy: Always-up-to-date or SQL Server 2025 publishes through the change feed with a system-assigned managed identity; SQL Server 2022 uses a CDC reader through a required gateway. Both land files in OneLake, where the Fabric replicator builds Delta tables for the SQL analytics endpoint, Spark and Power BI.](../assets/diagrams/chapter-12/diagram-01.png)

*Figure 14.1: The update policy decides the mirroring path.*

On the change feed, two network paths must work: Fabric's connection in to the instance, and the instance's publishing out to OneLake. A gateway carries only the first. [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md) explains both paths and compares this source with the rest of the family. Automatic reseed is always on: if mirroring holds the transaction log close to its limit and the [reseed conditions](https://learn.microsoft.com/fabric/mirroring/azure-sql-managed-instance-automatic-reseed) are met, the instance takes a fresh snapshot to release that log space.

## Before you start

### Check the update policy

In the Azure portal, open the instance and select **Settings** › **Maintenance and updates**; the **Update policy** field shows the policy. Figure 14.2 shows two of the three policies. From a query window, run:

```sql
SELECT SERVERPROPERTY('ProductUpdateType') AS update_type;
```

`Continuous` means Always-up-to-date. `CU` means SQL Server 2022 or SQL Server 2025, so check the portal or the Azure CLI to tell them apart:

```bash
az sql mi show --name '<instance>' --resource-group '<resource-group>' --query databaseFormat --output tsv
```

Expect `AlwaysUpToDate`, `SqlServer2022` or `SqlServer2025`. A blank or unfamiliar value is not evidence for either connector: stop and confirm the policy in the portal.

New instances created in the portal or with REST API version `2026-08-01-preview` and later default to the SQL Server 2025 policy. PowerShell, the Azure CLI and earlier REST API versions default to SQL Server 2022. Set the policy explicitly in deployments. Do not change it just to mirror: a move off SQL Server 2022 is permanent, and you lose the ability to restore databases to SQL Server 2022 or link the instance with it. See [Update policy in Azure SQL Managed Instance](https://learn.microsoft.com/azure/azure-sql/managed-instance/update-policy).

![Azure portal page for a SQL managed instance, with Maintenance and updates selected in the Settings menu. The Update policy setting offers Always-up-to-date, which is selected, and SQL Server 2022.](../assets/setup/chapter-12/mi-update-policy-existing-instance.png)

*Figure 14.2: Where the portal shows the update policy. Image: Microsoft, from [Update policy in Azure SQL Managed Instance](https://learn.microsoft.com/azure/azure-sql/managed-instance/update-policy), CC BY 4.0.*

| Update policy | Fabric item | Change mechanism | Follow |
| --- | --- | --- | --- |
| Always-up-to-date or SQL Server 2025 | Mirrored Azure SQL Managed Instance | Change feed | This chapter |
| SQL Server 2022 | Mirrored SQL Server database | CDC, always through a gateway | [SQL Server 2016–2022](15%20-%20SQL%20Server%202016%E2%80%932022.md), plus the next section |

### SQL Server 2022 update policy

Follow [SQL Server 2016–2022](15%20-%20SQL%20Server%202016%E2%80%932022.md) for CDC, the connection login, verification and diagnostics. On a managed instance, only these points change:

- Create a **Mirrored SQL Server database** with **SQL Server database** as the source, not the Managed Instance connector.
- Always select a gateway, even if the public endpoint is on. Enter the instance's host name with the port of the endpoint you reach: 1433 for the VNet-local or a private endpoint, or 3342 for the public endpoint and its `.public.` host name.
- SQL Server Agent is part of the managed service. Check that the CDC jobs run; you cannot install anything on the instance's host, so the gateway runs elsewhere.
- Every mirrored table needs a primary key on this route.
- Do not run the change-feed grants, turn on the SAMI or set up Azure Arc for this route.

The rest of this chapter covers the change feed.

### Owners

| Owner | Before you open the wizard |
| --- | --- |
| Managed Instance DBA | Database eligibility, logins and users, table selection, log monitoring, the large-value setting and test writes |
| Azure identity and network administrator | The primary SAMI, endpoints, NSG rules, DNS and private routing |
| Gateway administrator | Gateway setup, connection access and outbound connectivity, when the route uses a gateway |
| Fabric administrator | An active capacity and the tenant settings in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md) |
| Workspace Admin or Member | Creates the mirror; a Contributor cannot |
| Data owner | Approves the mirrored data, and access to the SQL analytics endpoint and OneLake |

### Prerequisites

- All vCore service tiers and instance pools are supported.
- Mirror a writable primary. A readable Managed Instance link replica and geo-disaster-recovery configurations are not supported.
- CDC, transactional replication, delayed durability, or a mirror of the same database in another workspace blocks the change feed. Agree a plan with the owners of any CDC or replication workload before you change it.
- The instance and the Fabric workspace must be in the same Microsoft Entra tenant.

### Pre-check

As an administrator, connect to the instance and run this for the source database:

```sql
USE [<SOURCE_DATABASE>];
SELECT name, is_read_only, is_cdc_enabled, is_published,
       delayed_durability_desc, log_reuse_wait_desc
FROM sys.databases
WHERE database_id = DB_ID();

SELECT s.name AS schema_name, t.name AS table_name
FROM sys.tables AS t
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
WHERE t.is_ms_shipped = 0
ORDER BY s.name, t.name;
```

Stop if `is_read_only`, `is_cdc_enabled` or `is_published` is 1, or if `delayed_durability_desc` is not `DISABLED`. Then run the column and key checks in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md).

## Network

Choose the route for Fabric's connection:

| Instance access | Gateway | What to configure |
| --- | --- | --- |
| Public endpoint (change feed only) | No gateway (**None**) | Public endpoint on, an NSG rule for TCP 3342, and the `.public.` host name |
| Private only: VNet-local endpoint or private endpoint | VNet data gateway or on-premises data gateway (standard mode) | Routing and DNS from the gateway's network to the instance |
| SQL Server 2022 update policy | Always a gateway | Gateway routing and DNS to the chosen endpoint, even when the public endpoint is on |

Managed Instance has no **Allow Azure services** switch. Being in a virtual network does not mean you need a VNet data gateway: an approved public endpoint can use **None**.

For the instance's outbound path and the workspace controls:

- **Workspace-level Private Link.** The instance needs its own private route out to OneLake. Follow the [Managed Instance tutorial's prerequisites](https://learn.microsoft.com/fabric/mirroring/azure-sql-managed-instance-tutorial#prerequisites) to create a [private link service](https://learn.microsoft.com/fabric/security/security-workspace-level-private-links-set-up#step-2-create-the-private-link-service-in-azure) and a [private endpoint](https://learn.microsoft.com/fabric/security/security-workspace-level-private-links-set-up#step-5-create-a-private-endpoint) from the instance's virtual network. A gateway or an inbound private endpoint does not give you that route.
- **Resource instance rules** support `Microsoft.Sql/servers`, not managed instances, so do not rely on them here.
- **Network security perimeters** do not apply to Managed Instance.
- **Workspace outbound access protection.** Add a [data connection rule](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-mirrored-databases) for the source.

### Private endpoint

A Managed Instance private endpoint is different from the instance's VNet-local endpoint and from its public endpoint:

1. Create the private endpoint for resource type `Microsoft.Sql/managedInstances` and target sub-resource `managedInstance`. The instance owner approves it under **Security** › **Private endpoint connections**.
2. It carries TCP 1433 only, not the public port 3342.
3. Set up DNS yourself, with the [same-network or different-network procedure](https://learn.microsoft.com/azure/azure-sql/managed-instance/private-endpoint-overview?view=azuresql-mi#set-up-domain-name-resolution-for-private-endpoint). Registration is not automatic. Do not overwrite the instance's VNet-local DNS records.
4. Connect by host name. Connections to the private IP address fail.
5. The same-network procedure also needs certificate host-name handling. Check that your connection supports it rather than turning off certificate validation.

## Set up

### Step 1: Check the source and agree owners

Record the update policy, agree the owners in [Before you start](#before-you-start), and run the pre-check. Each mirror covers one database, not the whole instance. Start with a recoverable test database and an agreed snapshot window.

### Step 2: Prepare the publishing identity

1. In the Azure portal, open the instance and select **Security** › **Identity**.
2. Turn on **System assigned managed identity**, save, and make sure it is the primary identity.
3. In `master`, run the identity query in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md), and match the client and tenant IDs with Azure.

Managed Instance supports only the SAMI. If you add a user-assigned managed identity, it becomes primary and replication fails. The fix is to remove all user-assigned identities and check that the SAMI is on; agree that first with any workload that uses them. Turning the SAMI off and on creates a new identity, which needs **Read** and **Write** on the mirrored database again.

### Step 3: Create the connection principal

Run the SQL authentication or Microsoft Entra scripts in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). On Managed Instance, you can run `USE [<SOURCE_DATABASE>];` between the two blocks. The connection can use **Basic**, **Organizational account** or **Service principal**, but not workspace identity. For a service principal, enter its tenant ID, client ID and client secret in the Fabric connection. For Microsoft Entra authentication, complete the [Managed Instance Entra prerequisites](https://learn.microsoft.com/azure/azure-sql/database/authentication-aad-configure) first; a Fabric role does not give SQL access.

The [tutorial](https://learn.microsoft.com/fabric/mirroring/azure-sql-managed-instance-tutorial#database-principal-for-fabric) shows the four grants and also recommends database `CONTROL`. The [limitations page](https://learn.microsoft.com/fabric/mirroring/azure-sql-managed-instance-limitations#permissions-in-the-source-database) requires `CONTROL` or `db_owner`. If you pilot the four grants, verify both setup and replication; a grant check alone does not settle the discrepancy. To meet the published requirement, have the DBA approve `CONTROL` in the source database only, never a server role:

```sql
GRANT CONTROL TO [fabric_user];
```

### Step 4: Prepare change capture

The change feed needs no CDC. Check one instance-wide setting if mirrored tables hold large values: the default `max text repl size` allows up to 65,536 bytes in a replicated large-object column. Raise it if your inserts exceed the configured limit.

```sql
SELECT name, value_in_use
FROM sys.configurations
WHERE name = N'max text repl size (B)';
```

To remove the limit, the DBA runs the following, after checking the other replication workloads on the instance. A value of -1 means no limit. Fabric still truncates values over 1 MB. See [Configure the max text repl size option](https://learn.microsoft.com/sql/database-engine/configure-windows/configure-the-max-text-repl-size-server-configuration-option).

```sql
EXEC sp_configure N'max text repl size', -1;
RECONFIGURE;
```

### Step 5: Open the network path

For an approved public endpoint, follow [Configure a public endpoint](https://learn.microsoft.com/azure/azure-sql/managed-instance/public-endpoint-configure):

1. In **Security** › **Networking**, turn on **Public endpoint**.
2. Check the instance's minimum TLS version, and use encrypted connections.
3. In the subnet's network security group, allow inbound TCP 3342 from the `PowerBI` and `DataFactory` service tags, or from the broader `AzureCloud` tag if your security team approves it. Never open the port to the whole internet.
4. Copy the public host name from Azure: `<instance>.public.<dns-zone>.database.windows.net,3342`. Both the `.public.` part and the comma before the port matter.

For private access, set up a gateway with the steps in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). A VNet data gateway needs its own delegated subnet, never the instance's subnet. Test DNS and an encrypted login from the gateway's network, and give the mirror creator access to the gateway. If the gateway does not appear in the picker, check access and region before you suspect SQL.

### Step 6: Create a probe table

Run `USE [<SOURCE_DATABASE>];`, then create `dbo.MirrorSetupProbe` with the script in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md).

### Step 7: Create and start the mirror

1. In the workspace, select **Create** or **+ New item**, then **Mirrored Azure SQL Managed Instance**.
2. Under **New sources**, select **Azure SQL Managed Instance**. An existing connection of the generic **SQL Server** type does not work here.
3. Enter the **Server**, the **Database** and a clear **Connection name**. Select **None** on the public route, or your gateway.
4. Choose **Basic**, **Organizational account** or **Service principal**, then **Connect**. **Basic** takes the login name.
5. On **Configure mirroring**, turn off **Mirror all data** for a pilot, and select `dbo.MirrorSetupProbe` and the approved tables. Check every warning icon.
6. Name the item, select **Create mirrored database**, and open **Monitor replication**.

## Verify

Run the probe test and the SQL analytics endpoint freshness check in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). Then open **Manage permissions** on the mirrored database. The instance must have **Read** and **Write**, and its app ID must match the SAMI. If the grant is missing, find the SAMI and match its ID before granting access. The [repair guide](https://learn.microsoft.com/fabric/mirroring/azure-sql-managed-instance-troubleshoot#sami-permissions) uses the instance's public endpoint as a lookup name, not as a reason to enable public network access.

## Limits and data types

| Topic | Detail |
| --- | --- |
| Tables | Up to 1,000. **Mirror all data** takes the first 1,000 by schema name, then table name. |
| Primary keys | Not required on the change feed. Unsupported types in the primary key, or in the clustered index when there is none, block the table. |
| Columns and tables | Computed columns are skipped. Tables with `json` columns, and Always Encrypted, in-memory, graph, external, history and clustered columnstore tables, are not mirrored. Check the Managed Instance list for column types. |
| Views | Views and materialised views are not mirrored. |
| Schema changes | Supported DDL reseeds the table. Partition switching, primary-key changes, `ALTER COLUMN` and column renames with `sp_rename` are blocked while mirrored. |
| Large values | Values over 1 MB are truncated. Inserts over 65,536 bytes also need a larger `max text repl size`. |
| Precision | `datetime2(7)` keeps six digits, and `datetimeoffset` loses its time zone. |
| Instance objects | Only table data is mirrored; logins, SQL Server Agent jobs and linked servers are not. |
| Lifecycle | Renaming a mirrored database breaks monitoring, and database copy and move have restrictions. Geo-disaster-recovery configurations and readable Managed Instance link replicas are not supported. |

The current Managed Instance mirroring limitations do not specify `vector` support. Confirm that separately before selecting tables with `vector` columns; engine support alone does not establish mirroring support.

Support for tables without primary keys arrived in May 2025 for the change-feed route. For an older mirror, add eligible tables to a manual selection, or follow the [discovery guidance for **Mirror all data**](https://learn.microsoft.com/fabric/mirroring/azure-sql-managed-instance-limitations#table-level). A stop and start reseeds every table.

## Operate

### Handover

Complete the handover checklist in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). Also record the update policy, so that the next operator picks the right diagnostics, and the SAMI's client ID.

### Column changes

`ALTER COLUMN` and column renames are blocked while a table is mirrored. Agree how you will handle them before go-live, and rehearse the procedure on a non-production instance.

### Identity and credentials

Keep the SAMI primary and never toggle it. Before anyone adds a user-assigned identity to the instance, remember that it would become primary and stop replication. When you rotate a SQL password or client secret, update the Fabric connection at the same time.

### Log use and automatic reseed

Mirroring holds the transaction log until changes reach OneLake, and the instance reseeds the database if log use passes a threshold. Long transactions and publishing failures are the usual causes. Use the log-reuse and latency checks in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md).

### Capacity pauses and restarts

After a capacity pause, select **Resume replication** if the mirror offers it, and check that **Last completed** moves. The [Managed Instance limitations](https://learn.microsoft.com/fabric/mirroring/azure-sql-managed-instance-limitations#mirrored-item-limitations) warn that a manual restart can be needed with no warning in the portal. If resuming does not work, plan the restart as a full reseed.

## Troubleshoot

Start with the change-feed diagnostics and common errors in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). These are specific to Managed Instance:

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| The public endpoint times out | Endpoint off, wrong host name or port, or no NSG rule | Use the `.public.` host name with `,3342`, and check the NSG rule |
| Login through a private endpoint fails | Connecting by IP address, or DNS not set up | Use the host name and set up private DNS |
| Replication fails after a user-assigned identity was added | The new identity became primary | Remove all user-assigned identities and check that the SAMI is on |
| Replication fails after the SAMI was turned off and on | The new identity has no grant | Grant **Read** and **Write** in **Manage permissions** |
| An existing **SQL Server** connection is rejected | That generic connection type does not work with this connector | Create a new **Azure SQL Managed Instance** connection |
| Permission error with the four grants | The four grants may be insufficient | Confirm the missing permission; use the approved database-scoped grant in Step 3 |
| CDC setup fails although the public endpoint works | SQL Server 2022 policy without a gateway, or with the Managed Instance connector | Use **Mirrored SQL Server database** with a gateway |
| Large values missing or cut short | `max text repl size` too small, or values over 1 MB | Raise the setting, and plan for the 1 MB limit |
| The gateway is missing from the picker | No access to it, or a different region | Grant access and check the gateway's region |
| Workspace deleted, but the instance still publishes | The change feed stayed on | Follow the orphaned-feed cleanup in the family chapter; check for other feed users first |

## Further reading

- [Tutorial: Configure mirroring from Azure SQL Managed Instance](https://learn.microsoft.com/fabric/mirroring/azure-sql-managed-instance-tutorial)
- [Mirroring Azure SQL Managed Instance overview](https://learn.microsoft.com/fabric/mirroring/azure-sql-managed-instance)
- [Limitations of mirroring Azure SQL Managed Instance](https://learn.microsoft.com/fabric/mirroring/azure-sql-managed-instance-limitations)
- [Troubleshoot mirroring from Azure SQL Managed Instance](https://learn.microsoft.com/fabric/mirroring/azure-sql-managed-instance-troubleshoot)
- [Update policy in Azure SQL Managed Instance](https://learn.microsoft.com/azure/azure-sql/managed-instance/update-policy)
- [Azure Private Link for Azure SQL Managed Instance](https://learn.microsoft.com/azure/azure-sql/managed-instance/private-endpoint-overview?view=azuresql-mi)
- [Configure a public endpoint in Azure SQL Managed Instance](https://learn.microsoft.com/azure/azure-sql/managed-instance/public-endpoint-configure)
- [Configure the max text repl size option](https://learn.microsoft.com/sql/database-engine/configure-windows/configure-the-max-text-repl-size-server-configuration-option)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 13: Azure SQL Database](13%20-%20Azure%20SQL%20Database.md) | **Next:** [Chapter 15: SQL Server 2016–2022](15%20-%20SQL%20Server%202016%E2%80%932022.md)
