# Chapter 19: Azure Database for PostgreSQL

> **Part 2: Source Guides**
>
> **Purpose:** Mirror Azure Database for PostgreSQL flexible server into Fabric, from server preparation to validation and day-to-day operation.

**Part index:** [Chapters in Part 2](readme.md)

Azure Database for PostgreSQL flexible server is Microsoft's managed PostgreSQL service. Mirroring keeps a near real-time, read-only copy of selected tables in OneLake, so reporting stops competing with the application. For PostgreSQL elsewhere, use Open Mirroring: [Open-Source Project Profiles](../part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md) reviews two PostgreSQL publishers. [Fabric HorizonDB](21%20-%20Fabric%20HorizonDB.md) has its own automatic mirror.

## At a glance

| Item | Detail |
| --- | --- |
| Status | GA |
| Mirroring type | Database mirroring |
| How data moves | Push: the server's `azure_cdc` extension publishes Parquet snapshot and change batches to the OneLake landing zone |
| Gateway | Needed for private networks: VNet data gateway (no on-premises gateway) |
| Publishing identity | Server system-assigned managed identity (SAMI) |
| Key limits | 1,000 tables per mirrored database; some type-support lists conflict; plan DDL as a stop and restart |
| Last verified | 5 December 2026 |

## How it works

The Azure portal's **Prepare** workflow installs `azure_cdc`, a Microsoft extension built on PostgreSQL logical decoding (`pgoutput`). For each mirrored database, a background process on the server snapshots the selected tables, then decodes later changes from the write-ahead log (WAL) through one replication slot. It writes both as Parquet files to the OneLake landing zone, signing in with the server's SAMI. The Fabric Replicator applies them to Delta tables for the SQL analytics endpoint, Spark and Power BI.

The Fabric connection is used only for setup, table discovery and status queries. A VNet data gateway, if you use one, carries only that traffic: your data goes straight from the server to OneLake.

