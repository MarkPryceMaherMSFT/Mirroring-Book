# Chapter 20: Azure Database for MySQL

> **Part 2: Source Guides**
>
> **Purpose:** Mirror Azure Database for MySQL flexible server into Fabric, finishing every check before the table list is fixed.

**Part index:** [Chapters in Part 2](readme.md)

Azure Database for MySQL flexible server is Microsoft's managed MySQL service. Mirroring keeps a read-only copy of selected tables in OneLake, so reporting stops competing with the application. The server publishes its own changes, like [Azure Database for PostgreSQL](19%20-%20Azure%20Database%20for%20PostgreSQL.md), and both chapters share one structure. For other MySQL or MariaDB servers, use Open Mirroring: [Open-Source Project Profiles](../part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md) covers a MariaDB binlog publisher and a MySQL notebook sample.

## At a glance

| Item | Detail |
| --- | --- |
| Status | Preview |
| Mirroring type | Database mirroring |
| How data moves | Push: the server publishes Parquet snapshot and change batches from its binary log to the OneLake landing zone |
| Gateway | Not supported: select **Data gateway: None**, including for Private Link |
| Publishing identity | User-assigned managed identity (UAMI) |
| Key limits | Primary key required; TEXT and BLOB columns are dropped; JSON and spatial types are unlisted; table list fixed at creation |
| Last verified | 5 December 2026 |

## How it works

When you enable Fabric Mirroring on the server, Azure starts a background publisher there. It snapshots the selected tables, then reads later row changes from the binary log (binlog). It writes both as Parquet files to the OneLake landing zone, signing in with the UAMI you assign. The Fabric Replicator applies them to Delta tables for the SQL analytics endpoint, Spark and Power BI.

The Fabric connection, which uses a MySQL login, handles only setup, table discovery and control. Neither path uses a gateway.

