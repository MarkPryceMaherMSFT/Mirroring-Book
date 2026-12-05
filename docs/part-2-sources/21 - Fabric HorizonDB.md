# Chapter 21: Fabric HorizonDB

> **Part 2: Source Guides**
>
> **Purpose:** Create a Fabric HorizonDB database, prove its automatic mirror, and use its federation and data-delivery paths within the preview's limits.

**Part index:** [Chapters in Part 2](readme.md)

Fabric HorizonDB is a serverless PostgreSQL database that runs as a native Fabric item and is the default database for Fabric apps (see [Using Mirrored Data](../part-1-concepts/09%20-%20Using%20Mirrored%20Data.md)). For a Federated Analytics-enabled preview database, eligible tables mirror to OneLake automatically, so analytics can use a read-only copy instead of the operational endpoint, as with [SQL database in Fabric](17%20-%20SQL%20Database%20in%20Fabric.md).

| Product | What it is | Where to go |
| --- | --- | --- |
| Fabric HorizonDB | Fabric item, mirrored automatically | This chapter |
| Azure HorizonDB | Separate Azure service, generally available | [Azure HorizonDB documentation](https://learn.microsoft.com/azure/horizondb/overview/overview) |
| Azure Database for PostgreSQL flexible server | External source, mirrored through `azure_cdc` | [Azure Database for PostgreSQL](19%20-%20Azure%20Database%20for%20PostgreSQL.md) |

The other two products' setup steps (`azure_cdc`, replication roles, private endpoints, customer-managed keys) do not apply to Fabric HorizonDB. Azure HorizonDB's GA announcement does not change Fabric HorizonDB's preview status.

## At a glance

| Item | Detail |
| --- | --- |
| Status | Preview (announced at Ignite 2026) |
| Mirroring type | Database mirroring (automatic) |
| How data moves | Automatic for eligible tables in a Federated Analytics-enabled database: initial copy, then asynchronous committed changes |
| Gateway | Not needed: mirroring runs inside Fabric |
| Publishing identity | Not applicable: Fabric manages the integration |
| Key limits | Only the creator can connect to PostgreSQL; no PostgreSQL users or roles; no freshness target |
| Last verified | 5 December 2026 |

> **Preview limits:** Only the Microsoft Entra identity that created the database can connect to PostgreSQL; other users, groups, service principals and managed identities cannot, even if you share the item. You cannot create PostgreSQL users or roles. Mirroring has no freshness guarantee, and data delivery back to PostgreSQL is an insert-only Full copy. Use HorizonDB for single-developer prototypes, and never share the creator's token.

## How it works

Fabric groups three integration paths under the name Federated Analytics. Each has its own health and freshness:

| Path | Direction | Use it when |
| --- | --- | --- |
| Database mirroring | HorizonDB to OneLake | Analytics needs a copy of eligible tables |
| Federated queries | PostgreSQL to Fabric data | A query needs Fabric data without copying it |
| Data delivery | Fabric to HorizonDB tables | An application needs an analytical result as local rows |

For mirroring, the service checks each table's key and types, makes an initial copy of each eligible table, then applies committed changes asynchronously; a read-only SQL analytics endpoint exposes the copy. Each table has its own state: healthy, initialising, unsupported, suspended or reseeding. Nothing writes back into the mirrored Delta tables: results go back to PostgreSQL only through data delivery.

### Announced and documented

The [Ignite announcement](https://techcommunity.microsoft.com/blog/adforpostgresql/horizondb-postgresql-for-enterprises-developers-and-agents-on-azure-and-fabric/4573498) goes further than the preview documentation. Plan on the documented behaviour:

| Announced at Ignite | Documented for the preview |
| --- | --- |
| Compute pauses after five idle minutes | An idle database can pause where scale to zero is enabled; no fixed interval |
| Databases provision in seconds | Creation is asynchronous; wait for it to finish |
| CPU or GPU pushdown to Fabric Data Warehouse | Eligible operations push down; check with `EXPLAIN (VERBOSE)` |
| Synced Tables with snapshot or continuous sync | A Copy job does an insert-only Full copy into staging; you write the publish step |

## Before you start

- A workspace where the preview is enabled for your tenant, capacity and region, and its **Contributor** or **Admin** role.
- Confirm that Federated Analytics is enabled for the preview database; automatic mirroring and the managed federation objects depend on that integration ([mirroring overview](https://learn.microsoft.com/fabric/database/horizondb/mirroring-overview#how-mirroring-works)).
- One agreed creator, because only that identity can connect.
- Synthetic data. Every eligible table is mirrored, with no documented way to exclude one, so keep sensitive columns out until analytical access is approved.

Before you load a schema, run the checks on the [mirroring limitations](https://learn.microsoft.com/fabric/database/horizondb/mirroring-limitations) page. This one finds tables without a primary key:

```sql
SELECT table_namespace.nspname AS schema_name,
       table_class.relname AS table_name
FROM pg_catalog.pg_class AS table_class
JOIN pg_catalog.pg_namespace AS table_namespace
  ON table_namespace.oid = table_class.relnamespace
LEFT JOIN pg_catalog.pg_constraint AS primary_key
  ON primary_key.conrelid = table_class.oid AND primary_key.contype = 'p'
WHERE table_class.relkind = 'r'
  AND table_namespace.nspname NOT IN ('pg_catalog', 'information_schema')
  AND primary_key.oid IS NULL
ORDER BY table_namespace.nspname, table_class.relname;
```

This one finds long-running transactions, which delay mirroring. Confirm with a session's owner before you end it:

```sql
SELECT activity.pid, activity.usename, activity.application_name,
       activity.xact_start,
       clock_timestamp() - activity.xact_start AS transaction_age,
       activity.state
FROM pg_catalog.pg_stat_activity AS activity
WHERE activity.xact_start IS NOT NULL
  AND activity.pid <> pg_backend_pid()
ORDER BY activity.xact_start;
```

The same page has a column-type query on `information_schema.columns`; compare its output with each table's mirroring status.

## Network

No network setup is needed for mirroring. Clients connect to the PostgreSQL endpoint over TLS, using the settings in the item's connection pane; never disable certificate validation. Private-network, cross-region and cross-workspace options are limited to those in [Fabric HorizonDB limitations](https://learn.microsoft.com/fabric/database/horizondb/limitations).

## Set up

### Step 1: Create the database

1. In the workspace, select **+ New item** and choose **HorizonDB database (preview)**.
1. Enter a unique name and select **Create**.
1. Wait for creation to finish. It runs asynchronously, so do not create a duplicate meanwhile.

![The New item dialog, searched for "PostgreSQL Database", showing one card: HorizonDB database (preview)](../assets/setup/horizondb/create-horizondb-item.png)

*Figure 21.1: Creating the database from + New item. Image: Microsoft, from [Create a HorizonDB database](https://learn.microsoft.com/fabric/database/horizondb/create), CC BY 4.0.*

### Step 2: Check the connection

In the database's **New Query** editor, run:

```sql
SELECT
    current_database() AS database_name,
    current_user AS signed_in_user,
    current_setting('server_version') AS server_version,
    clock_timestamp() AS checked_at;
```

Confirm the creator identity. The service launched on PostgreSQL 17 but is versionless, so read `server_version` rather than assume it. The database is `postgres`, not the item's name. Never put an access token in a script.

### Step 3: Load data and find the mirror

1. Create synthetic tables with [Create tables and load sample data](https://learn.microsoft.com/fabric/database/horizondb/create-table).
1. In the workspace, open the mirroring item associated with the database and check each table's status. A ready database does not mean a usable analytical copy.
1. When the initial copy finishes, open the SQL analytics endpoint and note its schema and table names, which can differ from PostgreSQL (for example, `_public`).

## Verify

Create a probe table in PostgreSQL. After its initial copy, change it and note the commit time:

```sql
CREATE TABLE public.mirror_probe (probe_id integer PRIMARY KEY, note varchar(40) NOT NULL);
INSERT INTO public.mirror_probe VALUES (1, 'baseline'), (2, 'before-update');
-- after the initial copy:
INSERT INTO public.mirror_probe VALUES (3, 'insert-check');
UPDATE public.mirror_probe SET note = 'update-check' WHERE probe_id = 2;
DELETE FROM public.mirror_probe WHERE probe_id = 1;
SELECT clock_timestamp() AS committed_at;
```

Read it in the SQL analytics endpoint, with the schema name it shows, until it returns keys 2 and 3 with row 2 updated:

```sql
SELECT probe_id, note FROM <endpoint_schema>.mirror_probe ORDER BY probe_id;
```

Record the delay, then have a real analytical reader, not the creator, run the same read before you share the endpoint. For business tables, compare row counts and the latest source update timestamp on both sides.

## Limits and data types

- **Not mirrored:** views, materialized views, foreign, temporary and unlogged tables, sequences, functions, procedures and extension-owned objects.
- **Keys:** give every table you want mirrored a primary key. A key does not guarantee eligibility; its types and later DDL must be supported too.
- **Types:** check each table's status. Do not assume support for extension types, domains, arrays, ranges, large values or user-defined types.
- **Numbers:** no freshness target, table count or size limit is published; do not borrow other products' figures.
- **Schema changes:** changing a column, key, name or type, truncating or dropping a table, or moving it between schemas can suspend the table or restart its initial copy. If a table is suspended, keep the error and fix only the condition its status shows.
- **Reseeding:** mirroring resumes from the last valid durable position when possible. A lost position, retention overrun or incompatible DDL can force a reseed. Use the supported repair workflow or contact support; do not edit service-owned extensions or mirroring metadata. Validate the new copy before treating it as current.

## Operate

Follow [Monitor Fabric HorizonDB mirroring](https://learn.microsoft.com/fabric/database/horizondb/mirroring-monitor). In the pilot, name owners for PostgreSQL, mirroring, the endpoint and each consumer; approve every table that reaches OneLake; agree who holds the creator identity; and set the maximum data age each consumer accepts.

The mirror is not an operational backup. For regional recovery, Microsoft's [HorizonDB disaster recovery guidance](https://learn.microsoft.com/fabric/security/experience-specific-guidance#horizondb-database) describes keeping secure off-region `pg_dump` exports and restoring into a separate HorizonDB database in a supported region. That restores the state at export time, not the original database or its mirroring position.

### Query Fabric data from PostgreSQL

The service-managed `pg_fabric_fdw` extension exposes Fabric warehouse and SQL analytics endpoint tables as read-only foreign tables. The default server, `fabric_dw`, points at the database's own endpoint; do not drop or change it. Importing creates metadata, not a copy of the rows. Replace `horizon_sample` and the table list with the names your endpoint shows:

```sql
CREATE SCHEMA IF NOT EXISTS fabric_mirror;
IMPORT FOREIGN SCHEMA horizon_sample LIMIT TO (customers, orders)
    FROM SERVER fabric_dw INTO fabric_mirror;
```

Read the **Fabric SQL** line of the plan to see what runs in Fabric:

```sql
EXPLAIN (VERBOSE, COSTS OFF)
SELECT order_row.status, count(*) AS order_count, sum(order_row.total) AS order_total
FROM fabric_mirror.orders AS order_row
GROUP BY order_row.status
ORDER BY order_row.status;
```

If that line contains the grouping and aggregates, the plan pushes that work to Fabric; a local Aggregate, Hash Join or Sort plans that operation in PostgreSQL. `EXPLAIN` without `ANALYZE` does not execute the query and, with the default settings, does not validate remote availability. Also run a bounded read of the imported table to prove data access. Use selective predicates, result limits and `statement_timeout`; `fabric_fdw.max_retrieved_rows` is an estimate-based planning guardrail, not an exact runtime row cap. To reach a separate warehouse, follow [Query Fabric data from a HorizonDB database](https://learn.microsoft.com/fabric/database/horizondb/query-fabric-data).

### Deliver results back to PostgreSQL

Microsoft's [Copy job procedure](https://learn.microsoft.com/fabric/database/horizondb/load-fabric-data-copy-job) loads a bounded Fabric result into a staging table:

| Copy job setting | Value |
| --- | --- |
| Destination connector | **Azure Database for PostgreSQL** |
| Host and database | Host from the item's connection pane; database `postgres` |
| Authentication kind | **Organizational account**, as the creator |
| Read method | **Full copy**, into a staging table, not the serving table |

Plan for an insert-only load: the preview promises no change capture, delete propagation or conflict resolution. First create the serving and staging tables from the linked procedure; the serving table needs the `customer_id` primary key used by the upsert. Run one load-and-publish cycle at a time. Empty staging before the full snapshot, but never truncate it again until the completed batch is validated and published. Validate the staged batch (row count, duplicate keys, ranges), then publish it in one transaction, here using that procedure's tables:

```sql
BEGIN;
INSERT INTO analytics_ops.customer_signals
    (customer_id, risk_score, recommended_action, calculated_at, load_batch_id, loaded_at)
SELECT DISTINCT ON (stage.customer_id)
       stage.customer_id, stage.risk_score, stage.recommended_action,
       stage.calculated_at, stage.load_batch_id, now()
FROM analytics_ops.customer_signals_stage AS stage
WHERE stage.load_batch_id = '<batch-id>'
ORDER BY stage.customer_id, stage.calculated_at DESC, stage.loaded_at DESC
ON CONFLICT (customer_id) DO UPDATE
SET risk_score = EXCLUDED.risk_score,
    recommended_action = EXCLUDED.recommended_action,
    calculated_at = EXCLUDED.calculated_at,
    load_batch_id = EXCLUDED.load_batch_id,
    loaded_at = EXCLUDED.loaded_at
WHERE analytics_ops.customer_signals.calculated_at <= EXCLUDED.calculated_at;
COMMIT;
```

`ON CONFLICT` makes the publish safe to rerun, and the final `WHERE` stops an older result overwriting a newer one. Missing source rows delete nothing, so choose a deletion policy. If a load fails, leave the serving table untouched.

### Security and cost

- **Access:** access to the mirrored copy is separate from PostgreSQL access. Set Fabric permissions on the SQL analytics endpoint, models and reports; see [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md) and [Secure mirrored Fabric HorizonDB data](https://learn.microsoft.com/fabric/database/horizondb/mirroring-secure).
- **Cost:** paused compute is not billed. Storage, the mirrored copy, federated queries and Copy jobs are metered separately, so confirm the preview terms and watch [Fabric HorizonDB usage reporting](https://learn.microsoft.com/fabric/database/horizondb/usage-reporting). Do not assume other sources' free mirrored storage applies.

## Troubleshoot

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| **HorizonDB database (preview)** missing from **+ New item** | Preview not enabled, or no Contributor or Admin role | Check enablement and your role |
| Another user or service principal cannot connect | Creator-only access | Use the creator identity |
| Connection times out after an idle period | The database is resuming | Retry with a finite timeout; do not replay a write with an unknown outcome |
| Table missing from the SQL analytics endpoint | Not yet copied, unsupported or suspended; or a different schema name | Check its status and key; look for names such as `_public` |
| Analytical data behind the source | Long-running transactions, write bursts or a reseed | Compare counts and timestamps; check `pg_stat_activity` |
| `pg_fabric_fdw` or `fabric_dw` missing | Provisioning or preview enablement | Do not run `CREATE EXTENSION`; contact support |
| Copy job succeeds but the serving table is unchanged | Publish step failed or not run | Check the batch ID and publish transaction |

## Further reading

- [What is Microsoft Fabric HorizonDB?](https://learn.microsoft.com/fabric/database/horizondb/overview)
- [Database mirroring in Microsoft Fabric HorizonDB](https://learn.microsoft.com/fabric/database/horizondb/mirroring-overview)
- [Mirroring limitations for Microsoft Fabric HorizonDB](https://learn.microsoft.com/fabric/database/horizondb/mirroring-limitations)
- [Troubleshoot Microsoft Fabric HorizonDB mirroring](https://learn.microsoft.com/fabric/database/horizondb/mirroring-troubleshooting)
- [Introducing Microsoft Fabric HorizonDB](https://techcommunity.microsoft.com/blog/ADforPostgreSQL/introducing-microsoft-fabric-horizondb-serverless-postgresql-for-applications-an/4572455)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 20: Azure Database for MySQL](20%20-%20Azure%20Database%20for%20MySQL.md) | **Next:** [Chapter 22: Snowflake](22%20-%20Snowflake.md)
