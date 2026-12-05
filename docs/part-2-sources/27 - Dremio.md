# Chapter 27: Dremio

> **Part 2: Source Guides**
>
> **Purpose:** Set up, verify and run a mirrored Dremio catalog: the reader role, the token, the limits and the common fixes.

**Part index:** [Chapters in Part 2](readme.md)

Dremio is a lakehouse platform whose projects serve Apache Iceberg tables through an Iceberg REST catalog. A mirrored Dremio catalog lets Fabric query those tables in place: Fabric mirrors the catalog and creates OneLake shortcuts, and no data is copied. [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) explains how metadata mirroring works.

## At a glance

| Item | Detail |
| --- | --- |
| Status | GA announced (November 2026); setup guides still labelled Preview |
| Mirroring type | Metadata mirroring (catalog federation) |
| How data moves | No copy: Fabric mirrors the catalog and creates shortcuts to the Iceberg files in Dremio's storage |
| Gateway | Not supported: the project and all table storage must be publicly reachable |
| Publishing identity | Not applicable; Fabric signs in with a personal access token (PAT) or **Organizational account** |
| Key limits | 500 tables per item; Iceberg tables with Parquet files; a recreated table name is not mirrored |
| Last verified | 5 December 2026 |

## How it works

Fabric signs in to Dremio's Iceberg REST catalog with a PAT or your **Organizational account**, the only credential you enter. It lists the namespaces and tables that identity can see. It then creates a mirrored Dremio catalog item with a shortcut per table and a SQL analytics endpoint.

To read the files, Dremio hands Fabric short-lived storage credentials (credential vending). You never enter storage keys, but Dremio must be able to vend them. When tables are listed but will not read, check vending first.

