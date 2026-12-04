# Chapter 12: The SQL Server Family: Shared Setup and Comparison

> **Part 2: Source Guides**
>
> **Purpose:** Use this chapter to choose the right SQL source chapter, compare the SQL sources side by side, and run the setup, verification and diagnostic steps they all share.

**Part index:** [Chapters in Part 2](readme.md)

Five Fabric Mirroring sources run on the SQL Server engine: Azure SQL Database, Azure SQL Managed Instance, SQL Server 2016–2022, SQL Server 2025 and SQL database in Fabric. They share the same tenant settings, connection principal, probe test and diagnostics, so this chapter holds that material once. Each source chapter keeps what is different and links back here.

Every SQL source chapter uses the same seven setup steps, so Step 5 always means the network path. The [Set up](#set-up) section below uses the same numbering. The scripts are also in [samples/sql-family](../../samples/sql-family).

## Which chapter do I need?

| Your source | Read | How changes reach Fabric |
| --- | --- | --- |
| Azure SQL Database (single database or elastic pool) | [Azure SQL Database](13%20-%20Azure%20SQL%20Database.md) | Change feed |
| Azure SQL Managed Instance on the Always-up-to-date or SQL Server 2025 update policy | [Azure SQL Managed Instance](14%20-%20Azure%20SQL%20Managed%20Instance.md) | Change feed |
| Azure SQL Managed Instance on the SQL Server 2022 update policy | [SQL Server 2016–2022](15%20-%20SQL%20Server%202016%E2%80%932022.md), plus the notes in [Azure SQL Managed Instance](14%20-%20Azure%20SQL%20Managed%20Instance.md) | CDC through a gateway |
| SQL Server 2016, 2017, 2019 or 2022, on-premises, on an Azure VM or in another cloud | [SQL Server 2016–2022](15%20-%20SQL%20Server%202016%E2%80%932022.md) | CDC through a gateway |
| SQL Server 2025 on Windows, on-premises | [SQL Server 2025](16%20-%20SQL%20Server%202025.md) | Change feed, with Azure Arc |
| SQL database in Fabric | [SQL Database in Fabric](17%20-%20SQL%20Database%20in%20Fabric.md) | Change feed, automatic |

SQL Server 2025 on an Azure virtual machine or on Linux is not supported for mirroring. For SQL Server, `SELECT SERVERPROPERTY('ProductVersion');` returns a version starting 13 for 2016, 14 for 2017, 15 for 2019, 16 for 2022 and 17 for 2025.

## How the family moves data

- **Change feed (push).** The engine reads its transaction log and publishes the snapshot and every committed change to a OneLake landing zone, where Fabric merges them into Delta tables. Azure SQL Database, Managed Instance on its current update policies, SQL Server 2025 and SQL database in Fabric work this way.
- **Change data capture (pull).** SQL Server Agent jobs copy changes into CDC change tables, and Fabric reads them, and the snapshot, through a data gateway. SQL Server 2016–2022 and Managed Instance on the SQL Server 2022 update policy work this way.

![Two panels. Upper: CDC change tables are read through a data gateway and land in OneLake. Lower: the SQL Server 2025 change feed publishes snapshot and change batches straight to the OneLake landing zone with its Azure Arc identity, while a gateway carries only Fabric's setup connection.](../assets/diagrams/chapter-24/diagram-02.png)

*Figure 12.1: CDC sources are read through a gateway; change-feed sources publish to OneLake themselves.*

With the change feed, two network paths must both work, and a gateway carries only the first:

| Direction | What travels | Signs in as | Through a gateway? |
| --- | --- | --- | --- |
| Fabric to source | Sign-in, table discovery and mirror management | The connection principal | Yes, if you use one |
| Source to OneLake | The snapshot and every change | The source's managed identity | No |

A green connection test proves only the first path; the probe test in [Verify](#verify) proves both. With CDC, all data crosses the gateway, so its capacity and uptime affect every change. SQL database in Fabric has no path to configure: Fabric runs both inside the service.

## Compare the family

In these tables, SAMI means system-assigned managed identity and UAMI means user-assigned managed identity. Status appears once, in the first row.

### Setup and connectivity

| Topic | Azure SQL Database | Azure SQL Managed Instance | SQL Server 2016–2022 | SQL Server 2025 | SQL database in Fabric |
| --- | --- | --- | --- | --- | --- |
| Status | GA | GA | GA | GA | GA |
| Change mechanism | Change feed | Change feed; CDC on the SQL Server 2022 update policy | CDC | Change feed | Change feed, automatic |
| Fabric item | Mirrored Azure SQL Database | Mirrored Azure SQL Managed Instance | Mirrored SQL Server database | Mirrored SQL Server database | The SQL database itself |
| Gateway | Not needed if Fabric can reach the server | Not needed for a reachable public endpoint; always needed on the 2022 policy | Plan on one | Plan on one | Not used |
| What the gateway carries | Fabric's connection only | Fabric's connection only; all data on the 2022 policy | Snapshot and CDC reads | Fabric's connection only | Not applicable |
| Publishing identity | Server SAMI, or UAMI (preview) | Instance SAMI on the change feed; none on the 2022 policy | None: Fabric reads through the gateway | Arc machine SAMI, primary for the instance (required) | Managed by Fabric |
| Connection sign-in | Basic, Organizational account, Service principal, Workspace identity | Basic, Organizational account, Service principal | SQL; Microsoft Entra on SQL Server 2022 set up for it | SQL; Microsoft Entra after inbound Entra setup | Nothing to configure |
| Connection permissions | The four grants in Step 3 | Four tutorial grants; the limitations page still requires CONTROL or db_owner | CONNECT SQL, CONNECT and SELECT; `sysadmin` while CDC is set up | The four grants in Step 3 | None |
| Existing CDC on the database | Blocks mirroring | Blocks the change feed | Required: Fabric reuses or creates it | Blocks mirroring | Not applicable |
| Platforms | vCore tiers, elastic pools, DTU from 100 DTUs | All vCore tiers, instance pools | Windows, or Linux from 2017 CU18; on-premises, Azure VMs or other clouds | Windows on-premises only | Fabric capacity |
| Network security perimeter | Supported (preview) | Not supported | Not applicable | Not applicable | Not applicable |
| OneLake resource instance rule | Supported (`Microsoft.Sql/servers`) | Not listed as supported | Not applicable | Not listed as supported | Not applicable |

### Data and schema behaviour

| Topic | Azure SQL Database | Azure SQL Managed Instance | SQL Server 2016–2022 | SQL Server 2025 | SQL database in Fabric |
| --- | --- | --- | --- | --- | --- |
| Primary key | Not required | Not required; required on the 2022 policy | Required | Not required | Not required |
| Choosing tables | Select tables, or **Mirror all data** | Select tables, or **Mirror all data** | Select tables, or **Mirror all data** | Select tables, or **Mirror all data** | All supported tables by default; choose with **Configure Replication** |
| Column ALTER or rename while mirrored | The table reseeds | Not supported | The table stops until CDC is re-enabled, then takes a new snapshot | The table reseeds | The table reseeds |
| Automatic reseed under log pressure | Always on | Always on | Not applicable | Off by default; you can turn it on | No setting to change |
| Columns that are skipped | Core list | Core list; `json` blocks the table | Core list, plus `hierarchyid` and CLR types | Core list, plus `hierarchyid` and CLR types | Core list, plus `hierarchyid` |
| A `json` or `vector` column | The table is not mirrored | `json`: table blocked; `vector`: support not documented | Not applicable | The table is not mirrored | The table is not mirrored |

### Rules every source shares

Each source chapter lists its own limits. These apply across the family:

- The core list of skipped column types is `image`, `text`, `ntext`, `xml`, `rowversion`, `sql_variant`, user-defined types, `geometry` and `geography`. Computed columns are skipped too.
- A table is not mirrored if its primary key, or its clustered index when it has no primary key, uses a computed column, a user-defined type, `geometry`, `geography`, `hierarchyid`, `sql_variant`, `timestamp`, `datetime2(7)`, `datetimeoffset(7)` or `time(7)`.
- A mirrored database holds up to 1,000 tables, and Fabric throttles it above 1 TB of change data a day.
- Removing a table from a mirror deletes its data from OneLake.

## Before you start

### Tenant settings and capacity

For every external SQL source, a Fabric administrator turns on two tenant settings:

- **Service principals can call Fabric public APIs**
- **Users can access data stored in OneLake with apps external to Fabric**. Without it, tables never start and Fabric reports `Replicator - Tables Cannot Reach Replicating Status`.

Turn on **Service principals can create workspaces, connections, and deployment pipelines** only if automation creates connections or workspaces. If a setting is limited to security groups, include the identities your mirror uses. [SQL Database in Fabric](17%20-%20SQL%20Database%20in%20Fabric.md) lists its own prerequisites.

The capacity must be active: while it is paused, replication stops but storage is still billed (see [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md)). Azure sources, and SQL Server 2025's Azure Arc resource, must be in the Fabric workspace's Microsoft Entra tenant.

### Workspace roles and the reshare rule

Create the mirror as a workspace **Admin** or **Member**. Portal creation gives the source's managed identity **Read** and **Write** on the mirrored database. That grant is a reshare, which a Contributor cannot do:

```text
Unable to grant required permission to the source server. User does not have permission to reshare
```

If you create the mirror with the REST API or a CI/CD pipeline, grant the identity **Read** and **Write** yourself; see [Automating Mirroring with the REST API](../part-1-concepts/07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md). The creator also needs permission to use the gateway and its connection. SQL Server 2025 availability groups need extra workspace access; see [SQL Server 2025](16%20-%20SQL%20Server%202025.md).

## Set up

Each source chapter has the seven steps below. This section holds the part of each step that the sources share.

### Step 1: Check the source and agree owners

Agree owners with the table in your source chapter. Then run two read-only checks in the source database. The first lists columns that are skipped, or that stop their table from mirroring:

```sql
SELECT s.name AS schema_name, t.name AS table_name,
       c.name AS column_name, ty.name AS type_name,
       c.is_computed, c.encryption_type
FROM sys.tables AS t
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
JOIN sys.columns AS c ON c.object_id = t.object_id
JOIN sys.types AS ty ON ty.user_type_id = c.user_type_id
WHERE t.is_ms_shipped = 0
  AND (c.is_computed = 1
       OR c.encryption_type IS NOT NULL
       OR ty.is_user_defined = 1
       OR ty.name IN (N'image', N'text', N'ntext', N'xml', N'timestamp',
                      N'sql_variant', N'geometry', N'geography',
                      N'hierarchyid', N'json', N'vector'))
ORDER BY s.name, t.name, c.column_id;
```

The second lists primary-key and clustered-index columns whose type stops the whole table:

```sql
SELECT s.name AS schema_name, t.name AS table_name,
       i.name AS index_name, c.name AS column_name,
       ty.name AS type_name, c.scale
FROM sys.tables AS t
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
JOIN sys.indexes AS i ON i.object_id = t.object_id
JOIN sys.index_columns AS ic
  ON ic.object_id = i.object_id AND ic.index_id = i.index_id
JOIN sys.columns AS c
  ON c.object_id = ic.object_id AND c.column_id = ic.column_id
JOIN sys.types AS ty ON ty.user_type_id = c.user_type_id
WHERE t.is_ms_shipped = 0
  AND ic.key_ordinal > 0
  AND (i.is_primary_key = 1
       OR (i.type = 1 AND OBJECTPROPERTY(t.object_id, 'TableHasPrimaryKey') = 0))
  AND (c.is_computed = 1
       OR ty.is_user_defined = 1
       OR ty.name IN (N'geometry', N'geography', N'hierarchyid',
                      N'sql_variant', N'timestamp')
       OR (ty.name IN (N'datetime2', N'datetimeoffset', N'time')
           AND c.scale = 7))
ORDER BY s.name, t.name, ic.key_ordinal;
```

An encrypted column blocks the whole table, not just that column. Also check `varchar(max)`, `nvarchar(max)` and `varbinary(max)` columns for values over 1 MB. SQL Server 2016–2022 needs a primary key on every table; its chapter shows that check.

### Step 2: Prepare the publishing identity

Change-feed sources publish to OneLake as their own managed identity; the source chapter shows how to turn it on. For every such identity:

- Make sure it is the primary identity. An administrator checks this in `master`:

  ```sql
  SELECT * FROM sys.dm_server_managed_identities;
  ```

- Never turn a system-assigned identity off and on to troubleshoot. Azure creates a new identity, without the old one's Fabric permissions. (The SQL Server 2025 repair in [SQL Server 2025](16%20-%20SQL%20Server%202025.md) is different: it changes an instance setting, not the Arc machine's identity.)
- Once the mirror exists, select **...** › **Manage permissions** on it. The identity needs **Read** and **Write**, and the app ID shown must match its `client_id`.

SQL Server 2016–2022 has no publishing identity, and SQL database in Fabric manages its own.

### Step 3: Create the connection principal

Azure SQL Database, Managed Instance on the change feed and SQL Server 2025 share this login, user and four permissions. [SQL Server 2016–2022](15%20-%20SQL%20Server%202016%E2%80%932022.md) needs different permissions, and SQL database in Fabric needs none.

Run each block in the database its comment names. Azure SQL Database does not support `USE`, so open a new connection to the source database for the second block; on Managed Instance and SQL Server 2025, `USE [<SOURCE_DATABASE>];` works. If a principal already exists, inspect it rather than running `CREATE` again.

#### SQL authentication

```sql
-- Run in master
CREATE LOGIN [fabric_login]
WITH PASSWORD = '<REPLACE_WITH_A_UNIQUE_SECRET>';
```

```sql
-- Run in the source database
CREATE USER [fabric_user] FOR LOGIN [fabric_login];
GRANT SELECT,
      ALTER ANY EXTERNAL MIRROR,
      VIEW DATABASE PERFORMANCE STATE,
      VIEW DATABASE SECURITY STATE
TO [fabric_user];
```

In the Fabric connection, **Basic** authentication takes the login name (`fabric_login`), not the user name (`fabric_user`).

#### Microsoft Entra authentication

For **Organizational account**, **Service principal** or **Workspace identity**, the Microsoft Entra administrator creates a login for an existing identity:

```sql
-- Run in master, as the Microsoft Entra administrator
CREATE LOGIN [<EXISTING_ENTRA_PRINCIPAL_NAME>] FROM EXTERNAL PROVIDER;
```

```sql
-- Run in the source database
CREATE USER [<EXISTING_ENTRA_PRINCIPAL_NAME>]
FOR LOGIN [<EXISTING_ENTRA_PRINCIPAL_NAME>];
GRANT SELECT, ALTER ANY EXTERNAL MIRROR,
      VIEW DATABASE PERFORMANCE STATE, VIEW DATABASE SECURITY STATE
TO [<EXISTING_ENTRA_PRINCIPAL_NAME>];
```

- Microsoft Entra server logins are generally available in Azure SQL Database; review their [prerequisites and limitations](https://learn.microsoft.com/azure/azure-sql/database/authentication-azure-ad-logins). A new login's permissions can take time to apply; see [Common errors](#common-errors).
- In this family, workspace identity works only with Azure SQL Database. Create it first, and use its name.
- Managed Instance and SQL Server 2025 need Entra authentication set up on the instance first.
- If a service principal's display name is not unique, use the documented [`WITH OBJECT_ID` repair](https://learn.microsoft.com/sql/relational-databases/security/authentication-access/authentication-microsoft-entra-create-users-with-nonunique-names?view=sql-server-ver17) with its service-principal object ID, not its client ID. Map the database user and grants to the resulting login alias. Keep the normal script for unique names.

#### Check the permissions

Reconnect as the connection principal, in the source database, and run:

```sql
SELECT DB_NAME() AS database_name, USER_NAME() AS database_user;
SELECT permission_name
FROM sys.fn_my_permissions(NULL, 'DATABASE')
WHERE permission_name IN
      ('SELECT', 'ALTER ANY EXTERNAL MIRROR',
       'VIEW DATABASE PERFORMANCE STATE', 'VIEW DATABASE SECURITY STATE');
```

Expect four rows. Keep secrets only in your secret store and the Fabric connection, never in scripts or tickets. Name a rotation owner, and update the connection in **Manage connections and gateways** whenever the secret changes.

### Step 4: Prepare change capture

- **Change feed:** there is nothing to turn on; check that CDC is off. Managed Instance has one large-value setting to check; see [Azure SQL Managed Instance](14%20-%20Azure%20SQL%20Managed%20Instance.md).
- **CDC:** enable CDC per table, or let Fabric enable it with temporary `sysadmin` rights; see [SQL Server 2016–2022](15%20-%20SQL%20Server%202016%E2%80%932022.md).
- **SQL database in Fabric:** there is nothing to do.

### Step 5: Open the network path

Take the route from the matrix. A gateway must be a VNet data gateway or an on-premises data gateway in standard mode; personal mode works only with Power BI. With the change feed, also open the source's outbound path to OneLake. [Appendix B: Data Gateway Reference](../appendix/gateway-reference.md) covers releases, cost and high availability.

#### VNet data gateway

Microsoft runs this gateway in a subnet of your Azure virtual network; use it when Azure can reach the source, including over VPN or ExpressRoute. Following [Create virtual network data gateways](https://learn.microsoft.com/data-integration/vnet/create-data-gateways):

1. Check that the region supports VNet data gateways, the network is in Fabric's tenant, and you have a Fabric capacity or Power BI Premium (any P SKU, or A4 and above).
2. A subscription owner registers the `Microsoft.PowerPlatform` resource provider.
3. A network administrator with `Microsoft.Network/virtualNetworks/subnets/join/action` (for example, Network Contributor) adds a dedicated subnet with five reserved addresses plus one per gateway member. It must have no IPv6 range, must not be called `gatewaysubnet` or `AzureBastionSubnet`, and must not be another service's subnet, such as a managed instance's.
4. On the subnet, select the `Microsoft.AzureActiveDirectory` and `Microsoft.Storage` service endpoints, delegate it to `Microsoft.PowerPlatform/vnetaccesslinks`, and allow traffic within it (at least TCP 10065).
5. Give the subnet a route and DNS to the source: private DNS zones for private endpoints, VPN or ExpressRoute for on-premises servers.
6. In Fabric, open the settings gear › **Manage connections and gateways** › **Virtual network (VNet) data gateway** › **New**. Choose the capacity, subscription, resource group, network and subnet, then **Save**.
7. Give the mirror creator access, and test DNS and the SQL port with the [network troubleshooter](https://learn.microsoft.com/data-integration/vnet/troubleshoot-data-gateway).

A cluster can have up to 11 members. If a certificate check fails, use the gateway's [certificate settings](https://learn.microsoft.com/data-integration/vnet/manage-data-gateways#certificate--proxy-support) rather than turning off validation.

#### On-premises data gateway

1. Install it in **standard mode** on an always-on Windows host that can reach the source; it need not be the SQL Server host.
2. Register it to the right tenant and keep its recovery key in your secret store.
3. Stay on a supported release: Microsoft supports the last six monthly releases, listed on the [monthly updates page](https://learn.microsoft.com/data-integration/gateway/service-gateway-monthly-updates). No SQL source needs a minimum build.
4. Allow its [outbound connections](https://learn.microsoft.com/data-integration/gateway/service-gateway-communication) and run its network ports test. It needs no inbound rule.
5. From the host, check name resolution and the SQL port (named instances may use other ports, and a managed instance's public endpoint uses 3342):

   ```powershell
   Resolve-DnsName -Name '<server-fqdn>'
   Test-NetConnection -ComputerName '<server-fqdn>' -Port 1433
   ```

6. Use a server certificate that the host trusts. **Trust server certificate** is not a production fix.
7. Give the mirror creator access, and add a second cluster member for high availability.

### Step 6: Create a probe table

The probe proves that inserts, updates and deletes all arrive. With DBA approval, create it once in the source database as a user who can create tables; the connection principal needs no write access.

```sql
IF OBJECT_ID(N'dbo.MirrorSetupProbe', N'U') IS NOT NULL
    THROW 50000, 'Probe table already exists; choose a new approved name.', 1;

CREATE TABLE dbo.MirrorSetupProbe
(
    ProbeId int NOT NULL PRIMARY KEY,
    Note varchar(40) NOT NULL,
    ChangedAt datetime2(6) NOT NULL
);
INSERT dbo.MirrorSetupProbe (ProbeId, Note, ChangedAt)
VALUES (1, 'snapshot', SYSUTCDATETIME()),
       (2, 'before-update', SYSUTCDATETIME());
```

If the name is taken, choose another; never drop someone else's table. The `datetime2(6)` column is deliberate: Delta keeps six digits, so nothing is trimmed, and the type stays valid in a key. On SQL Server 2016–2022 the probe needs CDC first. In SQL database in Fabric, create it in the database, not the SQL analytics endpoint, and select it if you chose tables with **Configure Replication**.

### Step 7: Create and start the mirror

The wizards differ, but these rules hold for every external SQL source:

- Name the connection after the source and environment; reuse one only after checking its server, gateway and credentials.
- For a pilot, turn off **Mirror all data** and select the probe and approved tables. **Mirror all data** also adds future tables, up to the first 1,000.
- Expand every table warning, and record skipped columns and unsupported tables.
- Fix connection failures at the route or identity, never with administrator rights.
- Open **Monitor replication**. Microsoft suggests a first look after two to five minutes; large tables take longer.

## Verify

### Run the probe test

1. In **Monitor replication**, wait until the probe shows a **Last completed** time. **Running** alone can still mean the snapshot is in progress.
2. Run this on the source and on the mirror's SQL analytics endpoint. Both should return rows 1 and 2:

   ```sql
   SELECT ProbeId, Note, ChangedAt
   FROM dbo.MirrorSetupProbe
   ORDER BY ProbeId;
   ```

3. Run each statement below on its own on the source, in autocommit mode. After each one, repeat the query on both sides and wait until they match:

   ```sql
   INSERT dbo.MirrorSetupProbe (ProbeId, Note, ChangedAt)
   VALUES (3, 'insert-check', SYSUTCDATETIME());
   UPDATE dbo.MirrorSetupProbe
   SET Note = 'update-check', ChangedAt = SYSUTCDATETIME()
   WHERE ProbeId = 2;
   DELETE FROM dbo.MirrorSetupProbe WHERE ProbeId = 1;
   ```

4. Compare counts on both sides. The test passes when both return two rows, keys 2 and 3, with `update-check` on row 2:

   ```sql
   SELECT COUNT(*) AS row_count, MAX(ChangedAt) AS latest_change
   FROM dbo.MirrorSetupProbe;
   ```

5. Record when you committed each change and when it appeared: that is your latency baseline. A rolled-back or open transaction is not a test, and neither is a `TRUNCATE` in place of the `DELETE`.

### What Rows replicated tells you

**Rows replicated** is the running total of rows applied to the table: every insert, update and delete. It grows with each change, so it usually exceeds the row count. It tells you that changes are being applied, not how many rows the table holds, how late the data is, or whether the SQL analytics endpoint has caught up. **Last completed** is when the table was last refreshed from the source. [Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md) shows the panel and the other monitoring options.

### Check SQL analytics endpoint freshness

Two layers can lag: replication from the source to OneLake, and metadata sync from OneLake to the SQL analytics endpoint. Check them in order before you restart anything.

1. If the table's **Last completed** time is not moving, the problem is replication; go to [Troubleshoot](#troubleshoot).
2. If replication is current but queries return old data, check metadata sync. New SQL analytics endpoints use new metadata sync (**Workspace settings** › **Data Warehouse** › **New metadata sync**), which also refreshes a stale table when it is queried. An endpoint that shows **Legacy** in its item details can be upgraded through the REST API, after a preflight check.
3. On an endpoint using **new metadata sync**, run this. `last_update_time_utc` shows when each table last received data, and `is_blocked = 1` means its last update was blocked:

   ```sql
   SELECT * FROM sys.dm_db_external_tables_log_status;
   ```

4. To refresh by hand, select **Refresh** in the endpoint's Explorer toolbar, or call the Refresh SQL analytics endpoint metadata REST API. With new metadata sync and workspace Contributor or above permissions, you can refresh one table. Check the procedure's return value: 0 means success, 1 means failure.

   ```sql
   DECLARE @refresh_status int;
   EXEC @refresh_status = sys.sp_dw_refresh_ext_table "dbo.MirrorSetupProbe";
   IF @refresh_status IS NULL OR @refresh_status <> 0
       THROW 50000, 'SQL analytics endpoint table refresh failed.', 1;
   ```

   Repeat the probe query afterwards; a successful refresh does not prove that source changes have reached OneLake.

5. If you are still unsure, read the Delta table from Spark through a lakehouse shortcut. If Spark is current and the endpoint is not, fix the endpoint.

Never restart mirroring, CDC or the change feed for a lag that only the endpoint shows.

![SQL analytics endpoint Home tab. The first toolbar icon, Refresh, is outlined in red, next to New SQL query and Query activity.](../assets/setup/chapter-11/sql-endpoint-refresh.png)

*Figure 12.2: Forcing a metadata sync on the SQL analytics endpoint. Image: Microsoft, from [Troubleshoot Fabric mirrored databases](https://learn.microsoft.com/fabric/mirroring/troubleshooting), CC BY 4.0.*

## Operate

### Handover checklist

Record these before you hand the mirror over:

- **Source:** server, instance or listener; database; version or update policy.
- **Tables:** selected tables, exclusions and skipped columns, with reasons; the count against the 1,000 limit.
- **Fabric:** workspace, mirrored database, capacity and region.
- **Identities:** the connection principal and its owner; the publishing identity, its client ID and its **Read** and **Write** grant; where the secret lives and who rotates it.
- **Network:** the route, the gateway and its owner, and every firewall, NSG, perimeter, private endpoint, outbound and resource instance rule.
- **Baselines:** snapshot duration, probe latency and normal transaction log use.
- **Monitoring:** who receives alerts; see [Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md).
- **Security:** who can read the SQL analytics endpoint and OneLake. Source logins, row-level security and masking are not copied, and Direct Lake on OneLake ignores row-level security on the SQL analytics endpoint; protect those models with OneLake security. See [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md).
- **Change control:** who approves schema changes, and whether `.dacpac` deployments set `/p:DoNotAlterReplicatedObjects=False`, which SqlPackage needs to change mirrored tables.
- **Escalation:** contacts for the source, the gateway and Fabric.

### Keep or retire the probe

Keep the probe for periodic health checks, or retire it after sign-off. Remove it from the mirror's selection first, which deletes its OneLake copy, then drop it from the source. On SQL Server 2016–2022, also remove its CDC capture instance. Never drop the database or turn off the change feed as cleanup.

### Stops, restarts and capacity pauses

- For external SQL sources, stopping and starting a mirror reseeds every table. Treat it as a planned repair, not a pause. SQL database in Fabric has its own [stop and start APIs](17%20-%20SQL%20Database%20in%20Fabric.md#pause-and-resume-mirroring).
- While a capacity is paused, replication stops and storage is still billed. Afterwards, select **Resume replication** if the mirror shows **Paused**; it normally continues from where it stopped, but a long pause can force a reseed. If it does not recover, restart mirroring, which reseeds every table on the external SQL sources.
- Scaling a capacity down shrinks its free storage allowance; see [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md).

## Troubleshoot

### Change-feed diagnostics

These checks apply to every change-feed source; [SQL Server 2016–2022](15%20-%20SQL%20Server%202016%E2%80%932022.md) uses CDC diagnostics instead. Run them in the source database, not the SQL analytics endpoint. `sys.sp_help_change_feed` needs `sysadmin`, `db_owner` or `CONTROL` on the database; the four connection grants alone are not enough. Use an operator with those rights rather than expanding the connection principal just for diagnostics. The log-scan and error views need `VIEW DATABASE STATE` or `VIEW DATABASE PERFORMANCE STATE`; for SQL database in Fabric, use the monitoring permissions in its [Verify](17%20-%20SQL%20Database%20in%20Fabric.md#verify) section.

```sql
SELECT * FROM sys.dm_change_feed_log_scan_sessions;
SELECT * FROM sys.dm_change_feed_errors;
EXEC sys.sp_help_change_feed;
```

If the log-scan sessions show no progress, look for errors. If there are none, check each table's `state`:

| State | Meaning |
| --- | --- |
| 1 | Enabled |
| 2 | Exporting |
| 3 | Exported |
| 4 | Active: the healthy state |
| 5 | Disabled |
| 6 | Pending Disablement |
| 7 | Reseeding |
| 8 | Reseed Notified |

Other states are normal for a short time, such as 7 during a reseed, but a table should not stay away from 4 for long. If every table shows 7, the whole database is reseeding.

For a snapshot that appears stuck, record `snapshot_phase`, `snapshot_current_phase_time`, `snapshot_retry_count` and the snapshot start and end times. Compare two samples before deciding it is stuck. State 4 means the source change feed is active; it does not prove a row made it to Fabric.

To collect many tables, capture the result set by column name in the authorised SQL client, keeping only the fields you need. This example takes an already authenticated source connection that implements the Python DB-API:

```python
def snapshot_state(connection):
    fields = ("schema_name", "table_name", "state", "snapshot_phase",
              "snapshot_current_phase_time", "snapshot_retry_count")
    cursor = connection.cursor()
    try:
        cursor.execute("EXEC sys.sp_help_change_feed;")
        columns = [column[0].lower() for column in (cursor.description or ())]
        missing = set(fields) - set(columns)
        if missing:
            raise RuntimeError(f"Unexpected change-feed result: {sorted(missing)}")
        positions = [columns.index(name) for name in fields]
        return [dict(zip(fields, (row[i] for i in positions))) for row in cursor]
    finally:
        cursor.close()
```

In T-SQL, `INSERT ... EXEC` into a temporary table is also possible when its **complete** column order and types match that engine's actual result. Don't deploy a permanent diagnostics table or assume a fixed result shape across Azure SQL, Managed Instance and Fabric SQL. For instance, a column returned by one engine can be absent on another. Keep endpoint URLs, credentials and tenant details out of shared diagnostic output.

To see whether the change feed keeps up, read recent log-scan sessions. `latency` is in seconds, and the row with `session_id` 0 aggregates all sessions:

```sql
SELECT TOP (10) session_id, start_time, end_time,
       tran_count, error_count, latency
FROM sys.dm_change_feed_log_scan_sessions
ORDER BY start_time DESC;
```

To see whether mirroring is holding the transaction log, look for `REPLICATION`:

```sql
SELECT [name], log_reuse_wait_desc
FROM sys.databases
WHERE is_data_lake_replication_enabled = 1;
```

Before you raise a support case, record the errors and their times, the table states, and whether the identity still has **Read** and **Write**.

### Common errors

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| `Unable to grant required permission to the source server. User does not have permission to reshare` | The creator is not a workspace Admin or Member | Create the mirror as an Admin or Member |
| `Replicator - Tables Cannot Reach Replicating Status` | **Users can access data stored in OneLake with apps external to Fabric** is off | Turn the tenant setting on |
| `VIEW SERVER SECURITY STATE permission was denied on object 'server', database 'master'` | In Azure SQL Database, a new Microsoft Entra login's permissions might not have applied yet | For Azure SQL Database only, an administrator records the user's grants and roles, follows the [documented cache repair](https://learn.microsoft.com/fabric/mirroring/azure-sql-database-troubleshoot#errors-from-stale-permissions-with-microsoft-entra-logins), then re-creates the user and reapplies its grants and roles |
| Mirroring turned off after repeated errors | The source disables mirroring on persistent errors, to protect itself | Fix the errors in `sys.dm_change_feed_errors`, then start mirroring again |
| Workspace deleted, but the source still publishes | The change feed stayed on | Run `EXEC sp_change_feed_disable_db;` in each affected source database |
| Connection test passes, but tables never start | The source cannot publish to OneLake | Check the identity's grant, the tenant settings and the source's outbound path |
| `Authorization failed for Public API route` or `DM_GWPipeline_Client_OAuthTokenLoginFailedError` | OAuth through a VNet data gateway to a private-endpoint resource | Add the `Microsoft.AzureActiveDirectory` service endpoint to the gateway subnet |

## Further reading

- [Monitor Fabric mirrored database replication](https://learn.microsoft.com/fabric/mirroring/monitor)
- [Troubleshoot Fabric mirrored databases](https://learn.microsoft.com/fabric/mirroring/troubleshooting)
- [SQL analytics endpoint metadata sync](https://learn.microsoft.com/fabric/data-engineering/sql-analytics-endpoint-metadata-sync)
- [sys.sp_help_change_feed reference](https://learn.microsoft.com/sql/relational-databases/system-stored-procedures/sp-help-change-feed?view=azuresqldb-current)
- [Automatic reseed for mirrored databases from Azure SQL Database](https://learn.microsoft.com/fabric/mirroring/azure-sql-database-automatic-reseed)
- [Create virtual network data gateways](https://learn.microsoft.com/data-integration/vnet/create-data-gateways)
- [On-premises data gateway monthly updates](https://learn.microsoft.com/data-integration/gateway/service-gateway-monthly-updates)
- [Fabric developer tenant settings](https://learn.microsoft.com/fabric/admin/service-admin-portal-developer)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 11: Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md) | **Next:** [Chapter 13: Azure SQL Database](13%20-%20Azure%20SQL%20Database.md)
