# Chapter 26: Azure Databricks Unity Catalog

> **Part 2: Source Guides**
>
> **Purpose:** Let Fabric read Azure Databricks Unity Catalog tables in place, and set up the catalog and storage access this needs.

**Part index:** [Chapters in Part 2](readme.md)

Azure Databricks is an analytics platform built on Apache Spark, and Unity Catalog governs its tables, permissions and lineage. Mirroring a Unity Catalog lets the SQL analytics endpoint, Spark and Power BI read Databricks tables without copying them. [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) explains the shared model and the validation steps.

## At a glance

| Item | Detail |
| --- | --- |
| Status | GA |
| Mirroring type | Metadata mirroring |
| How data moves | Shortcuts: Fabric syncs Unity Catalog metadata and reads the Delta files in place |
| Gateway | Not needed for a public workspace; VNet data gateway for a private one (on-premises data gateway not supported) |
| Publishing identity | Not applicable: Fabric reads with the connection's organizational account or service principal |
| Key limits | Delta only; no tables with row filters or column masks; one ADLS account per item behind a firewall |
| Last verified | 5 December 2026 |

## How it works

Fabric reads the selected catalog's schemas and tables from Unity Catalog. It creates a **Mirrored Azure Databricks catalog** item with one shortcut per table and a read-only SQL analytics endpoint. Power BI can use the item in Direct Lake mode. Changes take from a few seconds to several minutes to appear. The Fabric tutorial describes a "replicated copy", but the [Fabric overview](https://learn.microsoft.com/fabric/mirroring/azure-databricks) and [Databricks integration guide](https://learn.microsoft.com/azure/databricks/partners/bi/fabric-mirror) agree that only the catalog structure is mirrored; reads use shortcuts.

![Unity Catalog metadata flows to a mirrored catalog of metadata and OneLake shortcuts; the SQL analytics endpoint and Spark read source Delta tables in ADLS Gen2 through the shortcuts](../assets/diagrams/chapter-14/diagram-01.png)

*Figure 26.1: Metadata syncs from Unity Catalog; queries follow shortcuts to the Delta files.*

Catalog access (the connection and Unity Catalog grants) and file access (storage permissions and firewalls) are separate paths. In the standard path, Unity Catalog vends short-lived file credentials on demand under the connection identity, not the Fabric reader. For firewalled ADLS, configure the separate ADLS connection and let the Fabric workspace identity through the firewall; this does not replace the Unity Catalog connection.

[Dataverse Link to Fabric](33%20-%20Dataverse%20Link%20to%20Fabric.md) also surfaces Delta tables through shortcuts, but Dataverse builds and manages that copy. Here, Databricks owns the data and Fabric only reads it.

### Supported objects

| Object | In the mirror? |
| --- | --- |
| Managed and external Delta tables | Yes |
| Materialized views and streaming tables | Microsoft lists them; see the support conflict below |
| Views, metric views, Lakehouse federated tables and Delta Sharing tables | No |
| Tables with row filters or column masks | No |
| External tables in other formats, such as Parquet or CSV | Not shown |

For external readers that Databricks supports, materialized views and streaming tables need:

- Databricks Runtime 17.3 or later and the default publishing mode.
- `pipelines.externalMetadata.enabled = true` on the pipeline or the table (the table setting wins). Then run or restart the pipeline, or rerun a standalone definition.
- `EXTERNAL USE SCHEMA` and `SELECT` for the reader.
- No catalog commits. Removing them from an existing object needs Runtime 18 LTS or later.

Do not use Databricks' compatibility mode for older readers: it writes a full copy.

