# Chapter 16: SQL Server 2025

> **Part 2: Source Guides**
>
> **Purpose:** Set up, verify and run mirroring from SQL Server 2025, which publishes its own change feed and signs in with an Azure Arc managed identity.

**Part index:** [Chapters in Part 2](readme.md)

SQL Server 2025 has the mirroring change feed built into the engine, so it publishes the snapshot and every change to OneLake itself. To sign in, it needs Azure Arc and a managed identity, and that is most of the setup.

## At a glance

| Item | Detail |
| --- | --- |
| Status | GA |
| Mirroring type | Database mirroring |
| How data moves | Push: SQL Server publishes the snapshot and change feed to the OneLake landing zone |
| Gateway | Plan on one for Fabric's connection: on-premises data gateway (standard mode) or VNet data gateway |
| Publishing identity | The Azure Arc machine's system-assigned managed identity (SAMI), set as the instance's primary managed identity |
| Key limits | On-premises Windows only; CDC and replication must be off; autoreseed is off by default |
| Last verified | 27 November 2026 |

## How it works

The engine scans its transaction log for committed changes to the selected tables. It writes a snapshot, then batches of changes, to the landing zone, and Fabric merges them into Delta tables. There are no CDC jobs or change tables.

Three kinds of traffic take different paths, and your network rules must allow all three:

- The data gateway carries Fabric's connection into SQL Server: sign-in, table discovery and management.
- SQL Server sends the snapshot and every change straight out to OneLake.
- Azure Arc gives SQL Server its identity, but carries no data.

SQL Server can publish changes as frequently as every 15 seconds; when nothing changes, the pipeline backs off (see [How Data Moves: Push, Pull and Shortcuts](../part-1-concepts/03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md)).

![On an on-premises Windows host, Azure Arc gives SQL Server 2025 its identity. Fabric connects through a data gateway, while SQL Server publishes to the OneLake landing zone and Fabric applies changes to Delta tables.](../assets/diagrams/chapter-24/diagram-01.png)

*Figure 16.1: The connection path and the publishing path are separate.*

[The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md) compares this source with SQL Server 2016–2022 and the Azure SQL sources.

## Before you start

- **Platform:** SQL Server 2025 on Windows, on-premises. Azure VMs and Linux are not supported, even when Arc-enabled.
- **Edition:** Enterprise, Standard or Express, as listed on the [SQL Server 2025 editions page](https://learn.microsoft.com/sql/sql-server/editions-and-components-of-sql-server-2025?view=sql-server-ver17#replication).
- **Azure:** a subscription in the same Microsoft Entra tenant as Fabric, and rights to onboard machines to Azure Arc.
- **Database:** CDC, replication and delayed durability off; no Azure Synapse Link; no mirror in another workspace. In an availability group only the primary can be mirrored. Failover cluster instances are not supported.
- **Fabric:** an active capacity, the tenant settings and a workspace Admin or Member. Use the checklist in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md).

| Owner | Before setup |
| --- | --- |
| SQL Server DBA | Checks the database, creates the login, plans log space |
| Windows and Azure administrators | Onboard the host to Azure Arc; turn on the managed identity |
| Microsoft Entra administrator | Grants Graph permissions for inbound Microsoft Entra logins |
| Network and gateway administrators | Open the gateway route and the host's outbound access |
| Workspace Admin or Member | Creates the mirror; gives secondary node identities access |
| Data and security owners | Approve the tables and their security in Fabric |

Run these pre-check queries in the database you plan to mirror (`GO` separates batches in SSMS and sqlcmd). Expect a 17.x version, with `is_cdc_enabled` and `is_published` both 0:

```sql
SELECT SERVERPROPERTY('ProductVersion') AS product_version,
       SERVERPROPERTY('Edition') AS edition;
GO
USE [<SOURCE_DATABASE>];
SELECT name, is_read_only, is_cdc_enabled, is_published,
       delayed_durability_desc, log_reuse_wait_desc
FROM sys.databases
WHERE database_id = DB_ID();
```

Then run the column and key type checks in Step 1 of [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). A `json` or `vector` column stops its table from mirroring.

## Network

Plan on a data gateway for Fabric's connection even if SQL Server is publicly reachable: every setup Microsoft describes uses one. Use an on-premises data gateway in standard mode, on a [supported monthly release](https://learn.microsoft.com/data-integration/gateway/service-gateway-monthly-updates), or a VNet data gateway ([Appendix B: Data Gateway Reference](../appendix/gateway-reference.md) compares them).

