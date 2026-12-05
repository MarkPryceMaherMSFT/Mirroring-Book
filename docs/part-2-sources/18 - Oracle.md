# Chapter 18: Oracle

> **Part 2: Source Guides**
>
> **Purpose:** Set up Oracle mirroring through the on-premises data gateway, with the archive logging, supplemental logging, grants and log retention it needs.

**Part index:** [Chapters in Part 2](readme.md)

Oracle Database runs on-premises, on virtual machines, in Oracle Cloud Infrastructure (OCI), in Oracle Database@Azure and on Exadata. Fabric Mirroring keeps selected Oracle tables current in OneLake as Delta tables, without extract pipelines. Most of the work is on the Oracle side: archive logging, supplemental logging, a sync user and a gateway.

## At a glance

| Item | Detail |
| --- | --- |
| Status | GA (since FabCon, March 2026) |
| Mirroring type | Database mirroring |
| How data moves | Pull: the Oracle Mirror Publisher on the gateway reads redo with LogMiner and publishes snapshot and change files to the OneLake landing zone |
| Gateway | Always: a standard-mode on-premises data gateway, build 3000.282.5 or later. VNet data gateways are not supported |
| Publishing identity | Not applicable; Oracle access uses a Basic-authentication sync user |
| Key limits | Primary key or unique index; table names under 30 characters; 1,000 tables; no LOBs, `XMLTYPE`, `LONG` or plain `TIMESTAMP` |
| Last verified | 5 December 2026 |

## How it works

The Oracle Mirror Publisher runs inside the on-premises data gateway, not in the database. It snapshots each selected table, then uses LogMiner to read committed changes from the redo logs and publishes them as change files to the landing zone. Fabric's replicator merges the files into Delta tables.

![An Oracle database with LogMiner feeds the Oracle Mirror Publisher on the on-premises data gateway, which publishes files to the OneLake landing zone; the replicator writes Delta tables used by SQL, Spark and Power BI](../assets/diagrams/chapter-17/diagram-01.png)

*Figure 18.1: How Oracle data reaches OneLake through the gateway-hosted publisher.*

Three things follow:

- **The gateway is in the data path.** If it stops or runs short of memory, replication stops. Each mirroring pipeline runs its own process on it.
- **LogMiner needs archived redo.** Logs purged before the publisher reads them force a reseed.
- **The load lands on Oracle and the gateway.** Oracle is a pull source; see [How Data Moves: Push, Pull and Shortcuts](../part-1-concepts/03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md).

