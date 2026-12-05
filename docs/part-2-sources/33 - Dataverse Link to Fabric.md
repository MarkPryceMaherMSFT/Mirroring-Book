# Chapter 33: Dataverse Link to Fabric

> **Part 2: Source Guides**
>
> **Purpose:** Link a Dataverse environment to Fabric, verify and secure what the link creates, and run it, including the move to low-latency sync.

**Part index:** [Chapters in Part 2](readme.md)

Microsoft Dataverse stores the data behind Power Apps and many Dynamics 365 apps. Link to Fabric makes selected Dataverse tables, and tables from linked finance and operations environments, queryable in Fabric with no pipeline or storage account of your own. Dataverse runs the replication, so you operate it mostly from Power Apps.

## At a glance

| Item | Detail |
| --- | --- |
| Status | GA; low-latency sync rolling out (existing links move with **Migrate now**) |
| Mirroring type | Application-managed: OneLake shortcuts to a Dataverse-managed replica |
| How data moves | Dataverse writes a Delta Parquet replica in its own storage; a generated lakehouse reads it through shortcuts |
| Gateway | Not needed |
| Publishing identity | Not applicable: Dataverse writes the replica. Shortcut reads use the link's connection; workspace identity is recommended |
| Key limits | One Fabric workspace per environment; no more than 2,000 change-tracked tables; read-only shortcuts |
| Last verified | 5 December 2026 |

## How it works

Link to Fabric is application-managed (see [Types of Mirroring in Fabric](../part-1-concepts/02%20-%20Types%20of%20Mirroring%20in%20Fabric.md)): Dataverse manages the replica and Fabric gets shortcuts.

1. You choose tables in Power Apps. Each one needs **Track changes** turned on.
2. Dataverse builds a Delta Parquet replica of those tables in Dataverse-managed storage, in the environment's region, charged to Dataverse database capacity.
3. The link creates a lakehouse in your workspace with a read-only shortcut per linked table and a SQL analytics endpoint. Check whether a Power BI semantic model was created before you depend on it.
4. As records change, Dataverse refreshes the replica, and SQL, Spark and Power BI see the changes through the shortcuts.

![Dataverse tables flow through low-latency sync into a Dataverse-managed Delta Parquet replica, which shortcuts expose in a Fabric lakehouse for SQL, Spark and Power BI.](../assets/diagrams/edition-2/dataverse-link.png)

*Figure 33.1: Dataverse manages the replica; Fabric reads it through shortcuts. [Editable Excalidraw source](../assets/diagrams/edition-2/dataverse-link.excalidraw). [SVG](../assets/diagrams/edition-2/dataverse-link.svg).*

You manage the link from **Link data → Fabric Links** in Power Apps. Fabric has no mirrored database item, landing zone or start/stop for it, and the Fabric Mirroring free storage allowance does not apply. Business Central uses a different integration: see [Dynamics 365 Business Central](34%20-%20Dynamics%20365%20Business%20Central.md).

### Sync engines