SQL Server publishes to OneLake itself, so the database host needs outbound access as well as the gateway. Validate this starting list with your network team:

| From | To | Endpoints |
| --- | --- | --- |
| Data gateway | SQL Server | Server or listener name and TCP port, with TLS |
| On-premises data gateway | Gateway service | [Adjust communication settings for the on-premises data gateway](https://learn.microsoft.com/data-integration/gateway/service-gateway-communication) |
| SQL Server host | Azure Arc | [Connected Machine agent network requirements](https://learn.microsoft.com/azure/azure-arc/servers/network-requirements), plus `*.<region>.arcdataservices.com` on port 443 |
| SQL Server host | Microsoft Entra ID | `login.microsoftonline.com` and the others in [Prerequisites for SQL Server enabled by Azure Arc](https://learn.microsoft.com/sql/sql-server/azure-arc/prerequisites) |
| SQL Server host | OneLake | `*.onelake.dfs.fabric.microsoft.com` on port 443 ([Add Fabric URLs to your allowlist](https://learn.microsoft.com/fabric/security/fabric-allow-list-urls)) |

The Azure Arc data processing service does not support Private Link, and neither an Arc private link scope nor the Azure Arc gateway (not a Fabric data gateway) carries OneLake traffic. OneLake's [resource instance rules](https://learn.microsoft.com/fabric/onelake/onelake-manage-inbound-access-trusted-resources#supported-resource-types) do not list Arc-enabled SQL Server as a supported source; do not assume the rule for `Microsoft.Sql/servers` applies to it. With workspace outbound access protection on, a workspace Admin must add a data connection rule for this source.

## Set up

### Step 1: Check the source and agree owners

1. Do the first run on a test database you can restore quickly.
2. Run the pre-check queries. If another workload uses CDC or replication here, do not turn it off without a migration plan.
3. Agree the owners, including who owns the Arc resource and who decides on autoreseed.

### Step 2: Prepare the publishing identity

SQL Server signs in to OneLake with its Arc machine's system-assigned managed identity. User-assigned identities and app registrations are not supported.

#### Connect the host to Azure Arc

1. Follow the [Azure Arc onboarding quickstart](https://learn.microsoft.com/azure/azure-arc/servers/quick-enable-hybrid-vm) with a subscription in Fabric's Microsoft Entra tenant. Review the generated script, then run it in an elevated 64-bit PowerShell session on the SQL Server host.
2. Register `Microsoft.HybridCompute` and `Microsoft.AzureArcData` for [SQL Server enabled by Azure Arc](https://learn.microsoft.com/sql/sql-server/azure-arc/prerequisites), and `Microsoft.GuestConfiguration` and `Microsoft.HybridConnectivity` for [Azure Arc-enabled servers](https://learn.microsoft.com/azure/azure-arc/servers/prerequisites).
3. Check that the machine shows **Connected** and that the Azure Extension for SQL Server found your instance. Microsoft supports extension versions released in the last 12 months.

Hardened servers can block the extension. Its deployer connects as `NT AUTHORITY\SYSTEM`, which needs an enabled login with `CONNECT SQL`, and the SQL Server service account must be in `sysadmin` (the default). Check first; expect one row with `is_disabled` = 0 and `connect_sql` = `GRANT`:

```sql
SELECT sp.name AS login_name, sp.is_disabled,
       ISNULL(p.state_desc, 'NONE') AS connect_sql
FROM sys.server_principals AS sp
LEFT JOIN sys.server_permissions AS p
  ON p.grantee_principal_id = sp.principal_id
 AND p.permission_name = N'CONNECT SQL'
 AND p.class_desc = N'SERVER'
WHERE sp.name = N'NT AUTHORITY\SYSTEM';
```

If a security baseline removed the login and your security team agrees, restore it (or use `ALTER LOGIN ... ENABLE` if it is only disabled):

```sql
CREATE LOGIN [NT AUTHORITY\SYSTEM] FROM WINDOWS;
GRANT CONNECT SQL TO [NT AUTHORITY\SYSTEM];
```

#### Turn on the primary managed identity

1. In the Azure portal, open the **SQL Server - Azure Arc** resource for the instance.
2. Under **Settings** › **Microsoft Entra ID and Purview** (**Microsoft Entra ID** in older portals), select **Use a primary managed identity**, then **Save**.
3. In `master`, rerun `SELECT * FROM sys.dm_server_managed_identities;` until it returns one row: `identity_type` System-assigned, with the Arc machine's `client_id` and `tenant_id`.

![Azure portal page Microsoft Entra ID and Purview for an Arc-enabled SQL Server, with Use a primary managed identity ticked and the machine's system-assigned identity listed.](../assets/setup/chapter-24/walkthrough-arc-primary-managed-identity.png)

*Figure 16.2: Turning on the primary managed identity. Image: Microsoft, from [Set up managed identity](https://learn.microsoft.com/sql/sql-server/azure-arc/microsoft-entra-authentication-with-managed-identity?view=sql-server-ver17#enable-the-primary-managed-identity), CC BY 4.0.*

Use the portal rather than editing registry settings. Microsoft Graph permissions (`User.Read.All`, `GroupMember.Read.All` and `Application.Read.All`, granted by a Privileged Role Administrator) are needed only for inbound Microsoft Entra logins.

### Step 3: Create the connection principal

Fabric connects through the gateway with a login that is separate from the publishing identity. In the source database it needs `SELECT`, `ALTER ANY EXTERNAL MIRROR`, `VIEW DATABASE PERFORMANCE STATE` and `VIEW DATABASE SECURITY STATE`, but not `sysadmin`.

Create it with the SQL authentication or Microsoft Entra script in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). Run the login block in `master` and the user block in the source database, then run the permission check in the same section.

### Step 4: Prepare change capture

Not needed for this source: the change feed is built in, and Fabric turns it on for the selected tables when you start the mirror.

### Step 5: Open the network path

1. Set up the gateway and test it from its network with the procedures in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md).
2. Open the host's outbound rules from the [Network](#network) table, and confirm that any data connection rule exists.

A gateway connection test checks only Fabric's connection path; the first snapshot tests the publishing path.

### Step 6: Create a probe table

Create `dbo.MirrorSetupProbe` with the script in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md), as a writer rather than the connection login.

### Step 7: Create and start the mirror

1. Select **Create** › **Mirrored SQL Server database** (there is no separate 2025 item), then **New sources** › **SQL Server database**.
2. Enter **Server** (the server or listener name) and **Database** (the user database name).
3. Select the **Data gateway** and the authentication kind from step 3. For Basic, use `fabric_login`, not the database user. Select **Use encrypted connection**, then **Connect**.
4. Turn off **Mirror all data** for the first run and select the probe and approved tables.
5. Select **Create mirrored database**, then **Monitor replication**, and wait for each table's **Last completed** time.

As it creates the item, Fabric gives the instance's identity **Read and Write** on it. That needs a creator who is a workspace Admin or Member; the family chapter covers the "User does not have permission to reshare" error. Never remove that permission.

![Mirrored database page for Mirroring2025; under Monitor replication, table dbo.test shows Running, 5 rows replicated and a Last completed time.](../assets/setup/chapter-23/monitor-replication.png)

*Figure 16.3: Wait for each table's Last completed time before you test. Image: Microsoft, from [Tutorial: Configure Microsoft Fabric Mirroring from SQL Server](https://learn.microsoft.com/fabric/mirroring/sql-server-tutorial?tabs=sql2025), CC BY 4.0.*

### Availability groups

Only the primary database can be mirrored, and Fabric grants permissions only to the primary node's identity. Before you rely on failover:

1. Connect every node to Azure Arc and turn on its primary managed identity.
2. Create the login on every replica with the same SID:

   ```sql
   -- On the primary
   SELECT SUSER_SID(N'fabric_login') AS login_sid;
   -- On each secondary
   CREATE LOGIN [fabric_login]
   WITH PASSWORD = '<SAME_SECRET>', SID = <LOGIN_SID_FROM_PRIMARY>;
   ```

3. In the workspace, select **Manage access** › **Add people or groups** and give each secondary node's identity the **Contributor** role. Search by its recorded ID as well as the server name.
4. Use the listener as **Server**, then fail over in a maintenance window and rerun the probe test.

Contributor sees everything in the workspace, so keep these mirrors in a workspace of their own. If you drop the availability group, mirroring stops; delete and re-create the mirror.

![Fabric Add people dialog for a workspace, with the identity SQL2025 entered and the Contributor role selected.](../assets/setup/chapter-24/add-people.png)

*Figure 16.4: Each secondary node's identity needs Contributor on the workspace. Image: Microsoft, from [Tutorial: Configure Microsoft Fabric Mirroring from SQL Server](https://learn.microsoft.com/fabric/mirroring/sql-server-tutorial?tabs=sql2025), CC BY 4.0.*

## Verify

1. Run the probe-table test and the freshness check in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md), recording when each change appears in the SQL analytics endpoint.
2. If changes do not arrive, run the change-feed diagnostics in the same chapter.
3. Confirm that `sys.dm_server_managed_identities` still returns one row and that the identity still has **Read and Write** on the item.

For endpoint lag alone, use the family chapter's freshness steps. Do not reset the identity or the change feed.

## Limits and data types

| Area | Limit |
| --- | --- |
| Platform | On-premises Windows only; not Azure VMs or Linux |
| Identity | The Arc machine's SAMI only; SQL Server and Fabric in the same Microsoft Entra tenant |
| Database | CDC, replication and delayed durability off; no Azure Synapse Link; one workspace per database |
| Keys | No primary key is required, but a primary key (or clustered index when there is none) cannot use an unsupported type, `datetime2(7)`, `datetimeoffset(7)` or `time(7)` |
| Tables | Up to 1,000; **Mirror all data** takes the first 1,000 by schema, then table name |
| Table features | Not supported: clustered columnstore indexes, temporal and ledger history tables, Always Encrypted, in-memory, graph and external tables, and any table with a `json` or `vector` column |
| Columns not replicated | Computed columns, CLR types, `geometry`, `geography`, `hierarchyid`, `sql_variant`, `timestamp`/`rowversion`, `xml`, user-defined types, `image`, `text`, `ntext` |
| Value fidelity | LOB values over 1 MB are truncated; `datetime2(7)` loses its seventh digit; `datetimeoffset(7)` also loses its time zone |
| Schema changes | DDL reseeds the table; partition switching and primary key changes are blocked; columns cannot be altered to `json` or `vector` |
| Security | Row-level security, column permissions, dynamic data masking and sensitivity labels do not reach OneLake; see [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md) |

## Operate

Start with the handover checklist and the stop, restart and pause rules in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). Also record the Arc resource owner, the autoreseed decision and any Resource Governor settings.

### Transaction log and autoreseed

SQL Server cannot truncate the log until mirroring publishes the committed changes, so a stalled publisher grows the log until writes fail. Autoreseed protects the source by starting a fresh snapshot instead. It is off by default in SQL Server 2025, unlike Azure SQL Database and Azure SQL Managed Instance.

Check whether mirroring holds the log (`REPLICATION`), then how full the log is:

```sql
SELECT name, log_reuse_wait_desc
FROM sys.databases
WHERE is_data_lake_replication_enabled = 1;

USE [<SOURCE_DATABASE>];
SELECT used_log_space_in_percent FROM sys.dm_db_log_space_usage;
```

The DMV measures the current log file; the [automatic reseed guide](https://learn.microsoft.com/fabric/mirroring/sql-server-configure-automatic-reseed) has a script that measures against the maximum size. Before you turn autoreseed on:

1. In a test environment, run `EXECUTE sp_change_feed_reseed_db_init @is_init_needed = 1;` to see how long a reseed takes and what it costs the source.
2. Agree a threshold with the application owner. Microsoft's example is 70% of the log.
3. Turn it on in the source database:

   ```sql
   EXECUTE sys.sp_change_feed_configure_parameters
       @autoreseed = 1, @autoreseedthreshold = 70;
   ```

During a reseed the mirror stays readable but receives no changes. The `reseed_state` column of `sys.sp_help_change_feed_settings` shows progress; 0 is normal. If `REPLICATION` still holds the log afterwards, run `CHECKPOINT` in the source database.

### Performance controls

Dynamic maxtrans is on by default: each log scan handles up to 10,000 transactions, or your `@maxtrans` value, within three minutes. Watch the `latency` column of `sys.dm_change_feed_log_scan_sessions`, and tune `@maxtrans` and `@dynamicmaxtranslowerbound` with `sys.sp_change_feed_configure_parameters`. If the `repl_logscan_dynamic_maxtrans` event often shows `LogScanTerminationReason_MaxScanDurationReached`, lower `@maxtrans` or turn dynamic maxtrans off.

To limit mirroring's CPU under contention, use Microsoft's Resource Governor sample. `MAX_CPU_PERCENT = 50` is a soft limit: the pool can use spare CPU above 50% when other pools do not need it. Keep the workload group names exactly as shown, and test it before production. If you need a hard ceiling, have the DBA review [`CAP_CPU_PERCENT`](https://learn.microsoft.com/sql/relational-databases/resource-governor/resource-governor-resource-pool?view=sql-server-ver17#cap_cpu_percent) instead:

```sql
CREATE RESOURCE POOL [ChangeFeedPool] WITH (MAX_CPU_PERCENT = 50);
CREATE WORKLOAD GROUP [x_ms_reserved_changefeed_snapshot_group] USING [ChangeFeedPool];
CREATE WORKLOAD GROUP [x_ms_reserved_changefeed_capture_group] USING [ChangeFeedPool];
CREATE WORKLOAD GROUP [x_ms_reserved_changefeed_publish_group] USING [ChangeFeedPool];
CREATE WORKLOAD GROUP [x_ms_reserved_changefeed_commit_group] USING [ChangeFeedPool];
CREATE WORKLOAD GROUP [x_ms_reserved_changefeed_notification_group] USING [ChangeFeedPool];
ALTER RESOURCE GOVERNOR RECONFIGURE;
```

### Schema changes, credentials and retirement

- **Schema changes:** DDL reseeds the table, so change large tables at quiet times.
- **Passwords:** rotate the login's password on every replica, then update the connection.
- **Identity:** every instance on the machine shares the primary managed identity. Clearing and re-selecting **Use a primary managed identity** is the repair for the first error in [Troubleshoot](#troubleshoot); it changes the instance setting, not the Arc machine's identity. Do not toggle it for anything else.
- **Cost:** you pay for the gateway host, or the capacity a VNet data gateway uses. On provisioned Fabric capacity, core replication compute is free and eligible storage is included up to the capacity's allowance ([Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md)).
- **Retirement:** delete the mirror in Fabric. If the workspace was deleted while mirroring was active, run `EXEC sp_change_feed_disable_db;` in the source database.

## Troubleshoot

The reshare, tenant-setting and deleted-workspace errors, and the change-feed diagnostics, are in [The SQL Server Family: Shared Setup and Comparison](12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md). These are specific to SQL Server 2025:

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| `Unable to grant required permission to the source server. PowerBI user with prefix undefined not found.` | The primary managed identity is not set up correctly | Delete the item; clear **Use a primary managed identity** until `sys.dm_server_managed_identities` is empty; select it again until one row returns; recreate the mirror |
| Azure Extension for SQL Server fails to provision | `NT AUTHORITY\SYSTEM` is disabled or lacks `CONNECT SQL`, or the service account is not in `sysadmin` | Run the step 2 check; restore access with security approval |
| Mirror cannot be created on a database with CDC or replication | SQL Server 2025 cannot mirror such a database | Move that workload first, or do not mirror this database |
| `Gateway is unreachable` or `Challenge Kind=SQL` | Fabric cannot reach the gateway, or the login failed | Check that the gateway is online; check the password and the four permissions |
| Connection works but no snapshot arrives | The host cannot reach Arc, Microsoft Entra ID or OneLake, or the identity lost **Read and Write** | Check outbound rules, Arc status, the item permission and `sys.dm_change_feed_errors` |
| Replication stops after failover | The new primary's identity lacks Contributor, or its login SID differs | Grant Contributor; recreate the login with the primary's SID |
| Transaction log full with `REPLICATION` log reuse wait | The change feed cannot publish fast enough | Fix publishing; consider autoreseed; run `CHECKPOINT` after a reseed |
| Microsoft Support asks for a trace | The case needs engine events | Create the `sqlmirroringxesession` session in [Troubleshoot Fabric mirrored databases from SQL Server](https://learn.microsoft.com/fabric/mirroring/sql-server-troubleshoot?tabs=sql2025); drop it afterwards |

## Further reading

- [Mirroring SQL Server](https://learn.microsoft.com/fabric/mirroring/sql-server)
- [Tutorial: Configure Microsoft Fabric Mirroring from SQL Server](https://learn.microsoft.com/fabric/mirroring/sql-server-tutorial?tabs=sql2025) (SQL Server 2025 tab)
- [Limitations in Microsoft Fabric mirrored databases from SQL Server](https://learn.microsoft.com/fabric/mirroring/sql-server-limitations)
- [Troubleshoot Fabric mirrored databases from SQL Server](https://learn.microsoft.com/fabric/mirroring/sql-server-troubleshoot?tabs=sql2025)
- [Configure automatic reseed for Fabric mirrored databases from SQL Server](https://learn.microsoft.com/fabric/mirroring/sql-server-configure-automatic-reseed)
- [Optimize performance for mirrored databases from SQL Server](https://learn.microsoft.com/fabric/mirroring/sql-server-performance)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 15: SQL Server 2016–2022](15%20-%20SQL%20Server%202016%E2%80%932022.md) | **Next:** [Chapter 17: SQL Database in Fabric](17%20-%20SQL%20Database%20in%20Fabric.md)