![The flexible server's azure_cdc publisher, signed in with the SAMI, sends Parquet batches to the OneLake landing zone; the Fabric Replicator turns them into Delta tables for SQL, Spark and Power BI](../assets/diagrams/chapter-18/diagram-01.png)

*Figure 19.1: How PostgreSQL changes reach Fabric.*

The slot holds WAL until the changes ship, so a stalled publication or a long transaction grows source storage. [Operate](#operate) shows what to watch.

## Before you start

### Check the source and the tenant

- Azure Database for PostgreSQL flexible server, PostgreSQL 14 to 18, on any tier except Burstable.
- The writable primary, never a read replica. The [limitations page](https://learn.microsoft.com/fabric/mirroring/azure-database-postgresql-limitations#server-level-limitations) allows a primary with read replicas and says it serves the snapshot and changes, but the [tutorial](https://learn.microsoft.com/fabric/mirroring/azure-database-postgresql-tutorial#prerequisites) excludes that topology. Confirm support for your server before relying on it; use a writable primary without replicas for a pilot.
- One mirrored database per source database.
- A maintenance window, because **Prepare** restarts the server.
- An active Fabric capacity, and the tenant settings **Service principals can call Fabric public APIs** and **Users can access data stored in OneLake with apps external to Fabric**.
- Workspace **Admin** or **Member** for the creator; Contributors lack the Reshare permission needed to grant the server's identity access.

### Agree owners

| Operator or identity | What it must be able to do |
| --- | --- |
| Azure server administrator | Enable the SAMI, run **Prepare** and restart the server |
| PostgreSQL administrator (`azure_pg_admin` member) | Create the connection role and transfer table ownership |
| Connection role (`fabric_repl` here) | Hold `LOGIN`, `REPLICATION`, `azure_cdc_admin` and database `CREATE`; own every mirrored table |
| Server SAMI | Publish to OneLake; keep **Read** and **Write** on the mirrored database |

### Check tables for keys and unsupported types

Run these in each database you plan to mirror, as the PostgreSQL administrator. `information_schema` shows only tables you hold a privilege on.

Tables without a primary key:

```sql
SELECT t.table_schema, t.table_name
FROM information_schema.tables AS t
LEFT JOIN information_schema.table_constraints AS c
  ON c.table_schema = t.table_schema
 AND c.table_name = t.table_name
 AND c.constraint_type = 'PRIMARY KEY'
WHERE t.table_type = 'BASE TABLE'
  AND t.table_schema NOT IN ('pg_catalog', 'information_schema', 'azure_cdc')
  AND c.constraint_name IS NULL
ORDER BY 1, 2;
```

Such a table still mirrors if it has a non-nullable, non-partial unique index. Otherwise it falls back to full row identity ([Step 4](#step-4-prepare-the-tables)).

Columns to review for the unconstrained-numeric projection or disputed and unsupported types:

```sql
SELECT c.table_schema, c.table_name, c.column_name, c.udt_name,
       c.numeric_precision, c.numeric_scale,
       CASE WHEN c.udt_name = 'numeric' THEN 'unconstrained numeric: Decimal128(38,0)'
            ELSE 'review type support' END AS issue
FROM information_schema.columns AS c
JOIN information_schema.tables AS t
  ON t.table_schema = c.table_schema AND t.table_name = c.table_name
WHERE t.table_type = 'BASE TABLE'
  AND c.table_schema NOT IN ('pg_catalog', 'information_schema', 'azure_cdc')
  AND ((c.udt_name = 'numeric' AND c.numeric_precision IS NULL)
       OR c.udt_name NOT IN ('int2', 'int4', 'int8', 'bool', 'bytea', 'bpchar',
                             'varchar', 'text', 'date', 'float4', 'float8',
                             'numeric', 'oid', 'money', 'time', 'timetz',
                             'timestamp', 'timestamptz', 'uuid'))
ORDER BY 1, 2, 3;
```

Fix unconstrained numeric columns in [Step 4](#step-4-prepare-the-tables). The remaining inventory uses the common supported types rather than treating an omission as proof that a column is dropped. Microsoft's lists disagree for types such as json and jsonb; see [Data types](#data-types). After **Prepare**, run [Step 5](#step-5-run-the-readiness-checks) and verify the selected columns and values in a probe before approving production use.

### Plan the server settings

- **Workers:** budget three more `max_worker_processes` per mirrored database, on top of existing use. The readiness check wants at least 13.
- **Slots and senders:** each mirrored database uses one logical replication slot and one WAL sender (both default to 10).
- **Databases per server:** three by default, six at most (`azure_cdc.max_fabric_mirrors`; the enablement steps call it `max_mirrored_databases`). Each adds about five background processes, so scale up if CPU and memory stay above 80%.
- **Snapshot memory:** `azure_cdc.snapshot_buffer_size` (1,000 MB) per worker, times `azure_cdc.max_snapshot_workers` (3). An export that runs past `azure_cdc.snapshot_export_timeout` (180 minutes) restarts.
- **WAL storage:** Azure fixes `max_slot_wal_keep_size` at -1 ([parameter reference](https://learn.microsoft.com/azure/postgresql/parameters/parameters-replication-sending-servers)), so a stalled slot keeps WAL until the disk fills. Agree headroom and an alert threshold with the DBA.

## Network

Choose how Fabric reaches the server.

| Route or control | PostgreSQL flexible server |
| --- | --- |
| Public access | Supported with **Data gateway: None**, if the server firewall admits Fabric |
| Private endpoint | Supported through a VNet data gateway that can reach the endpoint |
| VNet-integrated server | Supported through a VNet data gateway |
| VNet data gateway | Supported; carries Fabric's connection, not your data |
| On-premises data gateway | Not in Microsoft's setup guide; use a VNet data gateway |
| Publisher to OneLake | Outbound from the server with the SAMI; never through a gateway |
| Fabric inbound protection | Not supported: blocking public access at tenant or workspace level pauses active mirrors and prevents starting new ones |
| Fabric outbound protection | Supported with a data connection rule for the source |

- **Public access:** the tutorial's firewall option that allows Azure services admits any Azure-hosted client, so get the network owner's approval.
- **Private access:** register the `Microsoft.PowerPlatform` resource provider and create the VNet data gateway in a dedicated subnet delegated to `Microsoft.PowerPlatform/vnetaccesslinks`. From that network, confirm the server name resolves to its private address and TCP 5432 is open. [Appendix B: Data Gateway Reference](../appendix/gateway-reference.md) has the procedure.
- **Fabric policies:** see the mirrored database sections of [tenant Private Link](https://learn.microsoft.com/fabric/security/security-private-links-overview), [workspace Private Link](https://learn.microsoft.com/fabric/security/security-workspace-level-private-links-support) and [workspace outbound access protection](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-mirrored-databases).

## Set up

Prepare the server once, then make each database ready. Run source SQL in psql, pgAdmin or Visual Studio Code.

![Azure preparation (SAMI, Prepare, restart) leads to server checks (wal_level, azure_cdc preloaded, worker budget), then per-database checks (azure_cdc registered, ownership, replica identity) before azure_cdc publishes to OneLake](../assets/diagrams/chapter-18/walkthrough-source-preparation.png)

*Figure 19.2: Server preparation and per-database checks. Editable source: [Excalidraw](../assets/diagrams/chapter-18/walkthrough-source-preparation.excalidraw).*

### Step 1: Enable the publisher

1. In the Azure portal, open the server and select **Fabric Mirroring** › **Get Started**.
2. If the page reports no system-assigned identity, follow its link to **Security** › **Identity**, set **System assigned managed identity** to **On** and save. It must be the server's primary identity.
3. Select the databases to mirror, then select **Prepare**.
4. Review the changes (logical WAL, `azure_cdc` preloaded and registered, more workers) and select **Restart** in your window.
5. When the page reports that the server is ready, check the application too.

Do not imitate **Prepare** with your own publication, slot or mirroring flag. Existing servers get `azure_cdc` updates through maintenance; you do not need to re-enable mirroring.

### Step 2: Check the server settings

```sql
SELECT name, setting, pending_restart
FROM pg_settings
WHERE name IN ('wal_level', 'shared_preload_libraries', 'max_worker_processes',
               'max_replication_slots', 'max_wal_senders')
ORDER BY name;

SHOW azure.service_principal_id;

SELECT extname, extversion FROM pg_extension WHERE extname = 'azure_cdc';
```

Expect `logical`, `azure_cdc` in the preload list, no pending restart and a SAMI principal ID. Run the last query in every selected database; if it returns no row, rerun **Prepare** for that database. Never create an `azure_cdc` schema yourself.

### Step 3: Create the connection role

For PostgreSQL authentication, connect to the database to mirror as an `azure_pg_admin` member and run:

```sql
CREATE ROLE fabric_repl LOGIN REPLICATION PASSWORD '<unique-secret-from-approved-vault>';
GRANT azure_cdc_admin TO fabric_repl;
GRANT CREATE ON DATABASE <database_to_mirror> TO fabric_repl;
```

Keep the password in your secret store. The [Azure-side sample](https://learn.microsoft.com/azure/postgresql/integration/concepts-fabric-mirroring#create-a-database-role-for-fabric-mirroring) also grants `CREATEDB` and `CREATEROLE`, unlike the Fabric tutorial. An `Internal error` alone does not establish that either is needed. Check readiness and ownership first; confirm any additional privileges with your DBA and Microsoft support before granting them.

For Microsoft Entra ID authentication (**Organizational account** in Fabric), map the Entra user or group to a PostgreSQL role ([Manage Microsoft Entra roles using SQL](https://learn.microsoft.com/azure/postgresql/security/security-manage-entra-users#manage-microsoft-entra-roles-using-sql)). Check it with `SELECT * FROM pg_catalog.pgaadauth_list_principals(false);`, then grant it `azure_cdc_admin` and `CREATE` on the database. Have the DBA also verify its `LOGIN` and `REPLICATION` attributes, which the [source permission requirements](https://learn.microsoft.com/fabric/mirroring/azure-database-postgresql-limitations#permissions-in-the-source-database) list even though the tutorial's Entra branch omits them.

### Step 4: Prepare the tables

**Ownership.** The connection role must own every mirrored table, because PostgreSQL publications require ownership:

```sql
ALTER TABLE <schema_name>.<table_name> OWNER TO fabric_repl;
```

You must be able to `SET ROLE fabric_repl`, and the role needs `CREATE` on the schema ([PostgreSQL `ALTER TABLE`](https://www.postgresql.org/docs/18/sql-altertable.html)). For `public`, Microsoft's tutorial grants:

```sql
GRANT ALL PRIVILEGES ON SCHEMA public TO fabric_repl;
```

Get the DBA's approval for this schema-wide grant, and check jobs that alter these tables as the old owner.

**Row identity.** Prefer a primary key, then a non-nullable, non-partial unique index; a nullable one fails during replication. Tables with neither are mirrored with full row identity, which you can also set yourself:

```sql
ALTER TABLE <schema_name>.<table_name> REPLICA IDENTITY FULL;
```

Full identity logs every column on each update and delete, and one unsupported column type then blocks the table. Give large or busy tables a key.

**Bare numeric.** A PostgreSQL column declared as `numeric` or `decimal` without precision and scale is unconstrained at the source, but this connector projects it to `Decimal128(38,0)` before writing to OneLake. Agree an explicit precision and scale with the application owner, check ranges and rounding, then run:

```sql
ALTER TABLE <schema_name>.<table_name>
    ALTER COLUMN <column_name> TYPE numeric(<precision>, <scale>);
```

Use a precision no greater than 38 and a scale between zero and that precision for the analytical decimal contract. The alteration can rewrite the table under a lock and round existing values, so rehearse it before the table joins the mirror. Later DDL needs a planned stop and restart.

### Step 5: Run the readiness checks

Open a new session as the connection role itself, not as an administrator using `SET ROLE`, in each prepared database:

```sql
SELECT * FROM azure_cdc.check_prerequisites();
SELECT * FROM azure_cdc.get_all_tables_mirror_status();
```

The first returns `OK` or status codes such as `USER_NOT_CDC_ADMIN`. The second rates each table. `HAS_PRIMARY_KEY` and `HAS_UNIQUE_INDEX` are good, and `NO_INDEX_FULL_IDENTITY` is a warning. The source readiness function lists `UNSUPPORTED_DATA_TYPE` as a warning, but Fabric's table picker can report it as an error. Fix blocking errors such as `NOT_TABLE_OWNER` with [Troubleshoot](#troubleshoot), and record any warnings the data owner accepts.

### Step 6: Create a probe table

Create it before the mirror, so the snapshot carries the baseline row. The `numeric(12,2)` and `timestamptz` columns double as a type test.

```sql
CREATE TABLE public.fabric_probe (
    probe_id   int PRIMARY KEY,
    marker     varchar(30) NOT NULL,
    amount     numeric(12,2),
    changed_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.fabric_probe OWNER TO fabric_repl;
INSERT INTO public.fabric_probe (probe_id, marker, amount)
VALUES (1, 'baseline', 10.25);
```

### Step 7: Create and start the mirror

1. In the Fabric workspace, select **New item** › **Mirrored Azure Database for PostgreSQL**.
2. Under **New sources**, select **Azure Database for PostgreSQL**, or an existing connection.
3. Enter **Server** as `<server-name>.postgres.database.azure.com` and **Database** as the database name.
4. Set **Data gateway** to **None** for public access, or to your VNet data gateway.
5. Choose **Basic** or **Organizational account** to match Step 3. Leave **Use encrypted connection** selected and **This connection can be used with on-premises data gateway and VNET data gateway** cleared.
6. Select **Connect**, then review the table list and warnings.
7. For a first deployment, clear **Mirror all data** and select tables, including `fabric_probe`. With **Mirror all data**, new tables join automatically; above 1,000 tables, only the first 1,000 by schema and table name are mirrored.
8. Select **Mirror database**, then **Monitor replication**. Wait until every table shows **Running** and a completion date.

## Verify

### Run the probe test

Make each change on the source, run the Fabric check, and wait for the result before the next change.

PostgreSQL (source), insert:

```sql
INSERT INTO public.fabric_probe (probe_id, marker, amount)
VALUES (2, 'inserted', 20.50);
```

Fabric (T-SQL), after each change:

```sql
SELECT probe_id, marker, amount, changed_at
FROM public.fabric_probe
ORDER BY probe_id;
```

PostgreSQL (source), update:

```sql
UPDATE public.fabric_probe
SET marker = 'updated', amount = 21.75, changed_at = now()
WHERE probe_id = 2;
```

PostgreSQL (source), delete:

```sql
DELETE FROM public.fabric_probe WHERE probe_id = 2;
```

It passes when row 1 arrived with the snapshot, row 2 appears, changes and disappears, `amount` keeps two decimal places and `changed_at` matches the source. Never test deletes with `TRUNCATE`, which mirroring does not support. For real tables, compare `count(*)` on both sides in a quiet period: **Rows replicated** counts changes, not rows.

### Check freshness

Use the baseline row as a heartbeat. On the source:

```sql
UPDATE public.fabric_probe
SET marker = 'heartbeat', changed_at = now()
WHERE probe_id = 1;
```

Rerun the Fabric query until row 1 shows the new `changed_at`; the wait is your end-to-end lag. If OneLake has the change but SQL does not, use Explorer **Refresh**. On endpoints using new metadata sync (V2), `sys.dm_db_external_tables_log_status` shows the last Delta version picked up for each table. The workspace setting does not upgrade existing endpoints; see [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md).

## Limits and data types

| Limit | Detail |
| --- | --- |
| Tables | 1,000 per mirrored database; removing a table deletes its data from OneLake |
| Table types | Regular tables only: no views, materialized views, foreign, partitioned or TOAST tables, or TimescaleDB hypertables |
| Names | Special characters in column names are supported; older mirrors may need a settings update or restart. Table-name readiness errors still need investigation |
| Schemas | New mirrors keep source schemas; older mirrors fold the schema into the table name |
| DDL and `TRUNCATE` | `TRUNCATE` is not supported; plan DDL as a stop and restart ([Change schemas safely](#change-schemas-safely)) |
| Sequences | Values arrive in their columns; sequence state is not mirrored |
| High availability | Mirroring continues after failover on PostgreSQL 17 and later; on earlier versions, restart it |
| Restore and upgrade | Reconfigure mirroring after point-in-time restore; disable it before a major-version upgrade and re-enable it after |
| Change volume | Throttled above 1 TB of change data per mirrored database per day |
| Permissions | Source permissions are not copied; recreate access in Fabric |

### Data types

- **Bare numeric:** the [troubleshooting guide](https://learn.microsoft.com/fabric/mirroring/azure-database-postgresql-troubleshoot#troubleshoot-error--warning-messages-during-table-selection-for-mirroring) documents `Decimal128(38,0)` for source columns with no declared precision or scale. That zero-scale OneLake projection cannot preserve fractional precision; it is not PostgreSQL's storage behaviour and does not describe every `numeric(p,s)` column. [PostgreSQL itself preserves unconstrained numeric fractions](https://www.postgresql.org/docs/18/datatype-numeric.html#DATATYPE-NUMERIC-DECIMAL). The [connector limits](https://learn.microsoft.com/fabric/mirroring/azure-database-postgresql-limitations#column-level) separately warn that numeric values exceeding precision 38 appear as NULL. Test both the snapshot and later changes with the precision and scale you need.
- **Type-support conflict:** the [limitations page](https://learn.microsoft.com/fabric/mirroring/azure-database-postgresql-limitations#column-level) excludes json, jsonb, xml, interval, network, range, geometric and text-search types, while the [troubleshooting guide](https://learn.microsoft.com/fabric/mirroring/azure-database-postgresql-troubleshoot#troubleshoot-error--warning-messages-during-table-selection-for-mirroring) includes many of them. Bit/varbit, pg_lsn, pg_snapshot and txid_snapshot remain outside the common list. Do not promise a mapping or assume that only the column is omitted: use the readiness result and a value-level probe, and obtain source-specific confirmation for a disputed type.

## Operate

### Hand over

Record the server, database, item, connection and SAMI IDs, the selected tables, ownership changes, accepted warnings, network route and probe results. Agree owners: the DBA for WAL, storage and DDL; the connection owner for credentials; the Fabric operator for capacity and alerts. Recreate source access rules in Fabric ([Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md)).

### Monitor the source

Fabric's monitor shows table status ([Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md)). On the server, as its administrator:

```sql
-- Errors: system-wide, then for one publication
SELECT * FROM azure_cdc.get_health_status('', '');
SELECT azure_cdc.list_tracked_publications();
SELECT * FROM azure_cdc.get_health_status('<database_name>', '<publication_name>');

-- Publication state and snapshot progress
SELECT * FROM azure_cdc.tracked_publications;

-- WAL held back by each logical slot
SELECT slot_name, active,
       pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)) AS retained_wal
FROM pg_replication_slots
WHERE slot_type = 'logical';

-- WAL written since the last batch shipped to OneLake
SELECT publication_id,
       pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(),
                                      max(last_written_lsn))) AS since_last_batch
FROM azure_cdc.tracked_batches
GROUP BY publication_id;

-- Sessions holding a transaction open
SELECT * FROM pg_stat_activity WHERE state = 'idle in transaction';
```

- Each mirroring slot should show `active` as true.
- `since_last_batch` grows while nothing ships. That is normal on an idle database but means a stuck publisher on a busy one.
- Alert on retained WAL as a share of free storage (for example 10%), and on sessions idle in a transaction.
- Alert on the Azure metrics **Storage Used** and **Maximum Used Transaction IDs** ([logical replication monitoring](https://learn.microsoft.com/azure/postgresql/configure-maintain/concepts-logical#monitor)).
- Never drop a mirroring slot or delete `azure_cdc` metadata to free space: a lost slot means a full reseed.

### Change schemas safely

The [limitations guide](https://learn.microsoft.com/fabric/mirroring/azure-database-postgresql-limitations#table-level) requires a stop and restart for changes to existing tables, while the [troubleshooting guide](https://learn.microsoft.com/fabric/mirroring/azure-database-postgresql-troubleshoot#data-definition-language-ddl-operations-supported-on-source-database) describes add/drop/rename-column behaviour and a primary-key change continuing. Use the conservative stop/restart boundary, which reseeds every table, unless the specific operation has been confirmed and rehearsed on your configuration. Continuing column changes can leave NULLs in the new or old column for some rows.

### Rotate credentials and protect the identity

- Rotate the password (`ALTER ROLE fabric_repl PASSWORD '<new-secret>';`), then update the connection in **Settings** › **Manage connections and gateways**.
- Never turn the SAMI off and on, because the new identity breaks publishing. Keep its **Read** and **Write** on the mirrored database.

### Pause, restart and recover

| Event | Result | Action |
| --- | --- | --- |
| Capacity paused or deleted | Mirroring stops | Resume the capacity, select **Stop replication**, then **Mirror database** (full reseed) |
| Capacity resumed | Mirroring does not resume | Stop and start replication (full reseed) |
| Capacity throttled | Mirroring pauses | Wait or scale up; it continues on its own |
| Workspace deleted | The server may still publish | Run `SELECT azure_cdc.list_tracked_publications();`, then `SELECT azure_cdc.stop_publication('<publication_name>');` |
| Persistent resource errors | Mirroring is disabled to protect the server | Fix the cause, then start replication |

Stopping keeps the tables in OneLake; starting again reseeds every table. Deleting the mirrored database removes the replication slot. Storage is billed while a capacity is paused.

### Cost

On provisioned Fabric capacity, core replication compute is free and eligible storage is included up to the capacity's allowance ([Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md)). Keep the server and capacity in one region to avoid egress charges, and budget source capacity for the workers, WAL storage and snapshot.

## Troubleshoot

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| `Internal error` when you create the mirror | A missed grant or table owner | Run the readiness checks as the connection role |
| `schema "azure_cdc" does not exist`, `CDC_ADMIN_ROLE_NOT_EXISTS`, or `wal_level` is not `logical` | **Prepare** has not finished for this database, or its restart is pending | Check the database name; rerun **Prepare**, restart, then run the readiness checks |
| `IDENTITY_NOT_CONFIGURED` | The SAMI is off, or is not the primary identity | Enable the SAMI, then rerun **Prepare** |
| `USER_NOT_CDC_ADMIN`, `NO_CREATE_PRIVILEGE_ON_DATABASE` | Missing `azure_cdc_admin` or `CREATE` on the database | Rerun the grants in [Step 3](#step-3-create-the-connection-role) |
| `MAX_WORKER_PROCESSES_TOO_LOW`, `CDC_ERR_SYS_MAX_NUMBER_OF_WORKERS_REACHED` | Too few worker processes | Raise `max_worker_processes` in **Server parameters** and restart |
| `SERVER_IN_RECOVERY` | Connected to a standby or read replica | Connect to the writable primary |
| `PUBLICATION_LIMIT_REACHED` | The database already has a mirroring publication | Use the existing mirror, or stop an orphaned publication ([Pause, restart and recover](#pause-restart-and-recover)) |
| `NOT_TABLE_OWNER` | The connection role does not own the table | `ALTER TABLE <schema_name>.<table_name> OWNER TO fabric_repl;` |
| `FORBIDDEN_CHARS_IN_COLUMN_NAME` | An older mirror or a column-mapping compatibility condition | Check current column-mapping support; update the mirror settings or plan a restart before renaming source columns |
| `FORBIDDEN_CHARS_IN_TABLE_NAME` | A table identifier rejected by the readiness check | Check the exact name; rename the table or leave it out |
| `UNSUPPORTED_TYPE_IN_REPLICA_IDENTITY` | No key, so an unsupported column is part of the row identity | Add a primary key or a non-nullable unique index |
| `CDC_ERR_SYS_ONELAKE_PERMISSION_DENIED`, `CDC_ERR_PUB_ONELAKE_PERMISSION_DENIED` | The SAMI lost access to the mirrored database | On the item, select **Manage permissions**, add the server and grant **Read** and **Write** |
| `CDC_ERR_SYS_ONELAKE_COMM_FAILED`, `CDC_ERR_PUB_ONELAKE_COMM_FAILED` | The server cannot reach OneLake | Check outbound rules on the server's network; a gateway does not carry this traffic |
| `CDC_ERR_PUB_SNAPSHOT_TIMEOUT`, `CDC_ERR_PUB_SNAPSHOT_WORKER_TIMEOUT` | The snapshot did not finish in time | Check server load; size the snapshot timeout and workers to the data |
| `CDC_ERR_TABLE_TRUNCATE_NOT_SUPPORTED` | `TRUNCATE` ran on a mirrored table | Stop and start replication to reseed |
| `Replicator - Tables Cannot Reach Replicating Status` | **Users can access data stored in OneLake with apps external to Fabric** is off | Enable the tenant setting |
| Mirror will not start, or pauses, after inbound protection is enabled | Not supported for this source | Use a workspace without inbound protection |
| WAL storage keeps growing | Slot lag, an idle transaction or a stalled publication | Run the queries in [Monitor the source](#monitor-the-source); never drop the slot |

## Further reading

- [Mirroring Azure Database for PostgreSQL flexible server](https://learn.microsoft.com/fabric/mirroring/azure-database-postgresql)
- [Tutorial: Configure Microsoft Fabric mirrored databases from Azure Database for PostgreSQL](https://learn.microsoft.com/fabric/mirroring/azure-database-postgresql-tutorial)
- [Limitations in Microsoft Fabric mirrored databases from Azure Database for PostgreSQL flexible server](https://learn.microsoft.com/fabric/mirroring/azure-database-postgresql-limitations)
- [Troubleshoot Fabric mirrored databases from Azure Database for PostgreSQL flexible server](https://learn.microsoft.com/fabric/mirroring/azure-database-postgresql-troubleshoot)
- [Azure Database for PostgreSQL flexible server mirroring in Microsoft Fabric](https://learn.microsoft.com/azure/postgresql/integration/concepts-fabric-mirroring): the Azure-side setup, parameters and monitoring tables
- [Create virtual network data gateways](https://learn.microsoft.com/data-integration/vnet/create-data-gateways)
- [Azure Database for MySQL](20%20-%20Azure%20Database%20for%20MySQL.md), which uses the same publishing model

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 18: Oracle](18%20-%20Oracle.md) | **Next:** [Chapter 20: Azure Database for MySQL](20%20-%20Azure%20Database%20for%20MySQL.md)
