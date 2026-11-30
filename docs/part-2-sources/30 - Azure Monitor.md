# Chapter 30: Azure Monitor

> **Part 2: Source Guides**
>
> **Purpose:** Query Log Analytics tables in Fabric with Mirror Azure Monitor, next to business data and without an export pipeline.

**Part index:** [Chapters in Part 2](readme.md)

Azure Monitor collects telemetry from Azure resources and applications and keeps logs in Log Analytics workspaces. Mirror Azure Monitor exposes selected Log Analytics tables to Eventhouse, Spark and Power BI without copying them. It belongs to the catalog federation family; [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) covers the shared ideas.

## At a glance

| Item | Detail |
| --- | --- |
| Status | GA announced (November 2026); setup guides still labelled Preview |
| Mirroring type | Metadata mirroring (catalog federation) |
| How data moves | Shortcuts: Fabric reads Log Analytics' own Delta Parquet storage; nothing is copied |
| Gateway | Not supported: Fabric connects over public endpoints |
| Publishing identity | Not applicable: the connection uses workspace identity, a service principal or an organizational account |
| Key limits | About 500 tables per item; new data only, no backfill; `_ResourceId`, `_SubscriptionId` and `Type` columns missing |
| Last verified | 27 November 2026 |

## How it works

Log Analytics already stores every table as Delta Parquet files. A **Mirrored Azure Monitor** item holds OneLake shortcuts to those files for the tables you select, so there is no export, pipeline or second copy. Azure Monitor ingestion and retention carry on as before.

![Log Analytics Delta Parquet storage connects through a Fabric connection to a read-only mirrored Azure Monitor item, which feeds an Eventhouse endpoint, Eventhouse shortcuts and a Lakehouse shortcut](../assets/diagrams/chapter-15/diagram-01.png)

*Figure 30.1: Three access paths read the same Log Analytics storage.*

Creating the item also creates an **Eventhouse endpoint**, a KQL database over the selected tables. This source has no SQL analytics endpoint. Three access paths read the same data:

- **Eventhouse endpoint:** KQL queries over the mirrored tables.
- **Eventhouse shortcuts:** add the tables to an existing Eventhouse for Real-Time Dashboards, alerts and joins with business data. Microsoft calls this the primary access path.
- **Lakehouse shortcuts:** Spark notebooks, Power BI semantic models and batch analytics.

Latency in Fabric follows Azure Monitor latency, so new data appears in minutes. After you create the item, allow about 15 minutes before its tables are queryable; there is no formal SLA. All Logs table plans are supported: Analytics, Basic and Auxiliary.

### Mirroring, export or streaming?

| Option | Copies data? | Use it when |
| --- | --- | --- |
| Mirror Azure Monitor | No | You want Fabric to query Log Analytics tables in place |
| Log Analytics data export | Yes, to a storage account or event hub | You need a copy outside Azure Monitor with its own retention |
| Data export to Event Hubs, then Eventstream | Yes, into an Eventhouse | You need record-by-record stream processing in Fabric |

The data collection rule feature **Send data to a Fabric destination** has been retired. Use mirroring or data export instead.

## Before you start

| Owner | Prepare |
| --- | --- |
| Log Analytics admin | The **Workspace ID** (a GUID) from the workspace's **Overview** page, and its tenant |
| Azure access admin | The connection-creation role on the workspace (Step 1) |
| Fabric admin | Capacity or a trial; a workspace other than My workspace; the **Mirrored catalog item** tenant setting |
| Data owner | Approval for a new access path: table-level protection and row or column security do not carry over |

Choose a pilot table that is receiving data now, such as `Heartbeat` or `AppRequests`. Only tables with recent ingestion appear in the picker, and a new custom table must receive records first. This query, run in Log Analytics, lists tables that received data in the last hour:

```kusto
union withsource = TableName *
| where TimeGenerated > ago(1h)
| summarize Records = count(), Latest = max(TimeGenerated) by TableName
| order by Latest desc
```

## Network