Low-latency sync writes straight from the Dataverse database to Delta Parquet, skipping the earlier engine's CSV step. It rolls out station by station (Microsoft's deployment groups), with no opt-in. Once your station is enabled, new links use it and show a **Low-latency mode** flag. Existing links stay on the earlier engine until you [migrate them](#move-an-existing-link-to-low-latency-sync).

### Link to Fabric or Azure Synapse Link?

Azure Synapse Link for Dataverse, shown as **Link to Data lake** under **Other Links**, exports to your own Azure Data Lake Storage instead. You run its storage, access and compute.

| You need | Use |
| --- | --- |
| Dataverse data in Fabric, with nothing to run | Link to Fabric |
| Files in your own storage for tools outside Fabric | Azure Synapse Link with CSV output |
| Delta Parquet in your own storage ("bring your own Synapse", BYOS, Parquet export) | Closed to new customers; existing customers must move to CSV output or Link to Fabric by December 2027 |
| A few tables, filtered or transformed on a schedule | Dataflow Gen2, a pipeline Copy activity or a Copy job with the [Dataverse connector](https://learn.microsoft.com/fabric/data-factory/connector-dataverse-overview) |

Existing Azure Synapse Link profiles with **Enable Parquet/Delta lake** turned on can also be shown in Fabric. CSV-only profiles and profiles secured with managed identities cannot.

## Before you start

| Owner | Prepares |
| --- | --- |
| Dataverse administrator | System Administrator role, tables, application user, capacity headroom |
| Fabric workspace and capacity administrators | Workspace identity, rights to manage Fabric connections, Capacity Contributor |
| Fabric administrator | Tenant settings |
| Data and security owner | Approval of the replica and of Fabric access |

Then work through this checklist:

1. **Capacity:** an F or P capacity, or a Fabric trial; Premium Per User is not enough. Use a shared workspace, not My workspace.
2. **Setup user:** System Administrator in Dataverse, workspace Admin, and Capacity Contributor or capacity administrator on the workspace's capacity, even if the workspace is already assigned to it. You also need rights to manage Fabric connections. If the wizard creates the workspace, the setup guide calls for Power BI Capacity Administrator access.
3. **Tenant settings:** enable **Users can create Fabric items**, **Users can access data stored in OneLake with apps external to Fabric** and, if the wizard creates the workspace, **Create workspaces**. Scope them to a security group.
4. **Environment setting:** in the Power Platform admin center, select **Manage → Environments**, your environment, then **Settings → Product → Features**. The **Microsoft Fabric** setting must allow linking, which is the default.
5. **Region:** the workspace can be in another region or geography, but the replica stays in the environment's region, so get residency approval.
6. **Finance and operations apps:** link the two environments and complete the [finance and operations data prerequisites](https://learn.microsoft.com/power-apps/maker/data-platform/azure-synapse-link-select-fno-data). Low-latency sync needs these builds or later (see **Help & Support > About**):

| Finance and operations version | Minimum platform build | Minimum application build |
| --- | --- | --- |
| 10.0.47 | 7.0.7858.157 | 10.0.2527.192 |
| 10.0.48 | 7.0.7996.100 | 10.0.2645.108 |
| 10.0.49 | 7.0.8199.19 | 10.0.2790.30 |

### Pre-check: count change-tracked tables

The wizard preselects every change-tracked table, and the link cannot be enabled with more than 2,000. Change tracking cannot be turned off, so count first, in a browser signed in to the environment:

```http
GET https://<environment-host>/api/data/v9.2/EntityDefinitions?$select=LogicalName&$filter=ChangeTrackingEnabled eq true
```

Replace `<environment-host>` with your environment URL, such as `contoso.crm.dynamics.com`. The `value` list starts your table inventory.

## Network

The link is cloud to cloud and needs no gateway, but the workspace's network settings matter:

| Question | Answer |
| --- | --- |
| On-premises or VNet data gateway | Not used |
| Workspace inbound protection | Not supported: allow connections from all networks |
| Workspace outbound access protection | Supported with a data connection rule for the environment URL |
| Private endpoints for all traffic | Not supported |
| Cross-tenant use | Not supported for [workspace identity](https://learn.microsoft.com/fabric/security/workspace-identity); keep Dataverse and Fabric in one tenant |

If policy forbids inbound access from all networks, agree an exception with the security owner first. See the [Fabric link FAQ on network settings](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-faq#what-network-settings-are-required-in-microsoft-fabric-to-create-a-link-to-fabric) and [outbound data connection rules](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-allow-list-connector).

## Set up

### Step 1: Prepare the environment and tables

1. Start in a sandbox or developer environment, and keep the workspace private until the reader tests in [Verify](#verify) pass.
2. Agree the tables with the data owner, including system and add-in tables that cannot be removed.
3. For each table, open it under **Tables** in Power Apps, select **Properties → Advanced options** and turn on **Track changes**. This cannot be undone, so do not enable it everywhere.
4. Check the exclusions. Untracked tables are not supported; elastic tables are, once tracked. `post`, `postcomment`, `postlike`, `postregarding` and `postrole` are not eligible for normal sync. They can appear with long-term retention, but that does not make them eligible for incremental sync.

### Step 2: Create the workspace identity and application user

Workspace identity is recommended: there is no secret to rotate, and the connection does not depend on an employee's account.

1. In Fabric, as workspace Admin, select **Workspace settings → Workspace identity → + Workspace identity**. Note its name and application ID.
2. In the Power Platform admin center, select **Manage → Environments**, your environment, then **Settings → Users + permissions → Application users**.
3. Select **+ New app user → + Add an app**, find the identity by name or application ID, and select **Add**.
4. Choose the business unit, assign **System Administrator**, select **Create** and check that the user is active.

The application user can be unlicensed. Every shortcut read uses it, so [secure the data in Fabric](#secure-the-data-in-fabric).

### Step 3: Create the link

1. In Power Apps, select the environment, then **Link data** (under **More** if it is hidden).
2. Select **+ New link → Link data via Fabric**. **Tables → Analyze → Analyze in Fabric** opens the same wizard.
3. On **Getting started**, resolve any failed check.
4. On **Setup Configuration** (Figure 33.2), select the workspace, create the connection with **Workspace identity**, wait for the success message and select **Next**. Other documented options are **Service Principal** (onboard it as a Dataverse application user, then provide the tenant ID, client ID and credential) and **Organizational Account** (the connection can break if the account is disabled or its credentials expire).
5. On **Select Tables** (Figure 33.3), clear tables you have not approved, and add finance and operations tables, which are never preselected.
6. On **Review and create**, select **Finish**. The link appears under **Fabric Links** and opens **Manage tables**.

![Fabric link wizard at step 2 of 4: capacity check passed, workspace selected, workspace identity configured and connection settings open.](../assets/setup/chapter-28/link-data-wizard-03.png)

*Figure 33.2: The Setup Configuration step, with workspace identity ready for the connection. Image: Microsoft, from [Configure your environment and link to Microsoft Fabric](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-to-data-platform), CC BY 4.0.*

![Wizard table list showing Dataverse tables by display and logical name, 3 of 709 selected, and an empty Finance and Ops list.](../assets/setup/chapter-28/link-data-wizard-05.png)

*Figure 33.3: The Select Tables step, with separate Dataverse and finance and operations lists. Image: Microsoft, from [Configure your environment and link to Microsoft Fabric](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-to-data-platform), CC BY 4.0.*

### Step 4: Share the connection

Other operators need access to the connection to add tables or run **Refresh Fabric tables**. In Fabric, open **Settings → Manage connections and gateways → Connections**, find the link's Dataverse connection and select **… → Manage users**. Reserve **Owner** for operators who manage the connection. For consumers who need connection access, the [Link to Fabric guide](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-to-data-platform#share-the-data-connection-with-other-users) calls for **Reader**. Grant Fabric item permissions separately.

## Verify

1. In **Manage tables**, wait for each table to show **Active**. Shortcuts show as **Unidentified** until initial sync ends, which can take over an hour for large tables.
2. Select **View in Microsoft Fabric** and check the lakehouse, shortcuts, SQL analytics endpoint and any semantic model you use.
3. In the SQL analytics endpoint, read some rows and check freshness, using the names your endpoint shows:

```sql
-- Sample rows
SELECT TOP (10) *
FROM [<lakehouse_name>].[<schema_name>].[<table_logical_name>];

-- Freshness: rows changed in the last hour, most recently written first
SELECT TOP (20)
    modifiedon,
    SinkModifiedOn,
    DATEDIFF(second, modifiedon, SinkModifiedOn) AS lag_seconds
FROM [<lakehouse_name>].[<schema_name>].[<table_logical_name>]
WHERE modifiedon >= DATEADD(hour, -1, SYSUTCDATETIME())
ORDER BY SinkModifiedOn DESC;
```

   `modifiedon` is the source change time and `SinkModifiedOn` the latest replica write, not necessarily first arrival. Repeated finance and operations syncs and cascading changes can inflate this gap. Some system tables, such as `systemuser`, do not update `modifiedon` for every change.

1. Have the source owner create, update and delete a synthetic record in the app, and check each change in Fabric. Do not treat 60 minutes as a ceiling: the [latency-planning guide](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-plan-latency) includes multi-hour lag at very high load. Its figures are observations, not a service level. In a user acceptance test (UAT) environment, measure representative tables after the first backfill, under steady and peak loads. Measure shortcut freshness separately from when changes become queryable through the SQL analytics endpoint.
2. Repeat the reads as an intended reader and as a user who should be denied, on every path you will expose.
3. Where available, check connection and table sync health separately in the [monitoring dashboard](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-monitoring-dashboard). The preview is for low-latency links only; displayed row-count estimates are not a pass/fail check.

Refer to the lakehouse by ID, never by parsing its display name, which can change.

## Limits and data types

| Limit | Detail |
| --- | --- |
| Links per environment | One Fabric workspace per Dataverse environment |
| Change-tracked tables | More than 2,000 blocks the link |
| Record size | Over 200 MiB uncompressed cannot sync; the limit cannot be raised |
| Unsupported tables | Untracked tables; `post`, `postcomment`, `postlike`, `postregarding`, `postrole` |
| Finance and operations kernel tables | Refreshed daily; `InitialSyncInProgress` is expected |
| Write access | None: shortcuts are read-only |

Low-latency sync changes the data shape. Check downstream code for:

- INT64 timestamps (INT96 is not supported);
- empty strings kept, not converted to null;
- no `createdonpartition` column in choice-metadata tables;
- deletion vectors, which Azure Synapse serverless SQL may not read. Query through the SQL analytics endpoint instead.

| Change in Dataverse | Result in Fabric |
| --- | --- |
| Add a column | Allow up to an hour for metadata to propagate. The setup guide recommends **Refresh Fabric tables** and a subsequent table change if the new column is missing; the FAQ says source sync can catch up without intervention |
| Delete a column | The column stays and later syncs send null. Values on rows not yet updated might remain |
| Change a column's type or precision | Not supported and can cause permanent failures; remove and re-add the table |

## Operate

### Secure the data in Fabric

Fabric readers do not inherit Dataverse security. Every read uses the connection's identity, which holds System Administrator, so business units, record sharing and column security filter nothing in Fabric. Treat the lakehouse as an unrestricted copy:

- Give readers item access, not the Admin, Member or Contributor roles, which can read everything.
- Grant table and row access with [OneLake security](https://learn.microsoft.com/fabric/onelake/security/get-started-security) roles or SQL permissions.
- Protect Direct Lake on OneLake models with OneLake security, because they do not apply SQL analytics endpoint row-level security.
- Test each exposed path with a user who should be denied.

[Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md) covers each engine's rules.

### Add and remove tables

In **Manage tables**, add a table to start its initial sync, then select **Refresh Fabric tables** to create its shortcut. To remove a table, clear it, select **Save** and then **Confirm**. Sync stops and the shortcut goes, but the source table stays. The setup guide also describes removing the replica from internal storage; that is not a guarantee of physical purge or when reported capacity usage will fall. Some system and add-in tables cannot be removed.

### Change the connection

Use **Update connection** when a connection breaks or must change, for example when its owner leaves or you move to workspace identity. Sync carries on, so do not unlink and relink.

1. In **Link data → Fabric Links**, open your link and select **Update connection**.
2. Choose or create a connection for the same Dataverse environment, using **Workspace identity** where available (set it up as in [Step 2](#step-2-create-the-workspace-identity-and-application-user)).
3. Select **Save Connection** and check that the shortcuts are readable. If access remains broken, contact support rather than relinking.

If **Migrate now** is showing, Update connection can remove the existing shortcuts, so migrate straight afterwards or ask Microsoft support to restore them. Do not delete a workspace identity in Microsoft Entra ID while a link uses it.

### Move an existing link to low-latency sync

Migration switches your shortcuts to data that low-latency sync is already producing in the background; it does not run another initial sync. **Migrate now** (sometimes labelled **Migrate shortcuts**) appears on the link once Microsoft has verified that background sync.

- **Never unlink and relink to start or recover a migration.** Unlinking deletes the lakehouse and its shortcuts, and relinking forces a full initial sync.
- **Migration is one-way.** The old replica is deleted; your Dataverse data does not change.
- **Use a maintenance window.** The workspace is unavailable while migration runs.
- **Wait for the running attempt to finish.** **Unlink** and **Refresh Fabric tables** are blocked during migration.

Prepare:

1. Make sure the link works, because migration fixes nothing. Repair a broken connection with [Update connection](#change-the-connection).
2. Use an account with link-creation rights, and confirm the finance and operations builds if you link those tables.
3. Use lineage view to list dependent items, and check them against the data-shape changes in [Limits and data types](#limits-and-data-types).
4. Migrate a non-production environment first. If you report on long-term retained data through the shortcuts, verify it separately. The setup guide warns that an unlink/relink to low-latency sync can expose only live data through the shortcuts; it does not delete retained data from Dataverse. Do not assume the documented relink behaviour is a promise about what **Migrate now** exposes.

Migrate:

1. In **Link data → Fabric Links**, open your link. Hold Ctrl, refresh the page and complete any sign-in prompts.
2. Select **Migrate now** in the banner, read the downtime notice, tick the confirmation and select **Accept and migrate now**.
3. Keep the dialog open and use no other tab. If the request times out, refresh and check the status before you act.

Then check that the link shows **Low-latency mode** (Figure 33.4), the shortcuts are readable and recent changes appear. If shortcuts are missing after the attempt stops, select **Refresh Fabric tables**; do not migrate again. The SQL analytics endpoint can take up to six hours to refresh. Validate reports and other dependencies before resuming them; do not assume migration requires rebinding.

![Power Apps link list showing "Link to Fabric" with a purple Low-latency mode badge.](../assets/setup/chapter-28/walkthrough-low-latency-profile-flag.png)

*Figure 33.4: The Low-latency mode flag on a Fabric link (older Power Apps navigation). Image: Microsoft, from [Configure your environment and link to Microsoft Fabric](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-to-data-platform), CC BY 4.0.*

### Change data feed

Low-latency sync can keep a Delta change data feed (CDF) of Dataverse changes for about 24 hours. In the Power Platform admin center, open your environment's **Settings → Product → Features** and, under **Microsoft Fabric**, select **Enable Change Data Feed for low-latency sync mode**. It captures only later changes and can raise latency. It is not an audit archive, nor the mirrored database feature in [Extended Capabilities](../part-1-concepts/10%20-%20Extended%20Capabilities.md).

### SQL analytics endpoint refresh

Shortcuts can be current while the SQL analytics endpoint lags. Use `sys.dm_db_external_tables_log_status` on new metadata sync, or the endpoint's **Refresh** on either version, as described in [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md); **Refresh Fabric tables** repairs shortcuts, not the endpoint.

Changing the endpoint's metadata sync is separate from changing the Dataverse sync engine. [Fabric's endpoint guidance](https://learn.microsoft.com/fabric/data-engineering/sql-analytics-endpoint-metadata-sync#upgrade-existing-sql-analytics-endpoints-to-new-metadata-sync) describes an in-place upgrade with a readiness check; the [Dataverse setup guide](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-to-data-platform#new-metadata-sync-for-sql-analytics-endpoint-preview) still describes V2 as a new-link preview. Check the endpoint version and confirm upgrade eligibility before attempting it on an existing link. Test outside production. Unlinking deletes the lakehouse and forces a new initial sync on relink; do not use it to troubleshoot freshness or recover a migration.

### Storage and cost

The replica uses Dataverse **database** capacity, shown as entries such as `Account-Analytics` in the [Power Platform capacity report](https://learn.microsoft.com/power-platform/admin/capacity-storage). An `-Analytics` entry alone does not prove a Fabric link exists: installed apps can also create such entries, and their legacy CSV sync can use Dataverse **file** capacity. Microsoft [suggests budgeting roughly 10–15%](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-plan-latency#plan-storage-and-costs) of the selected source data size for the additional replica, not as a guaranteed ratio. Link to Fabric does not charge for continuous replication compute, but it does not draw on Fabric Mirroring's storage allowance. Fabric capacity pays for queries and downstream work. Below F64, Power BI report viewers need Pro or Premium Per User licences. Measure your own storage use before widening the scope.

### Unlink

Unlink deletes the lakehouse and its shortcuts, and relinking starts a full initial sync, so use it only to retire a link. Remove the dependencies that lineage view shows first, or the unlink fails.

## Troubleshoot

### Setup and connection errors

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| "Your organization doesn't appear to have Microsoft Fabric." | No Fabric or Premium capacity | Use an F or P capacity or a Fabric trial |
| "You need to be a system administrator to link to Fabric." | Missing Dataverse role | Assign System Administrator |
| "Creation of Fabric workspace failed." | No capacity rights, or **Create workspaces** is off | Get Capacity Contributor and check the setting |
| "Creation of Fabric lakehouse failed." | Tenant settings | Allow **Users can create Fabric items** and OneLake access for external apps |
| "Unauthorized. Access to target location … denied" | Expired credential, or no access to the connection | Share the connection, or use **Update connection** |
| "The Fabric to Dataverse connection ID … is not valid for this user." | No access to the connection, or it was deleted | Share it as Owner, or use **Update connection**; do not unlink |
| "Addition of more than 2,000 tables isn't supported." | Too many change-tracked tables | Contact Microsoft support |
| All tables show as **Unidentified** | Initial sync still running | Wait; after several hours, select **Refresh Fabric tables** |
| Finance and operations tables missing | Never preselected | Add them in **Manage tables**; check the builds |

### Migration errors

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| **Migrate now** missing, disabled or "not ready" | A link problem, or already migrated | Fix the link and refresh; if neither the action nor **Low-latency mode** appears, contact Microsoft support, not unlink/relink |
| "Already migrating" or HTTP 409 | A migration is running, or a shortcut-name conflict | Refresh and wait, in one tab; read the error details |
| Old shortcuts not deleted, or profile not updated | Migration stopped part-way | Retry **Migrate shortcuts** when offered, not **Refresh Fabric tables** |
| Shortcuts missing after **Low-latency mode** shows | Shortcut creation failed | After the attempt stops, select **Refresh Fabric tables**; do not migrate again |
| Connection invalid or failing | Broken connection | Use **Update connection**, then retry |
| Access denied, Unauthorized or HTTP 403 | Missing rights | Restore access, refresh Power Apps and retry |
| Endpoint tables missing or stale; shortcuts fine | Endpoint still refreshing | Wait up to six hours or refresh the endpoint metadata |

For a support case, include the error and correlation ID, the UTC time, the environment, workspace and lakehouse IDs, the affected tables and a sanitised browser HAR trace.

## Further reading

- [Configure your environment and link to Microsoft Fabric](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-to-data-platform)
- [Migrate an existing Fabric link to low-latency sync](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-migrate-low-latency)
- [Fabric link for Dataverse FAQ](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-faq)
- [Troubleshooting common issues with link to Fabric](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-troubleshoot)
- [Plan your latency for link to Fabric](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-plan-latency)
- [Link your Dataverse environment to Microsoft Fabric, compared with Azure Synapse Link](https://learn.microsoft.com/power-apps/maker/data-platform/azure-synapse-link-view-in-fabric)
- [Create a Dataverse shortcut](https://learn.microsoft.com/fabric/onelake/create-dataverse-shortcut)
- [Export Dataverse data in Delta Lake format (BYOS Parquet deprecation)](https://learn.microsoft.com/power-apps/maker/data-platform/azure-synapse-link-delta-lake)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 32: SharePoint List](32%20-%20SharePoint%20List.md) | **Next:** [Chapter 34: Dynamics 365 Business Central](34%20-%20Dynamics%20365%20Business%20Central.md)