Microsoft supports Oracle 10 and later with LogMiner in each environment listed above. Oracle Autonomous Database is not on that list, so confirm with Microsoft before you plan on it. Fabric requires a writable source; a read-only standby is not supported. Oracle [desupported LogMiner's `CONTINUOUS_MINE` option in 19c](https://docs.oracle.com/en/database/oracle/oracle-database/19/arpls/DBMS_LOGMNR.html), not LogMiner itself. If a gateway is not an option, see [Choosing a Solution](../part-3-open-mirroring/43%20-%20Choosing%20a%20Solution.md) for Open Mirroring alternatives.

## Before you start

| Owner | Responsibility |
| --- | --- |
| Oracle DBA | ARCHIVELOG mode, supplemental logging, sync user, grants, retention |
| Schema owner | Approves tables, checks keys and types, runs test writes |
| Gateway and network administrator | Gateway VM, Oracle client, listener access, outbound access |
| Fabric administrator | Workspace, connection, mirror, monitoring and access in Fabric |

Run these read-only checks with the DBA.

### Check the database mode and container

```sql
-- Oracle: run as a DBA
SELECT BANNER FROM V$VERSION WHERE BANNER LIKE 'Oracle%';
SELECT NAME, OPEN_MODE, LOG_MODE,
       SUPPLEMENTAL_LOG_DATA_MIN, SUPPLEMENTAL_LOG_DATA_PK, SUPPLEMENTAL_LOG_DATA_UI
FROM V$DATABASE;

-- 12c and later only: is this a container database (CDB), and which container am I in?
SELECT CDB FROM V$DATABASE;
SELECT SYS_CONTEXT('USERENV', 'CON_NAME') AS CONTAINER_NAME FROM DUAL;
```

`OPEN_MODE` must be `READ WRITE`. If `LOG_MODE` is not `ARCHIVELOG`, [Step 1](#step-1-turn-on-archivelog-mode) needs an outage. In a CDB, archiving, startup and shutdown happen in the root (`CDB$ROOT`); table changes happen in the container that owns the tables.

### Find tables Fabric cannot mirror

Fabric needs a primary key or unique index, and a table name shorter than 30 characters. Oracle 12.2 and later allow 128-byte names, so long names are common.

```sql
-- Oracle: tables with no primary key and no unique index
SELECT t.OWNER, t.TABLE_NAME
FROM DBA_TABLES t
WHERE t.OWNER = '<SOURCE_SCHEMA>'
  AND NOT EXISTS (SELECT 1 FROM DBA_CONSTRAINTS c
                  WHERE c.OWNER = t.OWNER AND c.TABLE_NAME = t.TABLE_NAME
                    AND c.CONSTRAINT_TYPE = 'P')
  AND NOT EXISTS (SELECT 1 FROM DBA_INDEXES i
                  WHERE i.TABLE_OWNER = t.OWNER AND i.TABLE_NAME = t.TABLE_NAME
                    AND i.UNIQUENESS = 'UNIQUE');

-- Oracle: table names of 30 characters or more
SELECT OWNER, TABLE_NAME, LENGTH(TABLE_NAME) AS NAME_LENGTH
FROM DBA_TABLES
WHERE OWNER = '<SOURCE_SCHEMA>' AND LENGTH(TABLE_NAME) >= 30;
```

These queries inventory key and index definitions, not their usability. Have the DBA confirm that the chosen constraints are enabled, indexes are usable and key values are suitable before selecting the tables.

### Find columns with unsupported types

Microsoft's [supported list](#limits-and-data-types) leaves out plain `TIMESTAMP`, which is in almost every schema, as well as LOBs, `LONG`, `XMLTYPE` and other types. Check early:

```sql
-- Oracle: columns whose type is not on Microsoft's supported list
SELECT c.OWNER, c.TABLE_NAME, c.COLUMN_NAME, c.DATA_TYPE
FROM DBA_TAB_COLUMNS c
JOIN DBA_TABLES t ON t.OWNER = c.OWNER AND t.TABLE_NAME = c.TABLE_NAME
WHERE c.OWNER = '<SOURCE_SCHEMA>'
  AND REGEXP_REPLACE(c.DATA_TYPE, '\([0-9]+\)', '') NOT IN (
        'VARCHAR2', 'NVARCHAR2', 'CHAR', 'NCHAR', 'NUMBER', 'FLOAT',
        'BINARY_FLOAT', 'BINARY_DOUBLE', 'DATE', 'RAW', 'ROWID',
        'TIMESTAMP WITH LOCAL TIME ZONE',
        'INTERVAL DAY TO SECOND', 'INTERVAL YEAR TO MONTH')
ORDER BY c.TABLE_NAME, c.COLUMN_ID;
```

`REGEXP_REPLACE` strips precisions such as `(6)` from `TIMESTAMP(6)`. Plan for these columns to be left out of the mirror: the table picker warns that only valid columns are replicated.

### Size archive-log retention

Microsoft recommends keeping at least 24 hours of archived logs when downtime windows are unclear. Turn that into gigabytes:

```sql
-- Oracle: archived redo per hour over the last 7 days, in GB (one destination only)
SELECT TRUNC(COMPLETION_TIME, 'HH24') AS LOG_HOUR,
       ROUND(SUM(BLOCKS * BLOCK_SIZE) / POWER(1024, 3), 2) AS REDO_GB
FROM V$ARCHIVED_LOG
WHERE COMPLETION_TIME > SYSDATE - 7 AND DEST_ID = 1
GROUP BY TRUNC(COMPLETION_TIME, 'HH24')
ORDER BY LOG_HOUR;
```

Size for the busiest day plus your longest likely outage. Before ARCHIVELOG is on, multiply log switches per hour (`V$LOG_HISTORY`) by the online log size (`V$LOG.BYTES`).

## Network

| Question | Answer |
| --- | --- |
| Gateway needed? | Always: a standard-mode on-premises data gateway, even for OCI, Oracle Database@Azure, Exadata and public listeners |
| VNet data gateway or personal-mode gateway? | Not supported |
| Minimum gateway build | 3000.282.5; run a current monthly release |
| Network paths | Gateway to the listener (DNS and TCP, often port 1521); gateway to Fabric outbound only |
| Fabric tenant Private Link with Block Public Internet Access | Not supported: mirrors pause and cannot start, and gateways cannot register |
| Workspace inbound protection (deny public access) | Not supported |
| Workspace outbound access protection | Supported: add a data connection rule for the Oracle connection |

- **Placement and size.** Use dedicated Windows VMs near the database: Microsoft recommends fewer, more powerful VMs with memory headroom. Your network team opens the listener route.
- **Version.** Build 3000.282.5 added Exadata and partial DDL support; treat it as history. Microsoft supports only the last six monthly releases and recommends monthly updates; see [Appendix B: Data Gateway Reference](../appendix/gateway-reference.md).
- **Clusters.** Microsoft has not described how the publisher behaves in a gateway cluster, so test failover before you rely on it.
- **Other connectors.** [Power Query's Oracle connector](https://learn.microsoft.com/power-query/connectors/oracle-database#prerequisites) has a built-in managed ODP.NET driver and gateway-free cloud connections. Those options do not establish mirroring support: use the [mirroring-specific OPDG and Oracle-client requirements](https://learn.microsoft.com/fabric/mirroring/oracle-limitations), including the OCMT update for unconstrained `NUMBER`.

## Set up

### Step 1: Turn on ARCHIVELOG mode

Skip this step if `LOG_MODE` is already `ARCHIVELOG`. Otherwise plan an outage: restarting a CDB restarts all its pluggable databases (PDBs). This order differs from [Microsoft's tutorial](https://learn.microsoft.com/fabric/mirroring/oracle-tutorial#set-up-archive-of-redo-log-files): [RMAN requires a NOARCHIVELOG database to be mounted after a successful, consistent shutdown](https://docs.oracle.com/en/database/oracle/oracle-database/19/rcmrf/BACKUP.html), not left shut down. Check that the first backup succeeds before changing the log mode.

1. In SQL\*Plus as `SYSDBA` (in the root for a CDB), shut down and mount:

    ```sql
    SHUTDOWN IMMEDIATE;
    STARTUP MOUNT;
    ```

2. In RMAN, take and check a whole-database backup:

    ```text
    BACKUP DATABASE;
    ```

3. In SQL\*Plus, set a new archive destination on the Oracle host if needed, after checking what depends on the current one:

    ```sql
    ALTER SYSTEM SET LOG_ARCHIVE_DEST_1 = 'LOCATION=<ARCHIVE_DESTINATION>';
    ```

4. Turn on archiving and open the database:

    ```sql
    ALTER DATABASE ARCHIVELOG;
    ALTER DATABASE OPEN;
    SELECT LOG_MODE, OPEN_MODE FROM V$DATABASE;
    ```

5. In RMAN, back up again with the database open, because the control file has changed:

    ```text
    BACKUP DATABASE PLUS ARCHIVELOG;
    ```

6. Check that applications reconnect, PDBs are open and new archived logs appear.

Keep ARCHIVELOG on while you mirror, and keep at least 24 hours of archived logs. Do not purge aggressively during the initial load or heavy change activity, but do clean up on a regular cadence, as Microsoft recommends. For Oracle RAC, keep the logs from every redo thread.

### Step 2: Turn on supplemental logging

Supplemental logging records the column values LogMiner needs for updates. Turn it on before you start the mirror, at database level (in the root for a CDB):

```sql
ALTER DATABASE ADD SUPPLEMENTAL LOG DATA;
ALTER DATABASE ADD SUPPLEMENTAL LOG DATA (PRIMARY KEY, UNIQUE) COLUMNS;
```

Then for every table you mirror, including later additions, in the container that owns it:

```sql
ALTER TABLE <SOURCE_SCHEMA>.<SOURCE_TABLE> ADD SUPPLEMENTAL LOG DATA (ALL) COLUMNS;
```

Rerun the [`V$DATABASE` check](#check-the-database-mode-and-container); the three supplemental-logging columns should show `YES`. Then check each table for `ALL COLUMN LOGGING`:

```sql
SELECT OWNER, TABLE_NAME, LOG_GROUP_TYPE, ALWAYS
FROM DBA_LOG_GROUPS
WHERE OWNER = '<SOURCE_SCHEMA>' AND TABLE_NAME = '<SOURCE_TABLE>';
```

Expect more redo, and some extra CPU and I/O.

### Step 3: Create the sync user

Create a dedicated user under your password and audit policy. For a non-CDB database:

```sql
CREATE USER FABRIC_REPL IDENTIFIED BY "<strong-password>";
```

Grant Microsoft's published permission set:

```sql
GRANT CREATE SESSION TO FABRIC_REPL;
GRANT SELECT_CATALOG_ROLE TO FABRIC_REPL;
GRANT CONNECT, RESOURCE TO FABRIC_REPL;
GRANT EXECUTE_CATALOG_ROLE TO FABRIC_REPL;
GRANT FLASHBACK ANY TABLE TO FABRIC_REPL;
GRANT SELECT ANY DICTIONARY TO FABRIC_REPL;
GRANT SELECT ANY TABLE TO FABRIC_REPL;
GRANT LOGMINING TO FABRIC_REPL;
```

For a CDB, the usual pattern is a common user in the root with `CONTAINER=ALL` grants. Microsoft publishes no CDB recipe (its screenshots show a `C##` user), so agree this with your DBA and test it:

```sql
-- Oracle CDB variant: run in CDB$ROOT; verify with your DBA
CREATE USER C##FABRIC_REPL IDENTIFIED BY "<strong-password>" CONTAINER=ALL;
GRANT CREATE SESSION, FLASHBACK ANY TABLE, SELECT ANY DICTIONARY,
      SELECT ANY TABLE, LOGMINING TO C##FABRIC_REPL CONTAINER=ALL;
GRANT SELECT_CATALOG_ROLE, EXECUTE_CATALOG_ROLE, CONNECT, RESOURCE
      TO C##FABRIC_REPL CONTAINER=ALL;
```

- These privileges are broad, so get security sign-off. Never use an administrator account such as `SYSDBA` instead.
- `LOGMINING` arrived in Oracle 12c, so that grant fails on 10g and 11g. Oracle requires `EXECUTE_CATALOG_ROLE` (already granted) for `DBMS_LOGMNR`. On those releases, confirm the grant set with Microsoft support before production.
- Test a login and a query as the sync user, through the service name that the gateway will use.

### Step 4: Prepare the gateway host

1. Install the latest standard-mode on-premises data gateway on a dedicated Windows VM and register it; see [Appendix B: Data Gateway Reference](../appendix/gateway-reference.md).
2. Install the latest 64-bit Oracle Client for Microsoft Tools (OCMT) on the same VM, as required by the [mirroring client guidance](https://learn.microsoft.com/fabric/mirroring/oracle-limitations#invalid-decimal-precision-or-scale-for-oracle-number-columns). Follow the [installation prerequisites](https://learn.microsoft.com/fabric/data-factory/connector-oracle-database#prerequisites), choose **Default** and note the **Oracle Configuration File Directory**; put `tnsnames.ora` there if you use a TNS alias.
3. Test the path to the listener:

    ```powershell
    Test-NetConnection -ComputerName '<ORACLE_HOST>' -Port <LISTENER_PORT>
    ```

4. From the same VM, log in as the sync user with the naming method you will give Fabric. A TCP test only shows that the port is open.
5. In the gateway app, run **Diagnostics › Network ports test › Start new test** to check the gateway's outbound ports, which the publisher shares. If it fails, open the endpoints in [Adjust communication settings for the on-premises data gateway](https://learn.microsoft.com/data-integration/gateway/service-gateway-communication).

### Step 5: Create the mirrored database

1. In a workspace on a Fabric capacity, select **New › Mirrored Oracle**, then **Oracle Database**.
2. For **Server**, enter a TNS alias, a full connect descriptor or an Easy Connect string such as `<ORACLE_HOST>:<LISTENER_PORT>/<SERVICE_NAME>`. Use a service name, not a SID.
3. Select **Create new connection** and name it. Select your on-premises gateway, **Basic** authentication and the sync user's credentials, then **Connect**.

    ![New source dialog with a connect-descriptor server, an on-premises data gateway, Basic authentication and a C## user name](../assets/setup/chapter-17/specify-oracle-server-details.png)

    *Figure 18.2: Oracle connection settings. Image: Microsoft, from [Tutorial: Set up Oracle database mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/oracle-tutorial), CC BY 4.0.*

4. Choose **Manual** and select only your pilot tables; **Auto** mirrors every table. Check each preview for the columns you expect.

    ![Choose data page with several tables ticked, a data preview, and a banner saying that only valid columns are replicated](../assets/setup/chapter-17/choose-data.png)

    *Figure 18.3: Choosing tables and previewing their columns. Image: Microsoft, from [Tutorial: Set up Oracle database mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/oracle-tutorial), CC BY 4.0.*

5. Select **Connect**, name the mirror and select **Create mirrored database**.
6. In **Monitor replication**, wait for the initial copy. **Running** means replication is active, not that every row has arrived. Add large tables a few at a time to avoid gateway memory spikes.

### Step 6: Create a probe table

As the schema owner, not the sync user, create a disposable table and add it to the mirror:

```sql
CREATE TABLE MIRROR_TEST.FABRIC_MIRROR_PROBE (
  PROBE_ID NUMBER(10,0) PRIMARY KEY,
  MARKER VARCHAR2(30)
);
ALTER TABLE MIRROR_TEST.FABRIC_MIRROR_PROBE
ADD SUPPLEMENTAL LOG DATA (ALL) COLUMNS;
INSERT INTO MIRROR_TEST.FABRIC_MIRROR_PROBE VALUES (1, 'snapshot');
COMMIT;
```

To test types, create a second probe table with a column of each type your tables use, including any plain `TIMESTAMP`.

## Verify

After the snapshot, row 1 appears in Fabric. Run each change on its own, commit it, and wait for the result before the next.

| Change | Run in Oracle, then `COMMIT;` | Expect in Fabric |
| --- | --- | --- |
| Insert | `INSERT INTO MIRROR_TEST.FABRIC_MIRROR_PROBE VALUES (2, 'insert');` | Row 2 appears |
| Update | `UPDATE MIRROR_TEST.FABRIC_MIRROR_PROBE SET MARKER = 'updated' WHERE PROBE_ID = 2;` | Row 2 shows `updated` |
| Delete | `DELETE FROM MIRROR_TEST.FABRIC_MIRROR_PROBE WHERE PROBE_ID = 2;` | Row 2 disappears; row 1 remains |

Check the target in the SQL analytics endpoint, using the schema name shown in its explorer:

```sql
-- T-SQL: run in the mirrored database's SQL analytics endpoint
SELECT PROBE_ID, MARKER
FROM [<schema>].[FABRIC_MIRROR_PROBE]
ORDER BY PROBE_ID;
```

- Record commit and arrival times as your baseline latency.
- **Rows replicated** counts operations, not rows. For busy tables, compare `COUNT(*)` on both sides for a stable key range.
- If the change is in OneLake but not in SQL, check metadata sync. On an endpoint using new metadata sync (V2), run `SELECT * FROM sys.dm_db_external_tables_log_status;`. Explorer **Refresh** works with either version; see [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md).
- After sign-off, remove the probe tables from the mirror, which deletes their OneLake data, and drop them.

## Limits and data types

| Area | Limit |
| --- | --- |
| Tables | Up to 1,000 per mirrored database |
| Keys | Primary key or unique index required |
| Table names | Fewer than 30 characters |
| Supported types | `VARCHAR2`, `NVARCHAR2`, `CHAR`, `NCHAR`, `NUMBER`, `FLOAT`, `BINARY_FLOAT`, `BINARY_DOUBLE`, `DATE`, `RAW`, `ROWID`, `TIMESTAMP WITH LOCAL TIME ZONE`, `INTERVAL DAY TO SECOND`, `INTERVAL YEAR TO MONTH` |
| Not supported | Every other type, including plain `TIMESTAMP`, `TIMESTAMP WITH TIME ZONE`, LOBs (`CLOB`, `NCLOB`, `BLOB`, `BFILE`), `LONG`, `LONG RAW`, `XMLTYPE`, spatial and object types |
| Unconstrained `NUMBER` | Supported, but an old Oracle client on the gateway causes a precision error |
| Schema changes | Adding, dropping and renaming columns is partly supported; changing a column's type is not |
| Partitioned tables | Supported; partitions arrive as one table |

## Operate

### Handover checklist

- Oracle release, CDB design, service name and mirrored tables.
- Logging check results and the grant approval.
- Gateway VMs, gateway and OCMT versions, `tnsnames.ora` location and patch window.
- Mirrored database ID, connection name and the sync user's password owner.
- Retention target in hours and gigabytes, and the purge-job owner.

### Day-to-day operations

- **New tables.** Run the pre-checks and turn on table-level supplemental logging before you add a table.
- **Schema changes.** Test column changes on the probe table first. Never change a mirrored column's type.
- **Passwords.** Before the sync user's password expires, change it and update the connection in **Settings › Manage connections and gateways**.
- **Capacity pauses.** Replication stops while the capacity is paused, and storage is still billed. Keep enough redo to cover the pause.
- **Reseeds.** Save the error details first and restart large tables one at a time. Longer retention cannot bring back logs that are already gone.
- **Monitoring and access.** Alert on gateway memory, archive space, replication errors and lag ([Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md)). Set up access in Fabric before you share data ([Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md)).

### Cost

On provisioned Fabric capacity, core replication compute is free and eligible storage is included up to the capacity's allowance; queries use capacity as normal. Budget for the gateway VMs, archive storage, and extra CPU and I/O on Oracle. See [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md).

## Troubleshoot

Find the failing layer first: the source, the gateway host or the outbound path to Fabric.

![Three panels: the source database with ARCHIVELOG, LogMiner and supplemental logging; the gateway host with the gateway, publisher and Oracle client; and Fabric with the outbound path, landing zone and Delta tables](../assets/diagrams/chapter-17/walkthrough-runtime-boundaries.png)

*Figure 18.4: Three places an Oracle mirror can fail. Editable source: [Excalidraw](../assets/diagrams/chapter-17/walkthrough-runtime-boundaries.excalidraw).*

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| `Complete Logminer Dictionary not found` or `ORA-01291: missing logfile` | Archived logs were purged before the publisher read them | Keep at least 24 hours of logs and stop aggressive purging. Restarting cannot restore missing logs: reseed |
| `ORA-01289: cannot add duplicate logfile` | An Oracle database issue | Open a case with Oracle support, not Microsoft, and patch the database |
| `ORA-65040: operation not allowed from within a pluggable database` | An Oracle multitenant issue | Open a case with Oracle support and patch the database. Do not grant `SYSDBA` to clear it |
| `Invalid Decimal Precision or Scale. Precision: 38 Scale: 127` | An old Oracle client on the gateway misreads `NUMBER` columns without precision or scale | Stop the mirror, install the latest OCMT on the gateway, restart the gateway service, then restart the mirror |
| `Unable to connect to the remote server` during replication | The publisher cannot reach Fabric | Open the gateway's outbound endpoints, checking proxy and TLS inspection, then rerun the network ports test |
| `ORA-01031: insufficient privileges`, or updates missing for a table | A missing grant, or table-level supplemental logging is off | Compare grants with Step 3. Turn on logging, then remove and re-add the table so it reseeds |
| Mirror paused, or gateway will not register, after a network lockdown | Tenant Private Link, Block Public Internet Access or workspace inbound protection | Oracle mirroring does not support these settings; agree the design with your security team |
| Table cannot be selected | No key, or a name of 30 or more characters | Run the pre-checks; add a key or rename the table |
| Gateway memory spikes | Several large tables loading at once | Stagger large tables; use larger, dedicated gateway VMs |
| Table picker struggles with thousands of tables | A very large schema | In a [Fabric Community thread about 10,000 tables](https://community.fabric.microsoft.com/discussions/ac_dataengineering/mirrored-oracle-error/4843392), support suggested the [REST API](../part-1-concepts/07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md). The 1,000-table limit still applies |

## Further reading

- [Mirroring Oracle in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/oracle)
- [Tutorial: Set up Oracle database mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/oracle-tutorial)
- [Mirroring Oracle limitations in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/oracle-limitations)
- [Oracle mirroring security](https://learn.microsoft.com/fabric/mirroring/oracle-security)
- [Adjust communication settings for the on-premises data gateway](https://learn.microsoft.com/data-integration/gateway/service-gateway-communication)
- [On-premises data gateway monthly updates](https://learn.microsoft.com/data-integration/gateway/service-gateway-monthly-updates)
- [Appendix B: Data Gateway Reference](../appendix/gateway-reference.md)
- [Oracle LogMiner utility (Oracle Database 19c)](https://docs.oracle.com/en/database/oracle/oracle-database/19/sutil/oracle-logminer-utility.html)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 17: SQL Database in Fabric](17%20-%20SQL%20Database%20in%20Fabric.md) | **Next:** [Chapter 19: Azure Database for PostgreSQL](19%20-%20Azure%20Database%20for%20PostgreSQL.md)