- **No gateway or export destination.** Fabric connects directly to Azure Monitor, which manages the storage path. There is no gateway, storage account or key to set up.
- **No private-network option.** Fabric reaches Azure Monitor and its storage over public endpoints. If an Azure Monitor Private Link Scope (AMPLS) locks your workspace down, check with Microsoft before you onboard. Do not open the workspace to public access just to test.
- **Fabric private link.** Workspace private link is not listed as supported for mirrored Azure Monitor items.
- **Outbound access protection** is supported (in preview). A workspace admin allows the Azure Monitor connection type in the data connection rules. Endpoint exceptions are not supported, and the underlying storage needs no rule of its own.
- **Regions.** Reads work across regions, but egress charges may apply.

## Set up

### Step 1: Grant the connection-creation role

Creating a connection needs three actions on the source Log Analytics workspace. The built-in Owner, User Access Administrator and Role Based Access Control Administrator roles include them; Fabric workspace Admin or Contributor does not. For a narrower custom role, save this as `fabric-azmon-role.json`:

```json
{
  "Name": "Fabric Mirror Azure Monitor connection creator",
  "IsCustom": true,
  "Description": "Create Fabric connections to a Log Analytics workspace for Mirror Azure Monitor.",
  "Actions": [
    "Microsoft.Authorization/roleAssignments/write",
    "Microsoft.OperationalInsights/workspaces/query/read",
    "Microsoft.OperationalInsights/workspaces/read"
  ],
  "NotActions": [],
  "DataActions": [],
  "NotDataActions": [],
  "AssignableScopes": [
    "/subscriptions/<subscription-id>/resourceGroups/<resource-group>"
  ]
}
```

Create the role, then assign it on the Log Analytics workspace itself:

```bash
az role definition create --role-definition @fabric-azmon-role.json

az role assignment create \
  --assignee-object-id <identity-object-id> \
  --assignee-principal-type ServicePrincipal \
  --role "Fabric Mirror Azure Monitor connection creator" \
  --scope "/subscriptions/<subscription-id>/resourceGroups/<resource-group>/providers/Microsoft.OperationalInsights/workspaces/<workspace-name>"
```

Use `--assignee-principal-type User` for an organizational account. The portal equivalent is **Add custom role** under the resource group's **Access control (IAM)**, then **Add role assignment** on the workspace.

`roleAssignments/write` lets the holder manage access to the workspace, so get security approval. Keep the assignment after onboarding: the connection keeps using it to refresh tokens and the table list.

### Step 2: Choose the connection identity

| Scenario | Authentication kind | Prepare |
| --- | --- | --- |
| Same-tenant pilot | **OAuth 2.0** (organizational account) | Sign in with an account that holds the Step 1 role |
| Same-tenant production | **Workspace identity** | Create it in **Workspace settings** › **Workspace identity**; assign the Step 1 role to its object ID |
| Cross-tenant | **Service principal** | Register it in the Log Analytics tenant; assign the Step 1 role; note its tenant ID, client ID and secret |

You cannot change the authentication kind later; create a new connection instead. A service principal connection uses a SAS token that is not tied to a user. Keep the secret in Azure Key Vault and rotate it.

Other users in the Fabric workspace can reuse your connection to mirror other tables, without an Azure role of their own. Control who can use the connection as carefully as who can see the item.

![Left panel: connection identities (workspace identity, service principal, OAuth) granted a role on the Log Analytics workspace; right panel: the stored connection reused by other Fabric users](../assets/diagrams/chapter-15/walkthrough-connection-trust.png)

*Figure 30.2: A stored connection keeps its creator's access, and others can reuse it. Editable source: [Excalidraw](../assets/diagrams/chapter-15/walkthrough-connection-trust.excalidraw).*

### Step 3: Create the item and select tables

1. In the Fabric workspace, select **+ New item** › **Mirrored Azure Monitor**. If the card is missing, the tenant setting is off.
2. Under **New connection**, select **Azure Monitor**. Enter the **Log Analytics workspace ID**, choose the authentication kind and select **Connect**. To reuse a connection instead, first check its workspace and owner.
3. Search the table list and select the pilot tables. Add missing tables later with **Edit data selection**. Keep each item to about 500 tables, and use several items for larger workspaces.
4. Review the settings and select **Create**. The item appears in under a minute.
5. Record each table's onboarding time. Data ingested before that table was mirrored is not backfilled.

