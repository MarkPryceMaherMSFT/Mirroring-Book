# Chapter 34: Dynamics 365 Business Central

> **Part 2: Source Guides**
>
> **Purpose:** Connect Business Central online to an open mirrored database, choose companies and tables, and run synchronisation from Business Central.

**Part index:** [Chapters in Part 2](readme.md)

Business Central online can mirror selected companies and tables into Fabric. Use it when API-based report refreshes are slow or throttled, or to combine Business Central data with other data in Fabric. You set it up and run it inside Business Central; Fabric hosts the destination.

## At a glance

| Item | Detail |
| --- | --- |
| Status | Public preview (production-ready; [supplemental terms apply](https://go.microsoft.com/fwlink/?linkid=2189520)) |
| Mirroring type | Application-managed Open Mirroring publisher |
| How data moves | Push: Business Central exports a snapshot, then changes on a schedule, to an open mirrored database |
| Gateway | Not needed |
| Publishing identity | Microsoft's Dynamics 365 Business Central Fabric Export app, as a service principal in your tenant with workspace Contributor |
| Key limits | Online 29.1 or later; up to 1,000 tables; no FlowFields, BLOBs or record filters |
| Last verified | 5 December 2026 |

## How it works

Business Central is an application-managed Open Mirroring publisher. Fabric provides an open mirrored database. Business Central writes snapshots and changes to its landing zone, and Fabric merges them into Delta tables (see [What Open Mirroring Is and When to Use It](../part-3-open-mirroring/35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md)).

![Business Central's replication service exports selected companies and tables to an open mirrored database's landing zone; Fabric applies the changes to Delta tables that the SQL analytics endpoint, Spark and Power BI read.](../assets/diagrams/edition-2/business-central-publisher.png)

*Figure 34.1: Business Central publishes; Fabric's Open Mirroring engine applies the changes. [Editable Excalidraw source](../assets/diagrams/edition-2/business-central-publisher.excalidraw). [SVG](../assets/diagrams/edition-2/business-central-publisher.svg).*

- Business Central is not in Fabric's source list: create the open mirrored database first, then point Business Central at it.
- Exports are platform operations, not API reads of your tables. Your own calls to the extension's APIs still count against API limits.
- Each run records start and end watermarks per company and table. Microsoft does not describe consistency across tables, so check each table's latest run before you join tables.
- Per-company tables land in one Fabric table with a company column; shared tables land once.
- Data goes to the `BusinessCentral` schema and logs to `BusinessCentral_log` by default.
- Default names turn any character other than a letter, digit or underscore into an underscore, and table names are lower case.

For Dynamics 365 apps built on Dataverse, see [Dataverse Link to Fabric](33%20-%20Dataverse%20Link%20to%20Fabric.md).

## Before you start

- **Business Central online 29.1 or later**, with the [Business Central Mirroring to Fabric](https://marketplace.microsoft.com/en-za/product/pubid.microsoftdynsmb%7caid.bc_mirroring_fabric%7cpappid.11c0c133-baf4-4e23-8e14-4ba647f86804) extension. Check the installed extension version's compatibility. Some Microsoft articles still use the name **Microsoft Fabric Mirroring (Preview)**; older guidance for 29.0 and a customer-created app and secret does not match the [current setup](https://learn.microsoft.com/dynamics365/business-central/admin-set-up-fabric-mirroring).
- **Online only.** On-premises and Docker environments are not supported, so test in an online sandbox. For an on-premises database, SQL Server mirroring copies the physical tables, not this multicompany schema (see [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md)).
- **An active Fabric capacity** or a supported trial. A paused or deleted capacity stops replication.
- **One Microsoft Entra tenant** for Business Central and the workspace. Across tenants, mirror in each one and share with OneLake external data sharing.
- **One mirrored database per environment.**
- The tenant setting **Service principals can call Fabric public APIs** must allow the Fabric Export service principal.
- **FlowFields and BLOB fields** are not mirrored, so list the ones your reports need.

| Owner | Prepares |
| --- | --- |
| Business Central administrator | The extension and the **MS Fabric Mirroring - Admin** permission set |
| Microsoft Entra administrator | The service principal (Application Administrator or Cloud Application Administrator) |
| Fabric workspace Member or Admin | Workspace access for the service principal |
| Data owner | Approval of companies, tables, the logging schema and Fabric access |

Give other users **MS Fabric Mirroring - Activate** (packages) or **MS Fabric Mirroring - Read** (monitoring). None of these permission sets grants access in Fabric.

## Network

Business Central online publishes to Fabric service to service with no customer-managed gateway. The Open Mirroring destination supports [tenant-level](https://learn.microsoft.com/fabric/security/security-private-links-overview#mirrored-database) and [workspace-level](https://learn.microsoft.com/fabric/security/security-workspace-level-private-links-support#mirrored-database-support) Private Link. When public inbound access is blocked, the publisher must write through the private link, using the workspace FQDN for a workspace-level link. The Business Central setup guide does not document how its managed publisher can use that route. Confirm support before planning a restricted destination; support for the Fabric item is not proof that the Business Central publisher can reach it.

## Set up

### Step 1: Create the open mirrored database

In the destination workspace, select **+ New item** (or **Create**), then **Mirrored Database**. Name it, select **Create** and wait until Fabric finishes. Leave its landing zone empty, because Business Central owns it.

### Step 2: Create the Fabric Export service principal

Microsoft owns the **Dynamics 365 Business Central Fabric Export** app (application ID `dcc80069-ba40-4ad9-ba8c-60001cea3497`); you only create its service principal in your tenant, with no secret. As an Application Administrator or Cloud Application Administrator, run this in Azure Cloud Shell (Bash), signed in to the Business Central tenant. It reuses an existing service principal and stops if a CLI request fails:

```bash
set -euo pipefail

APP_ID="dcc80069-ba40-4ad9-ba8c-60001cea3497"
SP_ID=$(az ad sp list --filter "appId eq '$APP_ID'" --query "[0].id" -o tsv)
[ -z "$SP_ID" ] && SP_ID=$(az ad sp create --id "$APP_ID" --query id -o tsv)
[ -n "$SP_ID" ] || { echo "No service principal Object ID returned." >&2; exit 1; }
echo "Principal ID: $SP_ID"
```

The printed value is the tenant-specific Object ID. You can also find it under **Microsoft Entra admin center → Enterprise applications** after clearing the **Application type** filter.

### Step 3: Grant workspace access

Give the service principal at least **Contributor** on the workspace, either:

- **In Fabric:** as Member or Admin, use **Manage access → Add people or groups** to add **Dynamics 365 Business Central Fabric Export** as **Contributor**. Leave **Principal ID** blank in Business Central.
- **From Business Central:** enter the Object ID as **Principal ID** and use **Add to workspace** in Step 4. If that fails, use the Fabric route.

An existing Contributor, Member or Admin role is enough; Viewer is not. Contributor covers the whole workspace, so keep unrelated items out of it.

### Step 4: Connect Business Central

1. Select **Search (Alt+Q)**, then **Assisted Setup**, then **Connect to Microsoft Fabric (Preview)**.
2. **Authentication:** enter the Object ID as **Principal ID** only if you will use **Add to workspace**.
3. **Fabric Workspace:** select the workspace. An administrator must approve the **Microsoft Fabric Mirroring - Open Mirroring** privacy notice; it can also appear during lookups.
4. **Grant Workspace Access:** select **Add to workspace** unless access is granted.
5. **Fabric Open Mirroring Database:** select the database from Step 1.
6. **Synchronization Options:** select **Connect to Fabric** to request background setup.
7. **Select companies** (at least one, enabled) and **Select tables** (at least one).
8. Select **Finish**. This closes the guide but does not start synchronisation.

If you need other schema names, change **Fabric Data Namespace** or **Fabric Logging Namespace** on the setup page before setup completes.

### Step 5: Start synchronisation

On **Microsoft Fabric Mirroring Setup (Preview)**, select **Refresh page** until **Setup Complete** is selected, then select **Start synchronization**. The first run copies every eligible record and can take several hours, so start large initial syncs outside business hours.

## Verify

![Six numbered checkpoints: prepare an empty open mirrored database; approve companies and tables; connect and wait for Setup Complete; start synchronisation; Fabric builds Delta tables; accept the result with key, company and reader checks.](../assets/diagrams/edition-2/business-central-acceptance.png)

*Figure 34.2: Finish, Setup Complete, Export Enabled and a current table are different checkpoints. Editable source: [Excalidraw](../assets/diagrams/edition-2/business-central-acceptance.excalidraw). [SVG](../assets/diagrams/edition-2/business-central-acceptance.svg).*

1. On the setup page, check the destination, namespaces and **Setup Complete**. **Export Enabled** is a read-only status, not proof that any table is current. **Test connection** only checks access to the Fabric workspace-list API.
2. Open **Monitoring → Fabric Synchronization Overview**, select the first run and then **Details**. Check the counts for each company and table, and select **Show rows with no changes**, because rows with errors can have zero counts.
3. In Fabric, open the mirrored database's **Monitor replication** and check each table's state, rows replicated and last completed time.
4. In the SQL analytics endpoint, compare per-company counts with Business Central, using your endpoint's table and company column names:

```sql
SELECT TOP (10) *
FROM [BusinessCentral].[<table_name>];

SELECT [<company_column>], COUNT(*) AS row_count
FROM [BusinessCentral].[<table_name>]
GROUP BY [<company_column>];
```

1. In a sandbox company, insert, modify and delete a record. After the next run (five minutes by default, plus Fabric processing), check each change in the endpoint.

## Limits and data types

| Area | Limit |
| --- | --- |
| Environment | Online 29.1 or later; one mirrored database per environment; one tenant |
| Tables | Up to 1,000 across manual selections and active packages; a table selected more than once counts once |
| Eligible tables | Normal tables that pass validation, including extension tables; not external, linked, virtual or some sensitive system tables |
| Fields | Whole tables only; FlowFields and BLOB fields are not mirrored |
| Rows | No record filters or date ranges |
| Schedule | One **Minutes Between Exports** interval (default five minutes) for all tables |
| Deletes | A matching delete removes the row from the current result, not necessarily the underlying files. Mirroring is not a backup |

Rebuild the FlowFields you need in your semantic model or transformation layer.

Schema changes follow Open Mirroring rules (see [The Landing-Zone Contract](../part-3-open-mirroring/38%20-%20The%20Landing-Zone%20Contract.md)). An added field becomes a new column. A removed field keeps its column, with values cleared. A changed data type stops replication for that table until the destination table is rebuilt and reloaded. Review the results after every upgrade or extension update.

## Operate

### Choose companies and tables

- **Configuration → Companies:** add companies. Clear **Enabled** to skip one without losing its settings.
- **Configuration → Tables:** add tables, and set each **Fabric Schema Type** to data or logging.
- **Configuration packages** add curated sets; the built-in **MS-STD** package lists 256 standard tables. **Activate** adds a package's tables, and **Deactivate** removes those that nothing else selects. **Reapply** adds missing tables but never removes stale ones, so deactivate and activate to align fully. Package-owned tables cannot be removed one at a time.

Your own packages are JSON files (code, description, version and table IDs) imported from **Configuration → Import/Export Configuration**. Raise the version for each change, because an import with the same code and version changes nothing. Importing a new definition for an active package can release tables omitted from it; a manual selection or another active package can keep them selected.

### Control synchronisation

| Control | Effect |
| --- | --- |
| **Minutes Between Exports** | Interval between runs; five minutes by default; changes apply from the next run |
| **Max Consecutive Failed Runs** | 1 to 5 failures (default 2) before synchronisation stops |
| **Start synchronization** | Starts recurring exports; never overlaps an active run |
| **Stop synchronization** | Cancels the current run and pauses, keeping the connection and state |
| **Reset** | Removes the connection, resets watermarks and deletes run history; not a pause |
| **Reset table** | Sends a full snapshot of one table on the next run |

- Actions run in the background, so select **Refresh page** and check the overview.
- To change the destination, save any diagnostics and use **Reset**; you cannot change it while **Export Enabled** is on.
- To retire a mirror, use **Reset** to clear the Business Central configuration. **Stop synchronization**, **Reset** and deletion of the Business Central environment do not remove the Fabric item or its data. If you need to remove that copy, review downstream dependencies and delete the mirrored database separately in Fabric.
- Do not stop and start the mirrored database in Fabric to refresh data, or touch its landing zone (see [Troubleshooting Open Mirroring](../part-3-open-mirroring/41%20-%20Troubleshooting%20Open%20Mirroring.md)).

### Request a new snapshot for one table

1. Select **Stop synchronization** if a run is active, and wait until it stops.
2. In **Configuration → Tables**, select the table and then **Reset table**.
3. Select **Start synchronization** and check the next run's details.

The connection, credentials and history are kept.

### Reset the connection after an update or failed setup

Use this, not **Reset**, when **Setup Complete** never turns on, every run is a full export, or option fields have a value but no text. It usually follows an extension update or a failed setup.

1. Select **Stop synchronization** if a run is active.
2. Select **Connect to Fabric** again, for the same open mirrored database.
3. Select **Refresh page** until **Setup Complete** is selected, which can take up to 10 minutes.
4. Select **Start synchronization** and check the first run.

Authentication is unchanged. Tables whose schema changed get a snapshot, and the rest continue incrementally.

### Environment changes

- A **copy or point-in-time restore** creates a new database that needs its own mirroring setup.
- **Environment configuration cleanup** clears the destination, authentication and status fields but keeps selections, packages and logs; the original connection stays active. Set up the connection again before you restart.
- **Deleting an environment** leaves its mirrored database in Fabric.

### Monitor

Use **Fabric Synchronization Overview** for runs and **Details** for company and table results with watermarks. The **Errors** view filters on error text, not run state. You can mirror the logs for reports in Fabric; the default logging schema is `BusinessCentral_log`. **Monitor replication** covers Fabric ingestion, not the Business Central export (see [Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md)). The extension's read-only monitoring APIs use publisher `microsoft`, group `fabric` and version `v1.0`:

| Entity set | Returns |
| --- | --- |
| `fabricExportRuns` | Run IDs, operation types, states, start and end times, errors |
| `fabricExportDetails` | Company and table results, export types, change counts, watermarks, errors |

`fabricExportDetails` has no run ID, so use **Details** in Business Central for one run's results.

### Security, cost and support

Business Central permission sets and security filters do not apply in Fabric. Secure the workspace, OneLake, SQL analytics endpoint and semantic models there, including the logging schema. There is no secret to rotate.

Business Central does not charge an extra fee for mirroring. On provisioned Fabric capacity, core replication compute is free and eligible storage is included up to the capacity's allowance. Queries and direct OneLake reads are billed as usual, as is storage above the allowance or while the capacity is paused. See [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md).

Take configuration and export problems to Business Central support, and mirrored database, capacity or replication problems to Fabric support. Include the time, run ID, company, table and error message.

## Troubleshoot

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| "Failed to acquire a Microsoft Fabric API token" | No service principal or workspace access, application ID used, or two tenants | Check each; see the run details |
| No access token, and the Fabric Export app shows no grantable permissions | Outdated extension | Update the extension and rerun setup; if already syncing, [reset the connection](#reset-the-connection-after-an-update-or-failed-setup) |
| No workspaces in the lookup | No access or consent, or no service principal | Check the user's access and the service principal |
| Fabric rejects service principal access | Tenant setting or workspace role | Check the tenant setting, its security group and the role |
| Principal ID missing or rejected | Application ID entered | Enter the Object ID, or grant access in Fabric |
| A second connection request is rejected | Duplicate-request protection | Wait up to 15 minutes |
| Wizard finished but nothing synchronises | **Finish** only closes the guide | Select **Start synchronization** after **Setup Complete** |
| Setup Complete never set, every run full, or option text empty | Extension update or failed setup | [Reset the connection](#reset-the-connection-after-an-update-or-failed-setup) |
| Synchronisation stopped after failures | **Max Consecutive Failed Runs** reached | Fix the error, then select **Start synchronization** |
| Export reported but no data in Fabric | Capacity paused or deleted, or Fabric processing | Check **Monitor replication** and the capacity |
| A table error seems to be missing | Zero-change rows are hidden | Select **Show rows with no changes** |
| A table stops after a field type change | Incompatible destination schema | Plan the rebuild with Business Central support; **Reset table** alone will not fix it |

## Further reading

- [Data mirroring to Microsoft Fabric from Business Central](https://learn.microsoft.com/dynamics365/business-central/admin-fabric)
- [Set up data mirroring from Business Central to Microsoft Fabric](https://learn.microsoft.com/dynamics365/business-central/admin-set-up-fabric-mirroring)
- [Manage Business Central data synchronization with Microsoft Fabric](https://learn.microsoft.com/dynamics365/business-central/admin-manage-fabric-export)
- [Monitor and troubleshoot Business Central synchronization with Microsoft Fabric](https://learn.microsoft.com/dynamics365/business-central/admin-monitor-fabric-export)
- [FAQ about mirroring Business Central data to Microsoft Fabric](https://learn.microsoft.com/dynamics365/business-central/fabric-faq)
- [Business Central data extraction methods compared](https://learn.microsoft.com/dynamics365/business-central/dev-itpro/developer/devenv-extract-data)
- [What Open Mirroring Is and When to Use It](../part-3-open-mirroring/35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 33: Dataverse Link to Fabric](33%20-%20Dataverse%20Link%20to%20Fabric.md) | **Next:** [Chapter 35: What Open Mirroring Is and When to Use It](../part-3-open-mirroring/35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md)