![Dremio's Iceberg REST catalog feeds Fabric metadata sync, signed in with a PAT or Organizational account, which builds the mirrored item, SQL analytics endpoint and OneLake shortcuts](../assets/diagrams/chapter-26/diagram-01.png)

*Figure 27.1: Dremio catalog mirroring architecture.*

## Before you start

### Go/no-go checks

- **Edition:** Microsoft's [tutorial](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/dremio-tutorial) uses a named Dremio project. Follow the Dremio Cloud workflow; the guide does not establish support for self-managed Dremio.
- **Tables:** start with an Iceberg table in the project's own catalog. Views and Reflections are not Iceberg source tables. Support for tables in other catalogs connected to Dremio is not established by the tutorial.
- **Network:** the project and all table storage are reachable over the public internet.
- **Credential:** you can rotate a PAT at least every 180 days, or sign in with **Organizational account**.
- **Fabric region:** OneLake cannot virtualise Iceberg tables in Qatar Central or Norway West, or with Private Link on the tenant or workspace.
- **Scale:** at most 500 tables, including tables that automatic sync adds later.

### Owners

- **Dremio organisation admin:** creates the reader role (needs **CREATE ROLE**).
- **Dremio object owner:** grants privileges (needs **MANAGE GRANTS**).
- **Connection user:** generates and rotates the PAT; nobody else can.
- **Storage owner:** confirms that Dremio can vend credentials for every table location.
- **Fabric and workspace admins:** turn on **Enable new mirrored catalog items (Preview)**. Provide an F SKU or trial workspace, Contributor or higher, and outbound rules.

### Pre-check the tables

Run this in Dremio as the project owner. Tables you plan to mirror should show `ICEBERG` in [`sys.project."tables"`](https://docs.dremio.com/dremio-cloud/sql/system-tables/tables/). This inventory does not show whether an Iceberg table is eligible for credential vending.

```sql
SELECT path, table_name, format_type
FROM sys.project."tables"
WHERE type <> 'SYSTEM_TABLE'
ORDER BY table_name;
```

## Network

- Make the project and every table's storage reachable from the internet. Keep the buckets private: Fabric still authenticates.
- Source firewall rules, private endpoints and data gateways are not supported.
- With workspace outbound access protection (OAP, Preview), allow the Dremio connection type in the data connection rules. Endpoint exceptions are not supported, and the storage needs no rule of its own.

## Set up

### Step 1: Create the reader role and grants

An organisation admin creates the role and assigns it to the dedicated connection user.

```sql
-- Replace the role and user names.
CREATE ROLE fabric_reader;
GRANT ROLE fabric_reader TO USER "fabric.reader@contoso.com";
```

Have the Dremio admin set **USAGE** on the project and the required access along the catalog path, then grant **SELECT** on the approved tables. The [privileges guide](https://docs.dremio.com/dremio-cloud/security/privileges/) requires **USAGE** on every folder in the path, but the [GRANT reference](https://docs.dremio.com/dremio-cloud/sql/commands/grant-to-role/) omits it from the folder privilege list. Use the Cloud privileges UI where those grants are exposed and confirm that the connection user can see and read the pilot table. If the required privilege is not exposed, ask the Dremio admin to confirm the supported grant rather than substituting **ALL** or project-wide **SELECT**.

### Step 2: Confirm storage access

As the connection user, query a small pilot table in Dremio. Fabric reads the files directly, so also have the storage owner confirm that Dremio can vend credentials for every table location.

### Step 3: Generate a personal access token

Skip this step if the connection will use **Organizational account**.

1. Sign in to Dremio as the connection user. Even an admin cannot create a token for another user.
2. Open the user icon › **Account Settings** › **Personal Access Tokens** › **Generate Token**.
3. Enter a **Label** that names the Fabric item, and a **Lifetime**: 30 days by default, 180 at most.
4. Select **Generate** and store the token in your secret store. Dremio shows it only once.
5. Put the expiry date in the handover record and a shared calendar.

A PAT acts with its user's effective privileges, so check other roles and direct grants too. Dremio recommends OAuth tokens over PATs for most uses. For Fabric, use **Organizational account** only when the signed-in identity is associated with the Dremio project; the wizard does not document accepting an arbitrary OAuth token.

### Step 4: Create the mirrored Dremio catalog

1. In the Fabric workspace, select **+ New item** › **Mirrored Dremio catalog**.
2. Reuse a connection only after checking its project and identity. Otherwise create one:

| Field | Value |
| --- | --- |
| Warehouse | The Dremio project name |
| Connection credentials | The connection user's PAT, or **Organizational account** to sign in as yourself |

### Step 5: Choose namespaces and tables

1. On **Choose data**, select the **Catalog scope** and the approved namespaces and tables.
2. Agree **Automatically sync future tables** (on by default) with the data owner. Tables it adds count towards the 500-table limit.
3. Select **Next**, name the item (unique in the workspace) and select **Create**.

Fabric creates a shortcut per table. Namespaces with no tables are not shown.

## Verify

Run the shared checks in [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md). For the Dremio side, ask the table owner to run these one at a time, checking Fabric a few minutes after each:

```sql
CREATE TABLE my_catalog.sales.fabric_probe (id INT, note VARCHAR);
INSERT INTO my_catalog.sales.fabric_probe VALUES (1, 'inserted');
UPDATE my_catalog.sales.fabric_probe SET note = 'updated' WHERE id = 1;
DELETE FROM my_catalog.sales.fabric_probe WHERE id = 1;
```

The test passes when the probe table appears (with automatic sync off, select it first) and each change reaches the SQL analytics endpoint. Use a new probe name for each rerun, because Fabric does not mirror a reused name.

## Limits and data types

| Limit | Detail |
| --- | --- |
| Tables per item | 500, counting selected and automatically synced tables |
| Recreated tables | A table that reuses a dropped table's name is not mirrored, because its storage folder is reused. Dremio is working on a fix |
| Namespace selection | Deselecting a namespace deselects its tables; reselecting it reselects them all |
| Source security | Plan as if Dremio row-access and masking policies do not apply in Fabric; use OneLake security |
| Iceberg conversion | Table features, commit counts and regions: see [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) |

## Operate

### Rotate the personal access token

The connection stops when its PAT expires (30 days by default, 180 at most) or its user is deactivated. Rotate before expiry:

1. As the connection user, generate a new PAT.
2. In Fabric, open **Settings** › **Manage connections and gateways**, edit the Dremio connection and enter the new token.
3. Check that the tables still list and that a query returns rows.
4. Delete the old PAT in Dremio and record the new expiry date.

With **Organizational account**, the connection runs as whoever signed in. Record who that is, and update the connection before they leave.

### Schema and table changes

- Agree schema changes with the table owner: renames and incompatible type changes break conversion.
- Never drop and recreate a mirrored table under the same name.

### Cost notes

Queries use Fabric capacity, and the provider of the storage behind Dremio bills its requests and any egress. The full cost model is in [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md).

### Handover record

- Project, catalog, approved namespaces and the automatic-sync decision
- Connection user, role and grant script
- PAT expiry date and rotation owner, or the **Organizational account** owner
- Storage owner and table locations
- Fabric item, workspace and owner. Plan as if mirrored items cannot change owner: create production items with the identity that will keep them

## Troubleshoot

When a table will not read, find the first check that fails.

![Four checks in order: catalog identity and scope, storage authorisation through credential vending, format conversion in latest_conversion_log.txt, and Fabric consumer access](../assets/diagrams/chapter-26/walkthrough-catalog-access-checkpoints.png)

*Figure 27.2: Four checks before a Dremio table is ready to query. Editable source: [Excalidraw](../assets/diagrams/chapter-26/walkthrough-catalog-access-checkpoints.excalidraw).*

[Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) covers failures common to every catalog source. They include a missing item type (tenant setting), stale data or missing columns (conversion log), and SQL lagging behind Spark (`sys.dm_db_external_tables_log_status` on new metadata sync).

| Symptom | Cause | Fix |
| --- | --- | --- |
| A working connection fails to sign in | The PAT expired or was deleted, or its user was deactivated | Generate a new PAT as that user and update the connection |
| A namespace or table is missing from **Choose data** | No **USAGE** on a folder in the path, or no **SELECT** | Grant **USAGE** on every folder in the path and **SELECT** on the tables |
| A dataset never appears | It is a view, a Reflection or not an Iceberg table | Run the pre-check; mirror the underlying Iceberg table |
| Tables are listed but queries fail | Storage is not reachable, credential vending failed, or conversion or reader access failed | Check vending and reachability first, then the conversion log and consumer permissions |
| A recreated table never appears | It reuses a dropped table's name | Use a new table name |
| The item fails after OAP is turned on | The Dremio connection type is not allowed | Allow it in the data connection rules |

Keep PATs out of screenshots and support tickets.

## Further reading

- [Dremio catalog mirroring overview](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/dremio)
- [Tutorial: Configure mirrored Dremio catalog](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/dremio-tutorial)
- [Limitations in Microsoft Fabric catalog mirroring for Dremio](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/dremio-limitations)
- [Workspace outbound access protection for mirrored catalogs](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-mirrored-catalogs-snowflake-database)
- [Dremio Cloud privileges](https://docs.dremio.com/dremio-cloud/security/privileges/)
- [Dremio personal access tokens](https://docs.dremio.com/dremio-cloud/security/authentication/personal-access-token/)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 26: Azure Databricks Unity Catalog](26%20-%20Azure%20Databricks%20Unity%20Catalog.md) | **Next:** [Chapter 28: AWS Glue](28%20-%20AWS%20Glue.md)