### Step 4: Open the data in Eventhouse or a Lakehouse

- **Eventhouse endpoint:** open the item and select **Analyze data with** › **Eventhouse endpoint**. Acceleration starts on first access.
- **Existing Eventhouse:** expand its KQL database, select **+ New** › **OneLake shortcut**, then pick the mirrored item and tables. Keep acceleration on for speed, and set the cache period with its cost in mind. Query the shortcut with `external_table('AppRequests')`.
- **Lakehouse:** under **Tables**, select **New shortcut** › **Microsoft OneLake**, then choose the item and tables. They appear as Delta tables for Spark and Power BI.

### Step 5: Grant access with OneLake security

The item inherits the Fabric workspace's permissions. For business users, use OneLake security rather than the item's **Share** action, which has known issues. Do not grant Contributor just to work around sharing. Test as an intended non-admin reader.

## Verify

Run the same KQL in Log Analytics and in the Eventhouse endpoint. Compare freshness using test traffic ingested after onboarding; counts can differ where a bin includes earlier ingestion:

```kusto
AppRequests
| where TimeGenerated > ago(2h)
| summarize Rows = count(), Latest = max(TimeGenerated) by bin(TimeGenerated, 15m)
| order by TimeGenerated desc
```

What to expect:

- Nothing for about 15 minutes after you create the item.
- After that, the latest bins in Fabric trail Log Analytics by a few minutes.
- Pre-onboarding ingestion is not backfilled. [`TimeGenerated`](https://learn.microsoft.com/azure/azure-monitor/logs/log-standard-columns#timegenerated-column) is the event time, not ingestion time: a delayed new record can populate an older bin.

Then check the other paths:

1. In an existing Eventhouse, `external_table('AppRequests') | take 10` returns rows.
2. A notebook reading the Lakehouse shortcut sees the same latest `TimeGenerated`.
3. A non-admin reader with OneLake security access gets the same results.

Trust a query result, not a visible table name: the name shows only that discovery worked.

## Limits and data types

| Topic | Limit |
| --- | --- |
| Tables per item | About 500 (a soft limit); use several items for more |
| History | New data only; no backfill from before the table was mirrored |
| Discovery | Only tables with recent ingestion are listed |
| Table plans | Analytics, Basic and Auxiliary supported |
| Missing columns | `_ResourceId`, `_SubscriptionId` and `Type` |
| Writes | Read-only |
| Source security | Table-level protection and row- or column-level security are not enforced on the item |
| Authentication | Fixed when the connection is created |
| **Share** action (known preview issue) | Microsoft documents a Contributor requirement and no notification email; use the OneLake security workaround instead of broadening workspace access |
| Regions | All Fabric regions |

## Operate

**Handover checklist:**

- Log Analytics and Fabric workspace IDs, and the tenant pairing.
- Connection identity, owner and secret expiry.
- The custom-role assignment and its scope.
- Selected tables, the onboarding time and the normal ingestion cadence.
- Who may reuse the connection.
- The verification queries and their results.

**Credentials.** An organizational-account connection breaks if its owner leaves or loses access; a service principal connection breaks when its secret expires. Test a replacement connection before you retire the old one.

**Tables.** **Edit data selection** changes the item's metadata; it does not reload data.

**Purge.** The [current guide](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/azure-monitor#considerations) requires both the Log Analytics data purge API and the Lake Data Purge API. Its reference to a OneLake "copy" conflicts with its zero-copy architecture description; that wording is unresolved. For regulated deletion, ask support to confirm the required procedure and cache removal, especially if the Lake API is unavailable. Never assume one purge covers every access path.

**Deleting.** Deleting the item removes its Eventhouse endpoint and dependent shortcuts, not Azure Monitor data. Deleting a connection leaves its items in place, but they can no longer be edited or refreshed.

**Cost.**

| Cost | Billed to |
| --- | --- |
| Log ingestion and retention | Azure Monitor, as today |
| Queries in Log Analytics, the API and alert rules | Azure Monitor query compute |
| Eventhouse endpoint, shortcut, Spark and Power BI queries | Fabric capacity |
| Query acceleration (cache storage and indexing) | Fabric |

Use the Eventhouse endpoint for occasional exploration and an Eventhouse or Lakehouse shortcut for ongoing queries. Moving heavy analytics into Fabric can reduce Azure Monitor query costs.

**Direct Lake.** Direct Lake guardrails count Parquet files and row groups, not just table size. Test your semantic model with representative ingestion before you commit to Direct Lake. Do not try to compact the mirrored tables: they are read-only.

**Automation.** Microsoft's Skills for Fabric repository has a Mirror Azure Monitor onboarding skill, `azmon-mirroredcatalogs-operations-cli`, for AI coding agents. The [Mirror Azure Monitor overview](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/azure-monitor) links to it.

## Troubleshoot

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| **Mirrored Azure Monitor** card missing from **+ New item** | Tenant setting off | Enable **Mirrored catalog item** in the tenant settings |
| Connection error with status `400` in its details | Workspace ID missing or malformed | Use the workspace's GUID from its **Overview** page |
| Status `401` | Sign-in token missing, expired or from another tenant | Sign out, sign in again and check the tenant |
| Status `403` | The identity lacks access to the workspace | Check Azure RBAC on the Log Analytics workspace |
| Status `404` | Workspace not found | Check the workspace ID and tenant |
| Status `429` | Throttling | Wait and retry; avoid repeated attempts |
| Status `5xx` | Transient service error | Retry later; check Azure and Fabric service health |
| Connection fails for a Fabric Admin or Contributor | Missing `roleAssignments/write` on the source | Assign the Step 1 role |
| Organizational account or workspace identity fails across tenants | Tenant mismatch | Use a service principal |
| A working connection starts failing | Creator's access changed, or the secret expired or was rotated | Recreate the connection with current credentials |
| Table missing from the picker or item | No recent ingestion, discovery delay, or table created after onboarding | Confirm ingestion, wait, then use **Edit data selection** |
| Tables missing with workspace identity or a service principal | The identity cannot list tables | Grant **Reader** on the Log Analytics workspace, then reopen the item |
| Table shows a red X | Source ingestion problem in one or more tables | Check ingestion and compare with healthy tables; open a support case if it persists |
| Table visible but empty | No new data since onboarding | Wait for new records; there is no backfill |
| Lakehouse table shows a red X or will not expand | Shortcut issue; the mirrored item is healthy | Troubleshoot the OneLake shortcut, not Azure Monitor |
| Workspace identity connection fails to validate | Known issue; a fix is rolling out | Use a service principal or organizational account; switch back when fixed |
| Recipient cannot open a shared item | Sharing currently needs Contributor | Use OneLake security, and send the link yourself |
| Item fails after outbound access protection is turned on | Azure Monitor connection type blocked | Allow it in the data connection rules |

## Further reading

- [Mirror Azure Monitor in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/azure-monitor)
- [Tutorial: Configure the Mirror Azure Monitor solution](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/azure-monitor-tutorial)
- [Troubleshoot the Mirror Azure Monitor feature](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/azure-monitor-troubleshoot)
- [Azure Monitor: Mirror Azure Monitor data in Microsoft Fabric](https://learn.microsoft.com/azure/azure-monitor/fundamentals/monitor-cross-domain-fabric)
- [Workspace outbound access protection for mirrored catalogs and Snowflake database](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-mirrored-catalogs-snowflake-database)
- [Query acceleration for OneLake shortcuts](https://learn.microsoft.com/fabric/real-time-intelligence/query-acceleration-overview)
- [Direct Lake overview: capacity guardrails](https://learn.microsoft.com/fabric/fundamentals/direct-lake-overview#fabric-capacity-requirements)
- [Log Analytics workspace data export](https://learn.microsoft.com/azure/azure-monitor/logs/logs-data-export)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 29: Google Lakehouse Runtime Catalog](29%20-%20Google%20Lakehouse%20Runtime%20Catalog.md) | **Next:** [Chapter 31: SAP via SAP Datasphere](31%20-%20SAP%20via%20SAP%20Datasphere.md)