> **Support conflict.** The [Fabric tutorial](https://learn.microsoft.com/fabric/mirroring/azure-databricks-tutorial) lists materialized views and streaming tables, but the [Databricks external-access guide](https://learn.microsoft.com/azure/databricks/external-access/external-for-pipelines#limitations) explicitly says reading them from Fabric is not supported. Enabling external metadata is not a support guarantee. Publish the result to an ordinary Delta table through a supported source-side write if you need it in Fabric; that introduces a source-side copy. A non-critical SQL and Spark pilot does not establish support.

### Storage: ADLS or OneLake

Databricks can keep table data in ADLS Gen2, the standard path, or in OneLake through an **Azure Databricks Storage** item. Mirroring works with both.

| | ADLS Gen2 | OneLake as native storage |
| --- | --- | --- |
| Who owns the storage | Your ADLS account | An Azure Databricks Storage item in Fabric |
| Who can read files directly | Anyone with ADLS RBAC or ACLs | Only the item's OneLake security role |
| Fabric Spark | Validate catalog commits separately; do not assume ADLS avoids the limitation | Databricks documents that Spark cannot read mirrored tables with catalog commits |
| Who sets it up | Storage administrator | Databricks and Fabric administrators |

## Before you start

| Owner | Prepare |
| --- | --- |
| Databricks workspace admin | A Unity Catalog-enabled workspace that includes the connection user or service principal |
| Metastore admin | **External data access** turned on (it is off by default) |
| Catalog owner | `USE CATALOG`, `USE SCHEMA`, `SELECT` and `EXTERNAL USE SCHEMA` for the connection principal |
| Storage admin | Each table's ADLS account and path; RBAC or ACLs; any firewall rule |
| Fabric admin | Active capacity in a [supported region](https://learn.microsoft.com/fabric/mirroring/azure-databricks-limitations#supported-regions); Fabric runtime with Spark 3.4 and Delta 2.4 or later |
| Data owner | An approved catalog scope, and a decision on exposing future tables |

Each item exposes one catalog. Pick a pilot schema and table, and note where its files live.

To list objects that will not mirror as ordinary tables, run this in Azure Databricks, not in Fabric:

```sql
SELECT table_schema, table_name, table_type, data_source_format
FROM pilot_catalog.information_schema.tables
WHERE table_schema <> 'information_schema'
  AND (data_source_format IS NULL OR data_source_format <> 'DELTA'
       OR table_type IN ('MATERIALIZED_VIEW', 'STREAMING_TABLE'))
ORDER BY table_schema, table_name;
```

This flags views, non-Delta tables and pipeline objects for review, including pipeline objects reported as Delta. It is not a complete eligibility check: review federated and shared tables separately and ask owners about row filters and column masks.

## Network

| Situation | What to do |
| --- | --- |
| Public Databricks workspace | No gateway needed |
| Private Databricks workspace | VNet injection and front-end private connectivity, plus a VNet data gateway in the **Databricks** workspace's region; create the connection in **Manage connections and gateways** first |
| On-premises data gateway | Not supported for this source |
| ADLS behind a firewall | Workspace identity plus a resource instance rule (trusted workspace access), on a purchased F SKU |
| Databricks workspace storage behind a firewall | Not supported |
| Fabric workspace private link, outbound access protection or customer-managed keys | Not listed as supported for this item; test before you commit to a locked-down design |
| Cross-tenant | Neither the gateway nor trusted workspace access works across tenants |

The gateway carries only the catalog connection. It does not carry file reads; test the storage path independently.

![Two panels: the catalog connection reaching a private workspace through a VNet data gateway; a table shortcut reading ADLS Delta files via a firewall rule and RBAC or ACLs](../assets/diagrams/chapter-14/walkthrough-separate-private-paths.png)

*Figure 26.2: The catalog path and the file path each need their own access. Editable source: [Excalidraw](../assets/diagrams/chapter-14/walkthrough-separate-private-paths.excalidraw).*

[Appendix B: Data Gateway Reference](../appendix/gateway-reference.md) compares gateway support across sources.

## Set up

### Step 1: Prepare Unity Catalog

1. **Metastore admin:** open **Catalog**, select the gear icon, then **Metastore** › **Details**, and turn on **External data access**.
2. **Catalog owner:** grant the connection principal read access. Run this in Azure Databricks, not in Fabric:

```sql
GRANT USE CATALOG ON CATALOG pilot_catalog TO `fabric-reader@example.com`;
GRANT USE SCHEMA ON SCHEMA pilot_catalog.reporting TO `fabric-reader@example.com`;
GRANT SELECT ON TABLE pilot_catalog.reporting.orders TO `fabric-reader@example.com`;
GRANT EXTERNAL USE SCHEMA ON SCHEMA pilot_catalog.reporting TO `fabric-reader@example.com`;
```

For a service principal, use its application ID. Only the catalog owner can grant `EXTERNAL USE SCHEMA`; schema ownership and `ALL PRIVILEGES` do not include it. You do not need `CREATE TABLE` or `EXTERNAL USE LOCATION` to mirror existing tables.

### Step 2: Create the Databricks connection

Use an **Organizational account** for a pilot and a **Service principal** for production. The creator must be a user or admin of the Databricks workspace. Enter the workspace URL, not a SQL warehouse HTTP path.

For a public workspace, you can create the connection in the wizard. For a private workspace, follow the [private endpoint prerequisites](https://learn.microsoft.com/fabric/mirroring/azure-databricks-private-endpoint#prerequisites) and complete these steps before Step 4:

1. Create a VNet data gateway in the Azure Databricks workspace's region, following [Create virtual network data gateways](https://learn.microsoft.com/data-integration/vnet/create-data-gateways). Register the `Microsoft.PowerPlatform` resource provider and delegate a subnet to `Microsoft.PowerPlatform/vnetaccesslinks`.
2. Check that the gateway can reach the workspace's private endpoint, for example from the same virtual network.
3. In Fabric, open **Settings** › **Manage connections and gateways** › **New** › **Virtual network**. Choose the gateway, **Azure Databricks workspace**, the workspace URL and the credential.

### Step 3: Open firewalled ADLS

Skip this step if the storage has no firewall.

1. Create the Fabric workspace identity, on a purchased F SKU.
2. Have the storage admin add a resource instance rule for the workspace ([trusted workspace access](https://learn.microsoft.com/fabric/security/security-trusted-workspace-access)). Use the ARM template or PowerShell procedure, not the portal picker.
3. Create an ADLS connection to the data folder, such as `https://<account>.dfs.core.windows.net/<container>/<folder>`, not the account root. Use workspace identity (recommended), a service principal or an organizational account.
4. Grant that identity **Storage Blob Data Reader** on the account or container, or **Read** and **Execute** ACLs on the folder (recommended). At folder scope, a service principal or workspace identity also needs **Execute** on the container root and every parent folder.

Fabric crosses the firewall as the workspace identity even when the ADLS connection authenticates as a service principal or user. The firewall rule does not grant file access: grant file access to the identity selected for the ADLS connection. Tables in any other storage account get no shortcut. If reusing this connection outside mirrored catalogs, check the separate trusted-access RBAC requirements, including **Storage Blob Delegator** for folder-scoped access.

### Step 4: Create the mirrored catalog item

1. In the workspace, select **New item** › **Mirrored Azure Databricks catalog**.

   ![Fabric New item pane, Mirror data category, with the Mirrored Azure Databricks catalog card highlighted](../assets/setup/chapter-14/databricks-new-item.png)

   *Figure 26.3: The item sits under Mirror data. Image: Microsoft, from [Tutorial: Configure Microsoft Fabric mirror from Azure Databricks Unity Catalog](https://learn.microsoft.com/fabric/mirroring/azure-databricks-tutorial), CC BY 4.0.*

2. Select an existing connection, which a private workspace requires, or create one.

   ![New source page with Existing connection selected and a saved connection in the Connection name list](../assets/setup/chapter-14/databricks-private-connection.png)

   *Figure 26.4: Select the gateway connection you created earlier. Image: Microsoft, from [Mirrored Azure Databricks behind a private endpoint](https://learn.microsoft.com/fabric/mirroring/azure-databricks-private-endpoint), CC BY 4.0.*

3. On **Choose tables from a Databricks catalog**, pick the catalog and include or exclude schemas and objects. You see only what the connection identity can access.
4. Review **Automatically sync future catalog changes for the selected schema**, which is on by default. Leave it on only if the data owner approves exposing future tables.
5. For firewalled storage, select the ADLS connection on the **Network Security** tab.

   ![Network Security tab with an Azure Data Lake Storage connection picker and a note that the storage account must match the selected tables](../assets/setup/chapter-14/databricks-network-security.png)

   *Figure 26.5: The Network Security tab takes the ADLS connection. Image: Microsoft, from [Tutorial: Configure Microsoft Fabric mirror from Azure Databricks Unity Catalog](https://learn.microsoft.com/fabric/mirroring/azure-databricks-tutorial), CC BY 4.0.*

6. Select **Next**, check the item name, then select **Create**. Fabric creates one shortcut per object and hides schemas with no tables.

### Alternative: publish from Databricks Catalog Explorer

Databricks can create the same item from its side (in preview). The identity needs `USE CATALOG`, `USE SCHEMA` and `EXTERNAL USE SCHEMA` on the catalog, plus Contributor or higher on the Fabric workspace. Databricks needs serverless compute or Runtime 18.1 or later.

1. In Fabric, create an **Azure Databricks workspace** connection for the workspace URL.
2. In Databricks, open **Catalog**, select the catalog, then **Share** › **Publish to OneLake**.
3. Sign in, choose the connection and Fabric workspace, and select **Publish to Fabric**.
4. Select **Open in Fabric**. If the item looks empty, use **Manage catalog** to check the schemas.

Display names allow only letters, numbers and underscores.

### Step 5: Map OneLake security

Unity Catalog permissions are not copied, and readers use the connection's credential. To give a group matching access:

1. In Databricks, sync the Microsoft Entra group with automatic identity management. Grant it USE, BROWSE and SELECT on the catalog and tables.
2. In Fabric, open the item and select **Manage OneLake security**. Create a data access role for the approved shortcuts and add the same group.
3. Update both sides when tables or memberships change.

[Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md) explains OneLake security roles.

### Optional: store Databricks data natively in OneLake

Databricks can keep managed data in an **Azure Databricks Storage** item in OneLake. Microsoft [announced the Fabric storage capability as GA on 17 November 2026](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/onelake-the-unified-foundation-for-data-context-governance-and-ai/5423035#community-5423035-toc-hId-1337199964); the [Databricks guide to OneLake external locations](https://learn.microsoft.com/azure/databricks/connect/unity-catalog/cloud-storage/external-locations-onelake) still labels its configuration Public Preview. It adds a storage location and does not move existing tables.

- **Databricks:** serverless compute or Runtime 18.1 or later. The creator needs `CREATE STORAGE CREDENTIAL` on the metastore and `CREATE EXTERNAL LOCATION` on the metastore and the credential.
- **Fabric:** active capacity and the tenant setting **Users can create Azure Databricks Storage items**. In the workspace, turn on **Delegated settings** › **OneLake Settings** › **Authenticate with OneLake user-delegated SAS tokens**.
- **Writer identity** (the access connector's managed identity or an approved service principal): workspace **Viewer** plus the storage item's OneLake security role with **ReadWrite**. Workspace roles alone, even Admin, grant no data access here.
- **Path:** `abfss://<WorkspaceID>@onelake.dfs.fabric.microsoft.com/<DatabricksStorageID>/Files/`, using GUIDs, not display names.
- **File events:** delivered through a Fabric eventstream; automatic setup needs Contributor on the workspace.

Keep only the Databricks identity in the ReadWrite role, and give human readers the mirrored catalog instead.

## Verify

Run the five checks in [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md). Compare freshness on both sides:

```sql
-- In the Fabric SQL analytics endpoint
SELECT COUNT_BIG(*) AS row_count, MAX([updated_at]) AS latest_change
FROM [reporting].[orders];
```

```sql
-- In Azure Databricks
SELECT COUNT(*) AS row_count, MAX(updated_at) AS latest_change
FROM pilot_catalog.reporting.orders;
```

After a change in Unity Catalog, select the item's refresh icon to force a metadata sync.

A `403` on a listed table is not proof of a firewall problem. Check that the connection can still get a file credential (`EXTERNAL USE SCHEMA` and `SELECT`), then check ADLS permissions and the workspace identity's resource instance rule if the storage is firewalled. If only a consumer fails, check Fabric reader access too. For the Spark check, include a managed table from a new catalog; see [Limits and data types](#limits-and-data-types).

## Limits and data types

| Topic | Limit |
| --- | --- |
| Format | Delta only; non-Delta external tables are not shown |
| Unsupported objects | Views, metric views, tables with row filters or column masks, Lakehouse federated tables, Delta Sharing tables |
| Catalog commits | Known Fabric Spark read limitation for mirrored OneLake-stored tables with `catalogManaged`; verify SQL and ADLS-backed tables separately |
| `FILE` columns | Not recognized by Fabric and omitted from mirrored catalogs; other columns mirror |
| Open sharing | Databricks-to-Open sharing is not supported for managed tables in OneLake |
| Renames | Renaming a schema or table in the inclusion or exclusion list is not supported |
| Permissions | Unity Catalog policies are not copied; direct ADLS connections bypass them |
| Scope | One catalog per item; one ADLS account per item behind a firewall |

**Catalog commits.** Databricks turns them on by default for managed tables in new catalogs and schemas and [plans to upgrade all Unity Catalog managed tables](https://learn.microsoft.com/azure/databricks/release-notes/whats-coming#catalog-commits-upgrade) after Runtime 15.4 LTS reaches end of support on 19 August 2027. The OneLake external-location guide documents the Spark restriction: Fabric Spark does not read the latest table state from Unity Catalog. It does not provide a separate support matrix for ADLS-backed tables or the SQL analytics endpoint. Validate each engine and storage path; a working SQL query does not establish Spark support.

Prefer a table that does not require catalog commits if Fabric Spark is essential. If the owner considers disabling them on an existing managed table, follow the [Databricks downgrade requirements](https://learn.microsoft.com/azure/databricks/tables/features/catalog-commits#turn-off-catalog-commits); dependent features can be affected, and this is not a fix for the pipeline-object support conflict.

## Operate

**Handover checklist:**

- Connection owner, principal IDs (never secrets) and credential expiry.
- Catalog scope and the automatic-sync decision.
- ADLS accounts, the RBAC or ACL scope and the resource instance rule.
- Gateway and region, for private workspaces.
- OneLake security roles and the matching Unity Catalog group.
- Validation results and the observed delay.

**Credentials.** Rotate through the connection owner, then check the table list and a data read. [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) gives the rotation order.

**Source changes.** With automatic sync on, new and dropped schemas and tables flow through. Agree renames in advance, because they break inclusion and exclusion lists.

**Cost.** Fabric queries use Fabric capacity and do not run on a Databricks cluster or SQL warehouse. Account for storage separately: ADLS can charge for transactions and egress; natively stored OneLake tables follow OneLake storage and operations pricing. Source writes and pipeline refreshes still use Databricks compute.

**Clean-up.** Delete pilot rows in Databricks; deleting the Fabric item leaves source data untouched. Keep direct ADLS connections narrowly scoped, because they bypass Unity Catalog.

## Troubleshoot

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| `403` on a listed table | Missing Unity Catalog grant, storage RBAC or ACL, or firewall rule | Check in that order; allow the workspace identity in the firewall |
| Some tables have no shortcut | Storage account differs from the **Network Security** connection | Keep an item's tables in one storage account |
| `Couldn't Access Data` when previewing a table | Missing `USE CATALOG`, `USE SCHEMA` or `EXTERNAL USE SCHEMA` | Grant them; check external data access on the metastore |
| VNet gateway cannot be selected in the wizard | Connection created inside the wizard | Create it in **Manage connections and gateways** first |
| Private workspace connection fails | Gateway region, routing to the private endpoint, or credentials | Match the workspace's region; test DNS and routing |
| Materialized view or streaming table missing | External-read prerequisites or the documented Fabric support conflict | Use an ordinary Delta table for production rather than assuming a pipeline setting fixes Fabric access |
| SQL works but a notebook fails | The table may use catalog commits | Check the feature and engine separately; use a compatible regular Delta table |
| `403` writing to native OneLake storage | Missing Viewer or ReadWrite role, inactive capacity, or a name-based path | Check both roles, the capacity and the GUID path |
| `403 Forbidden` when you select **Publish to Fabric** | No capacity assigned (`404`: assigned but inactive) | Assign or resume the capacity |
| `No Azure Databricks connections found` | No connection matches the workspace URL | Create an **Azure Databricks workspace** connection with that URL |

## Further reading

- [Mirroring Azure Databricks Unity Catalog](https://learn.microsoft.com/fabric/mirroring/azure-databricks)
- [Tutorial: Configure Microsoft Fabric mirror from Azure Databricks Unity Catalog](https://learn.microsoft.com/fabric/mirroring/azure-databricks-tutorial)
- [Limitations in Microsoft Fabric mirrored databases from Azure Databricks](https://learn.microsoft.com/fabric/mirroring/azure-databricks-limitations)
- [Secure Fabric mirrored databases from Azure Databricks](https://learn.microsoft.com/fabric/mirroring/azure-databricks-security)
- [Mirrored Azure Databricks behind a private endpoint](https://learn.microsoft.com/fabric/mirroring/azure-databricks-private-endpoint)
- [Publish a Unity Catalog catalog to Microsoft Fabric](https://learn.microsoft.com/azure/databricks/partners/bi/fabric-publish)
- [Databricks: external access to materialized views and streaming tables](https://learn.microsoft.com/azure/databricks/external-access/external-for-pipelines)
- [Databricks: OneLake external locations](https://learn.microsoft.com/azure/databricks/connect/unity-catalog/cloud-storage/external-locations-onelake)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 25: Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) | **Next:** [Chapter 27: Dremio](27%20-%20Dremio.md)
