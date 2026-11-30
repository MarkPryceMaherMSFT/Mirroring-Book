# Chapter 25: Catalog Federation: Mirroring Metadata, Not Data

> **Part 2: Source Guides**
>
> **Purpose:** Explain how Fabric mirrors a catalog instead of its data, compare the six catalog sources, and give the checks their chapters share.

**Part index:** [Chapters in Part 2](readme.md)

Most mirroring copies rows into OneLake. Catalog federation does not. Fabric reads the source's catalog, creates an item with one OneLake shortcut per table, and every query reads the files where they already live. Each source chapter covers its own setup, permissions, limits and fixes.

## How metadata mirroring works

When you create a mirrored catalog, Fabric:

1. Signs in to the source catalog with the connection's credential.
2. Reads the namespaces or schemas, tables, columns and storage locations you select.
3. Creates a mirrored catalog item with one OneLake shortcut for each eligible table.
4. Keeps the item in step with the catalog. With automatic sync on, new tables appear and dropped tables disappear.

Queries from the SQL analytics endpoint, Spark or Power BI follow the shortcuts to the source's storage. [How Data Moves: Push, Pull and Shortcuts](../part-1-concepts/03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md) compares this shortcut method with push and pull.

Microsoft's announcements call this family *catalog federation*. The Fabric documentation calls the items *mirrored catalogs*, and this book calls the mechanism *metadata mirroring*. All three mean the same thing.

### How it differs from database mirroring

| | Database mirroring | Metadata mirroring |
| --- | --- | --- |
| What Fabric copies | Rows: an initial snapshot, then changes | Catalog metadata only |
| Landing zone and replicator | Yes | No |
| Where the data lives | Delta tables in OneLake | The source's own storage |
| What decides freshness | Change capture and replication | Source commits, metadata sync and, for Iceberg, format conversion |
| Free mirrored-storage allowance | Up to 1 TB per capacity unit | Does not apply: nothing is stored in OneLake |
| Load on the source | Initial snapshot and change capture | Catalog API calls, then storage reads at query time |

No copy does not mean no delay. A change appears only after the source commits it, Fabric syncs the metadata and, for Iceberg, OneLake regenerates the Delta metadata. Both types are read-only in Fabric.

### Where Azure Databricks fits

Azure Databricks Unity Catalog mirroring works the same way: metadata plus shortcuts. It differs from the rest of the family in three ways. It reads Delta tables natively, so no Iceberg conversion runs. It is GA and has its own item type, **Mirrored Azure Databricks catalog**. And it is the only catalog source that can use a gateway: a VNet data gateway for a private Databricks workspace. [Azure Databricks Unity Catalog](26%20-%20Azure%20Databricks%20Unity%20Catalog.md) covers it in full.

## Compare the sources

### What each source mirrors

