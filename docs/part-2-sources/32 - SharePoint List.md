# Chapter 32: SharePoint List

> **Part 2: Source Guides**
>
> **Purpose:** Mirror SharePoint Online lists into Fabric, reach their document libraries through shortcuts, and test what matters before you rely on the result.

**Part index:** [Chapters in Part 2](readme.md)

SharePoint lists hold the structured data that teams run their work on: trackers, asset registers, approval queues and contact lists. Fabric Mirroring for SharePoint List is a native connector that replicates list rows into Delta tables and exposes document libraries through OneLake shortcuts. You create it in the Fabric portal, with no Graph API code, Azure Functions or Power Automate flows to maintain.

## At a glance

| Item | Detail |
| --- | --- |
| Status | [GA since September 2026](https://learn.microsoft.com/fabric/fundamentals/whats-new#generally-available-features) |
| Mirroring type | Database mirroring (+ document-library shortcuts) |
| How data moves | Fabric reads the site through a SharePoint Online list connection; list rows are replicated, libraries are shortcuts |
| Gateway | Not needed: SharePoint Online is a cloud source |
| Publishing identity | Not applicable: the connection signs in with an organisational account |
| Key limits | SharePoint Online only; SharePoint permissions are not carried into Fabric; no published column-type mapping |
| Last verified | 5 December 2026 |

Microsoft's [release notes](https://learn.microsoft.com/fabric/fundamentals/whats-new#generally-available-features) record the GA release. The [Mirroring overview](https://learn.microsoft.com/fabric/mirroring/overview#types-of-mirroring) still labels SharePoint List as preview.

## How it works

A mirrored SharePoint List database has two data paths:

- **List rows are copied** into Delta tables in OneLake, like any other mirrored database.
- **Document libraries are not copied.** OneLake shortcuts point to the SharePoint storage, and supported library data can surface as Delta tables.

![SharePoint list and library feed the Fabric replication engine; list rows become Delta tables and library files become OneLake shortcuts for Fabric workloads](../assets/diagrams/chapter-21/diagram-01.png)

*Figure 32.1: List rows are replicated; document libraries are shortcuts.*

The mirror has a read-only SQL analytics endpoint, and you can build Direct Lake semantic models on its tables. Fabric manages the connection and change capture, so there is no landing zone to look after, unlike [Open Mirroring](../part-3-open-mirroring/35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md). It does not carry SharePoint permissions into Fabric.

### When to use something else

- **To schedule or reshape the data:** use Dataflow Gen2, a pipeline or a Copy job with the [SharePoint connection](https://learn.microsoft.com/fabric/data-factory/connector-sharepoint-online-list).
- **To read document files without mirroring list rows:** use a [standalone OneLake shortcut to SharePoint](https://learn.microsoft.com/fabric/onelake/shortcuts/create-onedrive-sharepoint-shortcut). Its supported credentials and limitations are documented separately from native list mirroring.
- **To own the extraction code:** the Fabric Toolbox SharePoint notebooks and the GenericMirroring SharePoint adapter publish lists through Open Mirroring. They are proof-of-concept code; see [Open-Source Project Profiles](../part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md).

## Before you start

### Agree owners

| Owner | Prepares before you create the mirror |
| --- | --- |
| Fabric administrator | A workspace on running capacity, and rights to create the mirrored item and its connection |
| SharePoint site or list owner | The site, the list and library inventory, and read access for the connection account |
| Identity administrator | The account the connection uses, and who reauthenticates it when passwords or policies change |
| Data owner | Approval to expose the data, the consumer access model and a small, non-sensitive test list |

### Prepare access, URL and inventory

1. **Test as the connection account.** Open each list as that account and confirm it sees real items and any library content you need. A site home page that loads does not prove access to a list with broken inheritance.
2. **Grant read access at the right scope.** The owner checks the list's **Settings** › **List settings** (or **Library settings**) › **Permissions for this list**. If permissions are inherited, use the approved parent-site group rather than breaking inheritance. If they are unique, use **Grant Permissions** › **Show options** › **Read**, not the default **Edit**, and check **Show these items** for exceptions. Never make the account a SharePoint administrator or grant tenant-wide app permissions to clear an error ([Customize permissions for a SharePoint list or library](https://support.microsoft.com/sharepoint/lists/sharepoint-sharing-and-permissions/customize-permissions-for-a-sharepoint-list-or-library)).
3. **Copy the site root URL,** such as `https://<tenant>.sharepoint.com/sites/<site>`, not a list view, document URL or sharing link ([Determine the site URL](https://learn.microsoft.com/power-query/connectors/sharepoint-online-list#determine-the-site-url)).
4. **Inventory the columns.** **List settings** shows display names; opening a column shows its internal name after `Field=` in the address bar. Flag duplicate display names, Person or Group columns (including **Created By** and **Modified By**), lookups, managed metadata and calculated columns.
5. **Use a separate test editor** with edit rights for probe changes; the connection account needs read access only.

No source changes are needed: no versioning, agent, threshold change or app registration.

### Choose the connection identity

Use the organisational-account sign-in shown in the [mirroring tutorial](https://learn.microsoft.com/fabric/mirroring/sharepoint-list-tutorial) and agree who reauthenticates it when its password or Conditional Access policy changes. Workspace identity is documented for [SharePoint Copy and Dataflow Gen2 connections](https://learn.microsoft.com/fabric/data-factory/connector-sharepoint-online-list) and for standalone shortcuts, which also document certificate-based service principals. That does not establish support for either identity in the native mirrored item.

## Network

- **Gateway:** none. The item connects to SharePoint Online only and has no gateway field; the SharePoint connector's gateway options apply to Dataflow Gen2, pipelines and Copy jobs.
- **Inbound:** [tenant-level](https://learn.microsoft.com/fabric/security/security-private-links-overview#mirrored-database) and [workspace-level](https://learn.microsoft.com/fabric/security/security-workspace-level-private-links-support#mirrored-database-support) Private Link both support SharePoint List mirrored items. This governs access to Fabric, not the route to SharePoint Online.
- **Outbound:** with [workspace outbound access protection](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-mirrored-databases), allow the SharePoint connection through a data connection rule. If you also use library shortcuts, [check the shortcut connection rules](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-onelake#allowing-requests-to-external-locations) and test file access separately.

## Set up

### Step 1: Create the mirrored item

1. Open the Fabric workspace and check that its capacity is running.
2. Select **New item** › **Mirrored SharePoint Online List** (Figure 32.2). This is not a Dataflow Gen2 or Copy job.
3. Under **New sources**, select **SharePoint Online list** (Figure 32.3), or reuse a connection after checking its site and identity. Entries under **OneLake catalog** are connections, not lists to mirror.

![Fabric New item panel with the Mirrored SharePoint Online List tile highlighted among other mirroring sources](../assets/setup/chapter-21/select-sharepoint-list.png)

*Figure 32.2: The Mirrored SharePoint Online List item. Image: Microsoft, from [Tutorial: Set up SharePoint List mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/sharepoint-list-tutorial), CC BY 4.0.*

![Choose a database connection page with SharePoint Online list highlighted under New sources, and existing SharePoint site connections listed under OneLake catalog](../assets/setup/chapter-21/walkthrough-native-source-picker.png)

*Figure 32.3: Choosing a new SharePoint Online list source. Image: Microsoft, from [Tutorial: Set up SharePoint List mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/sharepoint-list-tutorial), CC BY 4.0.*

### Step 2: Connect to the site

1. Enter the site root URL in **Site URL** and leave **Implementation** at **2.0** (Figure 32.4).
2. Choose **Create new connection**, name it, set **Authentication kind** to **Organizational account** and sign in with the approved account.
3. Set **Privacy Level** to match your organisation's data-combination policy. It controls how Power Query combines sources, not who can read the data.
4. Select **Connect**.

![New source form with Site URL, Implementation 2.0, a new connection, Authentication kind set to Organizational account, and Privacy Level](../assets/setup/chapter-21/sharepoint-connection.png)

*Figure 32.4: Connection settings for the site. Image: Microsoft, from [Tutorial: Set up SharePoint List mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/sharepoint-list-tutorial), CC BY 4.0.*

### Step 3: Choose lists and start

1. Review the lists and libraries the connection can see against your inventory. Do not assume that every list or library on the site is in scope.
2. Name the mirrored database and create it. Fabric opens the **Mirroring Status** page.
3. Check that each expected table appears, and watch its status until the first snapshot completes.

## Verify

Use a small, non-sensitive probe list with text, number and date/time columns, plus the complex columns your real lists use.

**Check names and values.** Column names can differ from SharePoint display names, so list what the mirror created, then compare the probe item's values, including nulls and dates:

```sql
-- Tables and columns created by the mirror
SELECT TABLE_SCHEMA, TABLE_NAME, COLUMN_NAME, DATA_TYPE
FROM INFORMATION_SCHEMA.COLUMNS
ORDER BY TABLE_SCHEMA, TABLE_NAME, ORDINAL_POSITION;
```

**Run the change test.** As the test editor, add a disposable item in SharePoint. When it appears, change it and check the new value; then delete it and confirm that it has gone. Use the names from the first query:

```sql
-- Most recently modified items
SELECT TOP (20) *
FROM [<schema>].[<list table>]
ORDER BY [<Modified column>] DESC;

-- Returns 0 once the deleted probe item has gone
SELECT COUNT(*) AS probe_rows
FROM [<schema>].[<list table>]
WHERE [<ID column>] = <probe item ID>;
```

Record how long each change took. Microsoft describes the replication as near real-time but publishes no target, so your timings are the baseline.

**Check libraries on their own.** A working list table says nothing about document access. From a notebook, list what a library shortcut exposes, using the shortcut's ABFS path:

```python
# Lists the folders and files that a document-library shortcut exposes
path = "<ABFS path of the library shortcut>"
for f in notebookutils.fs.ls(path):
    print(f.name, f.size, f.isDir)
```

**Check freshness and access.** If the SQL analytics endpoint lags behind OneLake, use `sys.dm_db_external_tables_log_status` on new metadata sync, or the endpoint's **Refresh** on either version; see [SQL analytics endpoint metadata sync](https://learn.microsoft.com/fabric/data-engineering/sql-analytics-endpoint-metadata-sync). Then test access as an intended consumer, not as the item owner. SharePoint item-level permissions do not become row-level security, so restrict the item, endpoint and shortcuts until the data owner approves.

Sign off only when the expected tables and changes are visible, every error is understood and the data owner approves the access model.

## Limits and data types

| Topic | What to plan for |
| --- | --- |
| Source | SharePoint Online lists and libraries only |
| Libraries | Shortcuts, not copies. Supported content can surface as Delta tables; Microsoft does not list which file types qualify |
| Column types | No published mapping; test every column type you depend on, especially Person or Group, lookup and managed metadata |
| Size | [Fabric's general mirroring limits](https://learn.microsoft.com/fabric/mirroring/troubleshooting#limits-error-messages): up to 1,000 tables per mirrored database; throttling above 1 TB of change data a day |

## Operate

### Hand over

Record the site URL, list and library inventory, connection name and owner, authentication method, capacity, mirrored item ID, test results and observed delay. Agree who handles SharePoint permission changes, reauthentication, schema changes and support cases. Never post tokens or list contents in a public issue.

### Keep the connection signed in

A password change, a Conditional Access change or an expired token can break the connection. Update the credentials on the existing connection in **Manage connections and gateways** rather than recreating the mirror.

### Change list schemas

Microsoft publishes no schema-change behaviour for this source, so try each change on the test list first and check **Mirroring Status** and the resulting table. Do not delete and recreate a production mirror as a first fix.

### Monitor cost and access

Watch **Mirroring Status** for table errors ([Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md)). On provisioned Fabric capacity, core replication compute is free and eligible storage is included up to 1 TB per capacity unit. The allowance shrinks if you scale down. Library shortcuts add no second copy. While a capacity is paused, replication stops but storage is still billed ([Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md)). Before sharing, review permissions on the item, endpoint and shortcuts ([Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md)).

### Publish only selected list fields with Open Mirroring

Use the native connector first. If you need a custom projection before data reaches OneLake, a publisher can read one approved list with [Microsoft Graph](https://learn.microsoft.com/graph/api/listitem-list?view=graph-rest-1.0), select its fields and send the shaped rows to an open mirrored database. For example, request the internal names `Title` and `Quantity` with `GET /sites/{site-id}/lists/{list-id}/items?expand=fields(select=Title,Quantity)`. This returns fields, not document contents, and projection does not restrict the identity's permissions. For a publisher limited to one list, review Graph's [selected scopes and explicit read grants](https://learn.microsoft.com/graph/permissions-selected-overview); verify that the scoped identity can read the approved list and not other lists.

Use the item `id` as the merge key within a single list, and include the list identity when combining lists. Follow every `@odata.nextLink` to finish enumeration; a paged read is not a point-in-time snapshot. Convert field types, handle throttling and base deletes on a confirmed change, such as a `deleted` marker from [list item delta](https://learn.microsoft.com/graph/api/listitem-delta?view=graph-rest-1.0), not absence from a scan that might be incomplete or run under changed permissions. Test inserts, updates and deletes on a disposable list. Use the [publisher patterns](../part-3-open-mirroring/36%20-%20Use%20Cases%20and%20Patterns.md) and [notebook limitations](../part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md#fabric-toolbox-notebooks) rather than assuming this custom path inherits native SharePoint replication, security or freshness guarantees.

## Troubleshoot

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| Connection fails at **Connect** | List view or document URL, expired credentials, or no read access | Use the site root URL; sign in again; open the list as the connection account |
| "Failed to get document libraries" with error 404 | URL is not the site root, or the account cannot read the library | Use the site root URL; check library permissions; test a disposable library and keep the activity ID |
| Some items missing from a table | Item-level permissions hide them from the connection account | Grant read on those items, with the data owner's approval |
| One list fails with a generic internal error | Community reports link it to two columns sharing a display name | Compare column names with a working list; keep the ArtifactId, SequenceNumber and UTC time for support |
| **Created By** or **Modified By** values are empty | Reported in the community for Person or Group columns | Test these columns before go-live; raise a support case if you need them |
| Mirror stays in an initial state | Capacity paused, or the first snapshot still running | Check the capacity and **Mirroring Status** |
| Errors after a password or policy change | Connection credentials no longer valid | Update credentials in **Manage connections and gateways** |
| Library content not visible | Shortcut cannot reach the library, or the content is not supported | Check library permissions; list the shortcut from a notebook |
| OneLake current, SQL analytics endpoint stale | Metadata sync lag | Check `sys.dm_db_external_tables_log_status` on new metadata sync; refresh the endpoint on either version |

## Further reading

- [Mirroring SharePoint List in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/sharepoint-list)
- [Tutorial: Set up SharePoint List mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/sharepoint-list-tutorial)
- [Set up your SharePoint connection](https://learn.microsoft.com/fabric/data-factory/connector-sharepoint-online-list)
- [Monitor Fabric mirrored database replication](https://learn.microsoft.com/fabric/mirroring/monitor)
- [Customize permissions for a SharePoint list or library](https://support.microsoft.com/sharepoint/lists/sharepoint-sharing-and-permissions/customize-permissions-for-a-sharepoint-list-or-library)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 31: SAP via SAP Datasphere](31%20-%20SAP%20via%20SAP%20Datasphere.md) | **Next:** [Chapter 33: Dataverse Link to Fabric](33%20-%20Dataverse%20Link%20to%20Fabric.md)