![The MySQL server's binlog publisher, signed in with the UAMI, sends Parquet batches to the OneLake landing zone; the Fabric Replicator turns them into Delta tables for SQL, Spark and Power BI](../assets/diagrams/chapter-19/diagram-01.png)

*Figure 20.1: How MySQL changes reach Fabric.*

Binlogs are kept until open transactions commit and mirroring catches up, so a long transaction or a stalled mirror grows binlog storage. [Operate](#operate) shows what to watch.

## Before you start

### Check the source and the tenant

- Azure Database for MySQL flexible server running MySQL 8.0.21 or a later 8.0 release ([not 8.4](https://learn.microsoft.com/fabric/mirroring/azure-database-mysql-limitations#server-level-limitations)).
- General Purpose or Memory Optimized compute (the tier formerly named Business Critical), not Burstable. Microsoft's [tier announcement](https://techcommunity.microsoft.com/blog/adformysql/announcing-azure-database-for-mysql---flexible-server-for-business-critical-work/3361718) explicitly records the January 2026 naming-only rebrand.
- No high availability, no custom port and no read replicas: you cannot mirror a replica or a primary that has one.
- Public access or Private Link; VNet-integrated servers are not supported.
- One mirrored database per server, other than the reserved `fabric_info`, with up to 1,000 tables. The table list is fixed once you create the mirror, so finish the checks below first.
- MySQL authentication, because Microsoft Entra ID authentication is not supported.
- An active Fabric capacity, and the tenant settings **Service principals can call Fabric public APIs** and **Users can access data stored in OneLake with apps external to Fabric**.
- Workspace **Admin** or **Member** for the creator; Contributors lack the Reshare permission needed to grant the UAMI access.
- A pilot on a recoverable copy, because preview features can change before general availability.

### Agree owners

| Operator or identity | What it must be able to do |
| --- | --- |
| Azure server administrator | Change server parameters, enable Fabric Mirroring and assign the UAMI |
| MySQL administrator | Create the connection user and grant the three privilege scopes |
| Connection user (`fabric_repl` here) | Sign in with MySQL authentication; hold the grants in [Step 3](#step-3-create-the-connection-user) |
| UAMI | Publish to OneLake; keep **Read** and **Write** on the mirrored database |

### Check tables for keys and unsupported types

Run these as the MySQL administrator, replacing `<source_db>`, and fix what they find before you create the mirror.

Tables without a primary key (they cannot be mirrored):

```sql
SELECT t.table_name
FROM information_schema.tables AS t
LEFT JOIN information_schema.table_constraints AS c
  ON c.table_schema = t.table_schema
 AND c.table_name = t.table_name
 AND c.constraint_type = 'PRIMARY KEY'
WHERE t.table_schema = '<source_db>'
  AND t.table_type = 'BASE TABLE'
  AND c.constraint_name IS NULL
ORDER BY t.table_name;
```

Columns that will not arrive:

```sql
SELECT c.table_name, c.column_name, c.column_type,
       CASE WHEN c.data_type LIKE '%text' OR c.data_type LIKE '%blob'
            THEN 'dropped' ELSE 'not on supported list' END AS issue
FROM information_schema.columns AS c
JOIN information_schema.tables AS t
  ON t.table_schema = c.table_schema AND t.table_name = c.table_name
WHERE c.table_schema = '<source_db>'
  AND t.table_type = 'BASE TABLE'
  AND c.data_type NOT IN ('tinyint', 'smallint', 'mediumint', 'int', 'bigint',
                          'decimal', 'float', 'double', 'bit', 'char', 'varchar',
                          'binary', 'varbinary', 'enum', 'set', 'date', 'time',
                          'datetime', 'timestamp', 'year')
ORDER BY c.table_name, c.ordinal_position;
```

[Data types](#data-types) explains what happens to each flagged column.

### Plan the server settings

Check the global values:

```sql
SELECT @@GLOBAL.log_bin, @@GLOBAL.binlog_format, @@GLOBAL.binlog_row_image,
       @@GLOBAL.gtid_mode, @@GLOBAL.binlog_expire_logs_seconds,
       @@GLOBAL.innodb_flush_log_at_trx_commit;
SHOW GLOBAL VARIABLES LIKE 'aad_auth_only';
```

| Parameter | Required value | Note |
| --- | --- | --- |
| `log_bin` | `ON` | Always on in flexible server |
| `binlog_format` | `ROW` | Always row-based in flexible server |
| `binlog_row_image` | `FULL` or `NOBLOB` | `MINIMAL` is not supported |
| `gtid_mode` | `OFF` | See below if it is `ON` |
| `aad_auth_only` | `OFF` | The connection uses MySQL authentication |
| `innodb_flush_log_at_trx_commit` | `1` | Recommended for durability |

- **GTID:** MySQL lowers `gtid_mode` one step at a time: `ON`, `ON_PERMISSIVE`, `OFF_PERMISSIVE`, then `OFF`. Save each step in **Server parameters** and let in-flight transactions finish in between. HA relies on GTID, so turn HA off first (mirroring does not support it anyway). Check that nothing else on the server needs GTID.
- **Row image:** sessions can set `binlog_row_image` too, and pooled connections keep the value they started with. After a change, recycle the application's connection pools.
- **Retention:** a positive `binlog_expire_logs_seconds` keeps binlogs longer at extra storage cost, and Azure ignores it when accelerated logs are on ([server parameters](https://learn.microsoft.com/azure/mysql/flexible-server/concepts-server-parameters#binlog_expire_logs_seconds)). Agree storage headroom with the DBA.

## Network

Choose how Fabric reaches the server.

| Route or control | MySQL flexible server |
| --- | --- |
| Public access | Supported with **Data gateway: None**, if the server firewall admits Fabric |
| Private endpoint | Supported (Private Link) with **Data gateway: None** |
| VNet-integrated server | Not supported |
| VNet data gateway | Not supported |
| On-premises data gateway | Not in Microsoft's setup guide; do not select one |
| Publisher to OneLake | Outbound from the server with the UAMI; never through a gateway |
| Fabric inbound protection | Not supported: blocking public access at tenant or workspace level pauses active mirrors and prevents starting new ones |
| Fabric outbound protection | Supported with a data connection rule for the source |

- **Private Link:** prove the connection from a test workspace before you commit to a private-only design. If it fails, open a support case rather than opening the server to all addresses.
- **Port:** use 3306, because custom ports are not supported.
- **Fabric policies:** see the mirrored database sections of [tenant Private Link](https://learn.microsoft.com/fabric/security/security-private-links-overview), [workspace Private Link](https://learn.microsoft.com/fabric/security/security-workspace-level-private-links-support) and [workspace outbound access protection](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-mirrored-databases).

## Set up

You set up the publishing identity and the connection login independently: configuring one does not configure the other.

Use the UAMI required by the [Azure enablement guide](https://learn.microsoft.com/azure/mysql/integration/fabric-mirroring-mysql#enable-fabric-mirroring-in-the-azure-portal) and [troubleshooting guide](https://learn.microsoft.com/fabric/mirroring/azure-database-mysql-troubleshoot#managed-identity); the FAQ's SAMI wording is not an alternative publishing-identity recipe.

![Track A: enable Fabric Mirroring in Azure and choose a UAMI, which the publisher uses to write to OneLake. Track B: a Basic-authentication connection with data gateway None and TLS, using a MySQL login with database, fabric_info and mysql grants](../assets/diagrams/chapter-19/walkthrough-source-identities.png)

*Figure 20.2: Publisher identity and connection login. Editable source: [Excalidraw](../assets/diagrams/chapter-19/walkthrough-source-identities.excalidraw).*

### Step 1: Enable the publisher

1. Set any parameters from [Plan the server settings](#plan-the-server-settings) in **Settings** › **Server parameters**. Restart if the portal says a parameter is static.
2. Open **Settings** › **Fabric Mirroring (preview)**, review the prerequisites it shows, and fix anything it flags.
3. Select **Enable Fabric Mirroring**.
4. Choose an existing user-assigned managed identity, or create one. Assigning an existing UAMI needs permission to assign that identity.
5. Save, wait for enablement to finish, and record the UAMI's resource ID and principal ID.

If enablement fails, fix the prerequisite it names. Never create or edit `fabric_info` objects yourself.

### Step 2: Check the server settings

Rerun the query from [Plan the server settings](#plan-the-server-settings) in a new session. Every value must match the table, and a saved static parameter is not active until the restart.

### Step 3: Create the connection user

As the MySQL administrator, create a dedicated user with the three grant scopes Microsoft lists:

```sql
CREATE USER 'fabric_repl'@'%' IDENTIFIED BY '<unique-secret-from-approved-vault>';
GRANT CREATE TEMPORARY TABLES, SELECT, CREATE ROUTINE, ALTER ROUTINE, EXECUTE
ON <source_db>.* TO 'fabric_repl'@'%';
GRANT SELECT, EXECUTE ON fabric_info.* TO 'fabric_repl'@'%';
GRANT EXECUTE ON mysql.* TO 'fabric_repl'@'%';
```

Keep the password in your secret store. The `'%'` host matches Microsoft's example; agree host restrictions with the DBA. Do not swap in `REPLICATION SLAVE`, `REPLICATION CLIENT`, `SUPER` or `ALL PRIVILEGES`.

### Step 4: Prepare the tables

Add a primary key to every table you will mirror; a unique index is not enough:

```sql
ALTER TABLE <source_db>.<table_name> ADD PRIMARY KEY (<column_name>);
```

Adding a key rebuilds the table, so schedule it.

- Convert any column you need from an unsupported type, for example TEXT to VARCHAR. Mind MySQL's 65,535-byte row-size limit.
- Note the exact case of database and table names, because Fabric matches them case-sensitively.
- Agree a DDL freeze on these tables from creation onwards.

### Step 5: Run the readiness checks

Open a new session as `fabric_repl`, with MySQL authentication:

```sql
SELECT USER() AS presented_login, CURRENT_USER() AS matched_account,
       CURRENT_ROLE() AS active_roles;
SHOW GRANTS FOR CURRENT_USER;
SHOW SESSION STATUS LIKE 'Ssl_cipher';
```

The check passes when the grants cover all three scopes and `Ssl_cipher` is not empty. If you grant through roles, make them active by default at login, and expand them with [`SHOW GRANTS ... USING`](https://dev.mysql.com/doc/refman/8.0/en/show-grants.html).

### Step 6: Create a probe table

You cannot add tables later, so create the probe now and select it with the others. The `DECIMAL(12,2)` and `DATETIME(6)` columns double as a type test.

```sql
CREATE TABLE <source_db>.fabric_probe (
    probe_id   INT PRIMARY KEY,
    marker     VARCHAR(30) NOT NULL,
    amount     DECIMAL(12,2),
    changed_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6)
);
INSERT INTO <source_db>.fabric_probe (probe_id, marker, amount)
VALUES (1, 'baseline', 10.25);
```

### Step 7: Create and start the mirror

1. In the Fabric workspace, select **New item** › **Mirrored Azure Database for MySQL (preview)**.
2. Under **New sources**, select **Azure Database for MySQL (Preview)**, or an existing connection.
3. Enter **Server** as `<server-name>.mysql.database.azure.com` and **Database** as the exact database name.
4. Leave **Data gateway** at its default, none.
5. Choose **Basic (MySQL Authentication)** and enter the `fabric_repl` credentials. Leave **Use encrypted connection** selected and **This connection can be used with on-premises data gateway and VNET data gateway** cleared.
6. Select **Connect**. If it fails, check the endpoint, route, credentials and grants.
7. Select the agreed tables, including `fabric_probe`, name the mirror and select **Create mirrored database**.
8. Under the item's **Manage permissions**, confirm that the UAMI has **Read** and **Write**.
9. Open **Monitor replication** and wait until every table shows **Running**.

## Verify

### Run the probe test

Make each change on the source, run the Fabric check, and wait for the result before the next change. In Fabric, use the schema name that the SQL analytics endpoint's explorer shows for the table.

MySQL (source), insert:

```sql
INSERT INTO <source_db>.fabric_probe (probe_id, marker, amount)
VALUES (2, 'inserted', 20.50);
```

Fabric (T-SQL), after each change:

```sql
SELECT probe_id, marker, amount, changed_at
FROM <schema>.fabric_probe
ORDER BY probe_id;
```

MySQL (source), update:

```sql
UPDATE <source_db>.fabric_probe
SET marker = 'updated', amount = 21.75, changed_at = CURRENT_TIMESTAMP(6)
WHERE probe_id = 2;
```

MySQL (source), delete:

```sql
DELETE FROM <source_db>.fabric_probe WHERE probe_id = 2;
```

It passes when row 1 arrived with the snapshot, row 2 appears, changes and disappears, and `amount` keeps two decimal places. Never test deletes with `TRUNCATE` or DDL. On real tables, compare column lists as well as `COUNT(*)`: matching counts do not prove every column arrived, and **Rows replicated** counts changes, not rows.

### Check freshness

Use the baseline row as a heartbeat. On the source:

```sql
UPDATE <source_db>.fabric_probe
SET marker = 'heartbeat', changed_at = CURRENT_TIMESTAMP(6)
WHERE probe_id = 1;
```

Rerun the Fabric query until row 1 shows the new `changed_at`; the wait is your end-to-end lag. If OneLake has the change but SQL does not, use Explorer **Refresh**. On endpoints using new metadata sync (V2), `sys.dm_db_external_tables_log_status` shows the last Delta version picked up for each table. The workspace setting does not upgrade existing endpoints; see [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md).

## Limits and data types

| Limit | Detail |
| --- | --- |
| Tables | 1,000 per mirrored database, chosen at creation; you cannot add or remove tables later |
| Table types | Regular tables only: no views, partitioned or external tables |
| Names | Database and table names are case-sensitive |
| DDL | `ALTER TABLE`, `TRUNCATE` and `DROP TABLE` are not supported and can break replication |
| Restore and upgrade | Reconfigure mirroring after point-in-time restore; disable it before a major-version upgrade. MySQL 8.4 cannot currently be mirrored |
| Change volume | Throttled above 1 TB of change data per mirrored database per day |
| Permissions | Source grants are not copied; recreate access in Fabric |

The [limitations guide](https://learn.microsoft.com/fabric/mirroring/azure-database-mysql-limitations#database-level-limitations) fixes the table list at creation, although the [FAQ](https://learn.microsoft.com/fabric/mirroring/azure-database-mysql-mirroring-faq) describes table removal. Finalise the list first; plan a new mirrored item if it must change rather than relying on that FAQ answer.

### Data types

- **Dropped:** TINYTEXT, TEXT, MEDIUMTEXT, LONGTEXT, TINYBLOB, BLOB, MEDIUMBLOB and LONGBLOB columns are left out; the rest of the table mirrors.
- **Not on the supported list:** JSON and the spatial types (GEOMETRY, POINT, LINESTRING, POLYGON and their multi-value forms) are absent from the [troubleshooting guide's allowlist](https://learn.microsoft.com/fabric/mirroring/azure-database-mysql-troubleshoot#supported-data-types). Do not promise a mapping or assume the same column-drop behaviour as TEXT/BLOB; test a compatible physical schema first. `CdcParquetWriteFailed` can indicate an unsupported type.
- **Decimals:** MySQL `NUMERIC` is a synonym for `DECIMAL`; specify the required source scale, as in the probe's `DECIMAL(12,2)`. An omitted scale defaults to zero in [MySQL's type declaration](https://docs.oracle.com/cd/E17952_01/mysql-8.0-en/fixed-point-types.html). That is different from the PostgreSQL connector's unconstrained-numeric projection, not a universal loss of fractions in mirrored decimal columns.
- **Time zones:** [MySQL stores `TIMESTAMP` in UTC and converts it using the connection's time zone](https://docs.oracle.com/cd/E17952_01/mysql-8.0-en/datetime.html); `DATETIME` does not undergo that conversion. Agree the source's time convention and test how each type arrives in Fabric rather than treating every temporal value as server-local.

## Operate

### Hand over

Record the server, database, item, connection and UAMI IDs, the selected tables, accepted column losses, network route and probe results. Agree owners: the DBA for binlogs, storage and the DDL freeze; the connection owner for credentials; the identity owner for the UAMI; the Fabric operator for capacity and alerts. Recreate source access rules in Fabric ([Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md)).

### Monitor the source

Fabric's monitor shows table status ([Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md)). On the server, as its administrator:

```sql
-- Mirroring errors, with status codes
SELECT * FROM fabric_info.error_logs;

-- Oldest open transactions
SELECT trx_id, trx_state, trx_started, trx_mysql_thread_id
FROM information_schema.innodb_trx
ORDER BY trx_started
LIMIT 5;

-- Binlog files and sizes
SHOW BINARY LOGS;
```

- Look up any status code in [Troubleshoot](#troubleshoot).
- A transaction open for hours holds binlogs; agree with the application owner how to end it.
- Alert when free storage falls below a threshold you agree (for example 20%), and watch IOPS during the snapshot.
- Never purge binlogs by hand or delete `fabric_info`.

### Change schemas safely

Freeze DDL on mirrored tables: a change can break replication with `CdcRowImageMismatch`. If a change is unavoidable, plan a stop and restart of replication (a full reseed) and rehearse it on a copy. Adding or removing a table means recreating the mirrored database.

### Rotate credentials and protect the identity

- Rotate the password (`ALTER USER 'fabric_repl'@'%' IDENTIFIED BY '<new-secret>';`), then update the connection in **Settings** › **Manage connections and gateways**.
- Never delete, replace or detach the UAMI, or remove its **Read** and **Write** on the mirrored database. Lost permissions mean a rebuild: disable and re-enable Fabric Mirroring in the Azure portal, then set up the mirror in Fabric again.

### Pause, restart and recover

| Event | Result | Action |
| --- | --- | --- |
| Capacity paused or deleted | Mirroring stops | Resume the capacity; if replication does not restart, stop and start it (full reseed) |
| Capacity throttled | Mirroring pauses | Wait or scale up |
| Workspace deleted | The server may still publish | Disable Fabric Mirroring in the Azure portal, or stop it with MySQL administrative tools |
| Point-in-time restore | The new server is not mirrored | Configure mirroring on the new server |

Stopping keeps the tables in OneLake; starting again reseeds them. Storage is billed while a capacity is paused.

### Cost

On provisioned Fabric capacity, core replication compute is free and eligible storage is included up to the capacity's allowance ([Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md)). Keep the server and capacity in one region to avoid egress charges, and budget source capacity for the snapshot's CPU and IOPS and for binlog storage.

## Troubleshoot

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| `BinlogDisabled` | `log_bin` is not `ON` or `binlog_format` is not `ROW` | Both are fixed on flexible server; confirm the server type, then restart Fabric mirroring |
| `CdcRowImageMismatch` | A DDL change on a mirrored table | Stop the DDL, keep the error rows, and plan a stop and restart (full reseed) |
| `CdcParquetWriteFailed` | An unsupported data type | Check column types against the supported list; contact support if it persists |
| `PipelineNullContext`, `ManagerStartFailure`, `ManagerStopFailure`, `MetadataTableMissing` | The mirroring process failed to start or stop | Restart Fabric mirroring; contact support if it persists |
| `MetadataBulkLoadStatusMissing`, `MetadataCdcStatusMissing` | Load or change status is missing | Check that the load completed, then restart Fabric mirroring |
| `ValidationTableNotFound` | A selected table is not on the source | Check that the table exists and its name's case matches |
| `ValidationNullSelectedTables`, `ValidationNullTableName` | No valid table selection | Check the selection during creation. If an existing item reports this error, do not assume its table list is editable; contact support if a restart fails |
| `UploadFileError`, `CdcCrashRecoveryFailed`, `CdcPipelineError`, `BulkLoadStepFailed` | Service-side failure; Microsoft's action is to contact support | Collect the error rows, server version, UAMI ID and item ID, then open a support case |
| Sign-in fails with an Entra account, or Basic sign-in is refused | Entra authentication is not supported, or `aad_auth_only` is `ON` | Use MySQL authentication and set `aad_auth_only` to `OFF` |
| Tables list, but initialisation fails | Missing routine or service-schema grants | Apply all three grant scopes from [Step 3](#step-3-create-the-connection-user) |
| A table does not replicate | No primary key | Add a key, then recreate the mirror with the table |
| Columns missing in Fabric, or an unsupported-type error | TEXT/BLOB columns are excluded; JSON and spatial types are not on the allowlist | Compare source and target columns; validate an approved conversion before recreating the mirror |
| `The value 'OFF' for configuration 'gtid_mode' is not valid.` | Azure allows only `ON` while HA or another GTID feature needs it | Turn HA off, then step down one value at a time; open a support case if it is still refused |
| Mirror will not start, or pauses, after inbound protection is enabled | Not supported for this source | Use a workspace without inbound protection |
| Binlog storage keeps growing | A long transaction or a stalled mirror | Run the queries in [Monitor the source](#monitor-the-source); never purge binlogs by hand |
| Publishing stops after the UAMI's permissions change | The UAMI lost **Read** and **Write** | Disable and re-enable Fabric Mirroring in Azure, then set up the mirror again |

## Further reading

- [Mirroring Azure Database for MySQL](https://learn.microsoft.com/fabric/mirroring/azure-database-mysql)
- [Tutorial: Create a mirrored database from Azure Database for MySQL in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/azure-database-mysql-tutorial)
- [Limitations in Microsoft Fabric mirrored databases from Azure Database for MySQL](https://learn.microsoft.com/fabric/mirroring/azure-database-mysql-limitations)
- [Troubleshoot Fabric mirrored databases from Azure Database for MySQL](https://learn.microsoft.com/fabric/mirroring/azure-database-mysql-troubleshoot)
- [Azure Database for MySQL mirroring in Microsoft Fabric](https://learn.microsoft.com/azure/mysql/integration/fabric-mirroring-mysql): the Azure-side enablement steps and grants
- [MySQL 8.0 reference manual: changing GTID mode on online servers](https://docs.oracle.com/cd/E17952_01/mysql-8.0-en/replication-mode-change-online-concepts.html)
- [Azure Database for PostgreSQL](19%20-%20Azure%20Database%20for%20PostgreSQL.md), which uses the same publishing model

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 19: Azure Database for PostgreSQL](19%20-%20Azure%20Database%20for%20PostgreSQL.md) | **Next:** [Chapter 21: Fabric HorizonDB](21%20-%20Fabric%20HorizonDB.md)