| Source | Catalog Fabric reads | Table format | Data stays in | Fabric query surface | Chapter |
| --- | --- | --- | --- | --- | --- |
| Azure Databricks | Unity Catalog | Delta; pipeline objects have a [support conflict](26%20-%20Azure%20Databricks%20Unity%20Catalog.md#supported-objects) | ADLS Gen2, or OneLake as native storage | SQL analytics endpoint | [Azure Databricks Unity Catalog](26%20-%20Azure%20Databricks%20Unity%20Catalog.md) |
| Dremio | Dremio Iceberg REST catalog | Iceberg with Parquet data files | Object storage that Dremio manages | SQL analytics endpoint | [Dremio](27%20-%20Dremio.md) |
| AWS Glue | AWS Glue Data Catalog (Iceberg REST endpoint) | Iceberg only | Amazon S3 | SQL analytics endpoint | [AWS Glue](28%20-%20AWS%20Glue.md) |
| Google Lakehouse runtime catalog | Iceberg REST catalog (BigLake API) | Iceberg V2 with Parquet | Google Cloud Storage | SQL analytics endpoint | [Google Lakehouse Runtime Catalog](29%20-%20Google%20Lakehouse%20Runtime%20Catalog.md) |
| Azure Monitor | Log Analytics workspace tables | Delta Parquet in Azure Monitor's own storage | Log Analytics | Eventhouse endpoint | [Azure Monitor](30%20-%20Azure%20Monitor.md) |
| CONNECT by AVEVA | CONNECT | Not yet published | Not yet published | Not yet published | [CONNECT by AVEVA](#connect-by-aveva) |

### How you connect and operate

| Source | Catalog sign-in | Storage access | New tables | Status |
| --- | --- | --- | --- | --- |
| Azure Databricks | Organizational account or service principal | Unity Catalog grants; firewalled ADLS also needs workspace identity | Automatic sync (on by default) | GA |
| Dremio | Personal access token (PAT) or organizational account | Dremio vends short-lived credentials | Automatic sync (on by default) | GA announced (November 2026); setup guides still labelled Preview |
| AWS Glue | IAM user access key | The same IAM user reads S3 and KMS keys | Automatic sync (on by default) | GA announced (November 2026); setup guides still labelled Preview |
| Google Lakehouse runtime catalog | Microsoft Entra ID through Google Workload Identity Federation | Catalog service account or the federated identity | Automatic sync (on by default) | GA announced (November 2026); setup guides still labelled Preview |
| Azure Monitor | Workspace identity, service principal or organizational account | Managed by Azure Monitor | Only actively ingesting tables are listed | GA announced (November 2026); setup guides still labelled Preview |
| CONNECT by AVEVA | Not yet published | Not yet published | Not yet published | GA announced (November 2026); no setup guide yet |

The [November announcement](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/onelake-the-unified-foundation-for-data-context-governance-and-ai/5423035#community-5423035-toc-hId--1150312869) labels catalog federation GA, but the detailed source guides still say Preview. Keep their published limits as planning constraints; do not infer that every preview restriction has gone. Dremio, AWS Glue and Google items hold at most 500 tables each, including tables that automatic sync adds. Azure Monitor has a soft limit of about 500.

## How Fabric reads Iceberg tables

This section applies to Dremio, AWS Glue and Google Lakehouse runtime catalog. Azure Databricks and Azure Monitor already store Delta, so no conversion runs.

Fabric engines read Delta. When a shortcut points at an Iceberg table, OneLake generates virtual Delta metadata (a `_delta_log` folder) over the table's existing Parquet files. This is metadata virtualisation: no data is rewritten or copied. Converting the latest Iceberg metadata version takes 5 seconds to 2 minutes. Commit to the source less often than every 2 minutes, or you may see an inconsistent view.

### Iceberg features that block or change conversion

| Source table feature | What happens |
| --- | --- |
| Data files other than Parquet | Not supported |
| Iceberg version | V2 supported; V3 partly: deletion vectors convert, V3-only types, default values and row lineage do not |
| 5,000 or more commits | No conversion; compact the table's metadata first |
| Deletes | Position deletes and V3 deletion vectors become Delta deletion vectors; equality deletes make conversion fail |
| Live files that span more than one partition spec, or changed partition columns after conversion | Conversion fails |
| Bucket, truncate or void partition transforms | Table converts without that partitioning |
| Column rename | Not supported; recreate and reselect the table (Dremio requires a new table name) |
| Type change | Widening (such as int to long) works; narrowing or incompatible changes make conversion fail |
| `time` and V3-only column types | Column dropped (`uuid` becomes binary) |

If conversion **fails**, the table keeps its last good version: it looks healthy but is stale. If a feature is **dropped**, conversion succeeds but a column or the partitioning is missing. The conversion log records both.

Some Fabric engines cannot read data files that carry Iceberg V3 types, even after OneLake drops those columns. Keep V3-only types out of mirrored tables. Sources add their own rules, such as Google's 1 MB limit on `metadata.json`.

### Read the conversion log

To read a table's conversion log, shortcut the table into a Lakehouse (see [Step 3 of the validation](#step-3-read-the-table-from-spark)). Open the table's **...** menu, select **View files**, and open `_delta_log/latest_conversion_log.txt`.

![Lakehouse Tables list with a table's menu open and the View files option highlighted](../assets/setup/chapter-30/google-iceberg-view-files.png)

*Figure 25.1: Use View files on a Lakehouse shortcut to reach the conversion log. Image: Microsoft, from [Use Iceberg tables with OneLake](https://learn.microsoft.com/fabric/onelake/onelake-iceberg-tables), CC BY 4.0.*

The log shows a status, a UTC timestamp, the Iceberg metadata file it used and, on failure, an **Error Category**:

- **USER**: the source table has something OneLake cannot convert. Fix the table, then commit a change; conversion retries after each commit.
- **SYSTEM**: an internal or transient error. Commit a change to retry. If it keeps failing, send support the whole log file.
- **No log file**: conversion was not attempted. Check that the source object is a real Iceberg table with a `metadata` folder.

Never edit the virtual log or the source manifests to force a refresh.

## Before you start: shared prerequisites

### In Fabric

- A workspace other than My workspace, on an F SKU or a trial capacity. Trusted workspace access for firewalled ADLS needs a purchased F SKU.
- Contributor or higher on the workspace for whoever creates the item.
- The mirrored catalog tenant setting. The Dremio, AWS Glue and Google guides name it **Enable new mirrored catalog items (Preview)**. The Azure Monitor guide places it at **OneLake catalog** › **Govern** › **Configurations** › **Tenant settings** › **Mirrored catalog item**.

### At the source

Every catalog source has two permission layers. Get both right before you open Fabric:

1. **Catalog permissions** let Fabric list namespaces and tables, for example Unity Catalog `EXTERNAL USE SCHEMA` or AWS Glue `glue:Get*`.
2. **Storage permissions** let Fabric read the files, for example ADLS ACLs, Dremio credential vending, `s3:GetObject` or `kms:Decrypt`.

A table that appears in Fabric has passed only the first layer. Start with one namespace and one table you can change on demand.

Source security does not travel with the catalog. Unity Catalog grants, Lake Formation filters, Google row and column policies and Azure Monitor table-level protection are not enforced on the mirrored item. Plan OneLake security before you share anything; see [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md).

Agree two more things with the data owner. Automatic sync exposes future tables, so turn it off for a fixed pilot. And others in the workspace can reuse a connection's credential, so share connections as carefully as source access.

## Network

| Question | Dremio, AWS Glue, Google | Azure Monitor | Azure Databricks |
| --- | --- | --- | --- |
| Must the source be reachable from the internet? | Yes: the catalog endpoint and every table's storage | Yes: Fabric uses public endpoints | Public workspace: yes; private workspace: use a VNet data gateway |
| Data gateway? | Not supported | Not supported | VNet data gateway only; on-premises data gateway not supported |
| Source firewall or private endpoint? | Not supported | Not supported | ADLS firewall: workspace identity plus trusted workspace access |
| Fabric workspace outbound access protection (OAP)? | Supported (Preview) | Supported (Preview) | Not listed as supported |
| Fabric Private Link? | Not supported: Iceberg virtualisation is unavailable | Not listed as supported | Not listed as supported |

- **Reachable is not anonymous.** Keep authentication on catalogs and buckets.
- **Outbound access protection (Preview).** A workspace admin allows the provider's connection type as a whole, not just one catalog endpoint. Get approval for that provider-wide rule. Endpoint exceptions are not supported, and the backing storage needs no rule of its own.
- **Regions.** Iceberg virtualisation is not available in Qatar Central or Norway West. Source storage can sit in another region or cloud; cross-region reads may add egress.
- **Lakehouse shortcuts.** A Lakehouse shortcut to a mirrored catalog is OneLake-to-OneLake, so keep that Lakehouse on a capacity in the mirrored item's region.

[Appendix B: Data Gateway Reference](../appendix/gateway-reference.md) lists gateway support for every source.

## Credentials and ownership

Every catalog connection runs on one stored credential. When it expires or its owner leaves, sync stops. Plan rotation on day one.

| Source | Credential | What breaks it | What to do |
| --- | --- | --- | --- |
| Dremio | Personal access token | Expiry: 30 days by default, 180 at most | Record the expiry; update the connection before it lapses |
| AWS Glue | IAM user access key | Rotating, disabling or deleting the key; revoked Glue, S3 or KMS rights | Update the connection, verify, then disable the old key |
| Google Lakehouse runtime catalog | Microsoft Entra identity bound in Google IAM by object ID | The person leaving; a recreated identity with a new object ID | Bind the replacement before removing the old binding |
| Azure Monitor | Workspace identity, service principal or organizational account | Creator leaving or losing access; expired secret | Use workspace identity or a service principal in production |
| Azure Databricks | Organizational account or service principal | Expired sign-in or secret; removed grants | Rotate through the connection owner |

Rotate in the same order everywhere. Add the new credential, update the Fabric connection, check the table list and a data read, then retire the old one.

Microsoft's mirroring troubleshooting guide says mirrored databases do not support ownership change; it does not establish the catalog rule. Record the item owner and a backup connection owner, use the connector's documented authentication, and plan recreation if ownership cannot transfer. Do not assume every catalog supports creation with an automation identity.

## Validate a mirrored catalog

Run these checks on a pilot table before you widen the scope. They apply to every source with a SQL analytics endpoint. [Azure Monitor](30%20-%20Azure%20Monitor.md) uses KQL in its Eventhouse endpoint instead.

### Step 1: Compare the table lists

Count the tables Fabric shows and compare them with the source for the same scope. Excluded objects should stay absent. Empty schemas and namespaces are not shown.

### Step 2: Spot-check rows in the SQL analytics endpoint

Open the item's SQL analytics endpoint. Use the schema and table names Fabric generated, and run the same checks at the source:

```sql
-- Row count: compare with the source
SELECT COUNT_BIG(*) AS row_count FROM [sales].[orders];

-- Freshness: compare with MAX of the same column at the source
SELECT MAX([updated_at]) AS latest_change FROM [sales].[orders];

-- Columns: compare with the source schema to catch dropped columns
SELECT COLUMN_NAME, DATA_TYPE
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = 'sales' AND TABLE_NAME = 'orders'
ORDER BY ORDINAL_POSITION;
```

A listed table that fails here points to storage access, not catalog access. If the source and the conversion log are current but the endpoint lags behind Spark, check metadata sync. On an endpoint using **new metadata sync**, run:

```sql
SELECT * FROM sys.dm_db_external_tables_log_status;
```

`last_update_time_utc` shows each table's last sync, and `is_blocked = 1` flags a blocked attempt. The DMV requires new metadata sync. On either version, select **Refresh** in the endpoint's Explorer toolbar to request a sync, then compare freshness again. [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) explains metadata sync.

### Step 3: Read the table from Spark

1. Open or create a Lakehouse in the same workspace.
2. Under **Tables**, select **New shortcut**, then **Microsoft OneLake**, not an external source such as Amazon S3.
3. Select the mirrored catalog item, then **Next**.
4. Select the tables, then **Create**.

![New shortcut dialog with the Microsoft OneLake tile highlighted under Internal sources and external storage tiles below it](../assets/setup/chapter-26/onelake-select-source.png)

*Figure 25.2: Choose Microsoft OneLake to shortcut a mirrored catalog into a Lakehouse. Image: Microsoft, from [Create a same-tenant OneLake shortcut](https://learn.microsoft.com/fabric/onelake/shortcuts/create-onelake-shortcut), CC BY 4.0.*

Keep the default **Pass-through** access unless your design needs a delegated identity. Then query the shortcut from a notebook attached to the Lakehouse, replacing `orders` with its qualified table name:

```python
spark.sql("SELECT COUNT(*) AS row_count, MAX(updated_at) AS latest_change FROM orders").show()
```

The results should match Step 2. If SQL works but Spark fails, check the source chapter's limits.

### Step 4: Test a change and a schema change

1. Ask the source owner to commit one recognisable, non-sensitive row through the normal writer.
2. Rerun the Step 2 queries and record how long the row took to appear.
3. Add a nullable column at the source and commit another row. A schema-only commit may not reconvert an Iceberg table.
4. Rerun the columns query.
5. If automatic sync is on, create an approved table in the selected scope and check that it appears.

### Step 5: Test as a consumer

Give an intended reader access through OneLake security. Then repeat Step 2 as that reader, not as an admin.

## Troubleshoot

These symptoms are shared across the family. Each source chapter adds its own rows.

| Symptom or error | Cause | Fix |
| --- | --- | --- |
| Mirrored catalog card missing from **+ New item** | Tenant setting off | Ask a Fabric administrator to enable it |
| Tables are listed but queries fail | Storage access, not catalog access | Check storage credentials, credential vending, KMS keys and reachability |
| Table missing from the list | Out of scope, no catalog permission or unsupported object | Check the selection, grants and object type |
| Table stuck at an old version | Conversion failed | Read the conversion log; fix USER errors, then commit |
| Columns missing | Conversion dropped an unsupported type | Read the conversion log; change the source type or accept the gap |
| Schema change not visible | Schema-only commit | Commit a data change |
| Item fails after outbound access protection is turned on | Connection type blocked | Allow it in the data connection rules |
| Sync stopped after a credential change | Expired, rotated or revoked credential | Update the connection; check the table list and a read |
| SQL analytics endpoint lags behind Spark | Endpoint metadata sync is behind or blocked | Check `sys.dm_db_external_tables_log_status` on new metadata sync; select **Refresh** on either version |

## Cost

Nothing is copied, so costs land in different places from database mirroring.

| Cost | Who bills it |
| --- | --- |
| Queries from the SQL analytics endpoint, Spark, Power BI and Eventhouse | Fabric capacity |
| OneLake operations through the shortcuts | Fabric capacity; see [OneLake consumption](https://learn.microsoft.com/fabric/onelake/onelake-consumption) |
| Storing the data; catalog and storage requests | The source: ADLS, S3, Cloud Storage, Dremio's storage or Azure Monitor retention |
| Data leaving the source cloud or region | The source cloud's egress charges |
| Mirrored-storage allowance | Does not apply: there is no replica in OneLake |

Reads from S3 or Cloud Storage add request and data-transfer-out charges on every query. Do not count on shortcut caching, which Microsoft does not describe for catalog-created shortcuts. See [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md) for sizing.

## CONNECT by AVEVA

Microsoft's Ignite OneLake post lists CONNECT by AVEVA with Dremio, Azure Monitor, AWS Glue and Google Lakehouse runtime catalog under catalog federation. It says their tables "now appear in OneLake with zero data movement or duplication". It describes catalog federation as built on Apache Iceberg REST catalog APIs, kept in sync with each source, with OneLake shortcuts created automatically.

There is no setup guide for CONNECT by AVEVA yet, so this book has no setup steps for it. When a guide appears, run this chapter's validation steps on a pilot table first.

## Further reading

- [OneLake: The unified foundation for data, context, governance, and AI](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/onelake-the-unified-foundation-for-data-context-governance-and-ai/5423035), Microsoft's catalog federation announcement
- [Use Iceberg tables with OneLake](https://learn.microsoft.com/fabric/onelake/onelake-iceberg-tables)
- [Workspace outbound access protection for mirrored catalogs and Snowflake database](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-mirrored-catalogs-snowflake-database)
- [OneLake consumption](https://learn.microsoft.com/fabric/onelake/onelake-consumption)
- [SQL analytics endpoint performance guidance](https://learn.microsoft.com/fabric/data-engineering/sql-analytics-endpoint-performance)
- [SQL analytics endpoint metadata sync](https://learn.microsoft.com/fabric/data-engineering/sql-analytics-endpoint-metadata-sync)
- [Troubleshoot Fabric mirrored databases](https://learn.microsoft.com/fabric/mirroring/troubleshooting), including the ownership rule

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 24: Azure Cosmos DB and Cosmos DB in Fabric](24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md) | **Next:** [Chapter 26: Azure Databricks Unity Catalog](26%20-%20Azure%20Databricks%20Unity%20Catalog.md)
