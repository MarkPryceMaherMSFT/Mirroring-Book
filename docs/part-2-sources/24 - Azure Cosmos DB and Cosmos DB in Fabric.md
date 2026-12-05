# Chapter 24: Azure Cosmos DB and Cosmos DB in Fabric

> **Part 2: Source Guides**
>
> **Purpose:** Set up Azure Cosmos DB mirroring on public or private networks, and use the automatic mirror that every Cosmos DB in Fabric database has.

**Part index:** [Chapters in Part 2](readme.md)

Azure Cosmos DB is Microsoft's fully managed, globally distributed NoSQL database. Fabric Mirroring copies containers from an Azure Cosmos DB for NoSQL account into OneLake as Delta tables without using the account's request units, so you can analyse operational data with T-SQL, Spark and Power BI. If your database is Cosmos DB in Microsoft Fabric, there is nothing to set up: go to [Cosmos DB in Microsoft Fabric](#cosmos-db-in-microsoft-fabric).

## At a glance

| Item | Detail |
| --- | --- |
| Status | GA (API for NoSQL). Cosmos DB in Microsoft Fabric: GA since November 2025 |
| Mirroring type | Database mirroring; automatic for Cosmos DB in Microsoft Fabric |
| How data moves | Managed by Fabric: first load from the latest continuous backup, then live changes from each container |
| Gateway | None for public access or the account-firewall path. On the VNet data gateway path, the gateway creates and tests the connection only |
| Publishing identity | Not applicable: Fabric connects with a read-write account key or a Microsoft Entra ID account |
| Key limits | API for NoSQL only; continuous backup (7 or 30 days) required and permanent; no multi-region-write accounts |
| Last verified | 5 December 2026 |

Unless explicitly labelled otherwise, the setup and limits below apply to an external **Azure Cosmos DB for NoSQL account**, not to Cosmos DB in Microsoft Fabric's automatic mirror.

## How it works

Fabric reads an Azure Cosmos DB account in two phases (Figure 24.1):

1. **Initial load.** Fabric reads existing items from the account's most recent continuous backup. Continuous backup takes a full backup at least every seven days, so the initial load can be up to seven days behind.
2. **Live changes.** Fabric then reads inserts, updates and deletes from the live container in near real time.

![Flow from Azure Cosmos DB for NoSQL (backup plus live-container increments) through a OneLake landing zone and the Fabric Replicator to Delta tables read by SQL, Spark and Power BI](../assets/diagrams/chapter-13/diagram-01.png)

*Figure 24.1: Azure Cosmos DB mirroring: initial load from backup, then live changes.*

Points to plan around:

- Mirroring uses none of the account's provisioned request units, and it does not use the change feed, the analytical store or Azure Synapse Link, so you can keep using all three.
- The connector runs in Fabric's Replicator service and replicates continuously, with no backoff.
- Fabric mirrors from the account's current write region, even after a failover.
- The backup tier (7 or 30 days) sets how far back point-in-time restore reaches, not how often backups are taken.
- Fabric infers the schema as items arrive, and nested objects and arrays land as JSON strings.

**Deletes and TTL.** Explicit deletes reach OneLake almost immediately. Items that expire through time-to-live (TTL) are removed too, because Fabric treats an expiry like any other delete. You cannot keep expired items in the mirror: there is no soft-delete or analytical TTL option ([TTL FAQ](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-faq)). If you need history beyond the source TTL, capture it downstream before items expire.

## Before you start

Check the account:

- **API for NoSQL** only. MongoDB, Gremlin, Table, Cassandra and DocumentDB (vCore) accounts, Azure Government and Azure China are not supported.
- **One write region.** Multi-region-write accounts cannot be mirrored; extra read regions are fine.
- **Data mapping off.** Accounts with data mapping enabled are not supported.
- **Analytical store history.** An account that ever disabled analytical store on a container cannot move to continuous backup; use a new account.
- **Local authentication.** Both restricted-network paths require it to be disabled, which breaks applications that still use account keys.

Get the owner's approval for the irreversible continuous-backup migration and, on restricted networks, the application impact of disabling local authentication. This query shows the backup type and whether multi-region writes are on:

```powershell
az cosmosdb show --resource-group "<resource-group-name>" --name "<account-name>" --query "{backup: backupPolicy.type, multiRegionWrites: enableMultipleWriteLocations}"
```

Mixed types for one property give unpredictable column types or nulls. In the Azure portal's Data Explorer, count items where an important property has the wrong type (this uses request units):

```sql
SELECT VALUE COUNT(1)
FROM c
WHERE IS_DEFINED(c.price) AND NOT IS_NUMBER(c.price)
```

Keep three identities apart:

| Who | Needs |
| --- | --- |
| Azure account administrator | `Microsoft.DocumentDB/databaseAccounts/write` for the backup migration, and rights to create data-plane roles and assignments. Reader is not enough. |
| Fabric connection principal | A read-write account key, or an Entra ID account with `readMetadata` and `readAnalytics`. Azure Contributor does not grant these. |
| Fabric creator | Workspace Admin or Member for public setup. Both restricted-network paths require workspace Admin. The Azure account work needs subscription Owner or Cosmos DB account Contributor with the required configuration permissions; the gateway path also needs separate gateway and subnet rights. |

Managed identities and read-only keys are not supported as connection credentials.

## Network

| Scenario | Supported? | Note |
| --- | --- | --- |
| Public network access from all networks | Yes | Use a cloud connection (Step 3). |
| Private endpoint | Yes | Use the account firewall for setup (**Selected networks** temporarily), or use a VNet data gateway and REST creation to keep public access disabled throughout. |
| VNet service endpoint, public access from selected networks | Yes | Use the account firewall, or allow the gateway's delegated subnet as a virtual-network rule with a service endpoint. |
| On-premises data gateway | No | There is no procedure for Cosmos DB mirroring. |
| Moving an existing mirror to a gateway connection | No | Create a new mirror (a full reload), then retire the old one. |
| Workspace outbound access protection | Yes | Allow the Cosmos DB connection in the data connection rules. |
| Fabric inbound protection | Yes for the external mirror | [Tenant-level](https://learn.microsoft.com/fabric/security/security-private-links-overview#mirrored-database) and [workspace-level](https://learn.microsoft.com/fabric/security/security-workspace-level-private-links-support#mirrored-database-support) support lists both name Azure Cosmos DB mirroring. |

**What the gateway does.** The VNet data gateway only creates and tests the connection. On that path, replication runs in Fabric's Replicator service over Microsoft's internal network, not through your gateway or private endpoint. If older guidance says private endpoints are not supported, follow the [restricted-network guide](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-private-network), which documents both paths. Source-account networking is separate from Private Link access to the Fabric workspace.

Check the gateway's own requirements (capacity, region, tenant and subnet permissions) in [Create virtual network data gateways](https://learn.microsoft.com/data-integration/vnet/create-data-gateways), and see [Appendix B: Data Gateway Reference](../appendix/gateway-reference.md).

## Set up

Steps 1 and 2 apply to every account. For public access from all networks, finish with Step 3. On a restricted network, skip Step 3 and follow either [the account-firewall path](#restricted-accounts-use-the-account-firewall-without-a-gateway) or the gateway path in Steps 4 to 6.

Both restricted paths require an active Fabric capacity in the same region as the Cosmos DB write region, Entra ID OAuth, the additional data-plane role in Step 2 and local authentication disabled. Move key-based applications to Entra ID first. Follow [Microsoft's common account preparation](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-private-network#prepare-the-azure-cosmos-db-account) to add `EnableFabricNetworkAclBypass` and authorise the specific tenant and workspace as a trusted resource. Preserve existing capabilities and bypass entries; the Azure CLI `--capabilities` option replaces the whole list.

### Step 1: Enable continuous backup

1. In the Azure portal, open the account and select **Backup & Restore** > **Backup Policies** > **Change**.
2. Select **Continuous (7 days)** or **Continuous (30 days)** and save. The 7-day tier is free when you enable it for mirroring; keep 30 days if your recovery policy needs it.
3. Wait until the policy shows **Continuous**, not **Periodic** or **Migrating**, and **Point in Time Restore** appears. Migration is asynchronous and cannot be undone, so let it finish before the Fabric steps.

With Azure CLI, run by the account administrator:

```powershell
az login
az account set --subscription "<subscription-id>"
az cosmosdb update --resource-group "<resource-group-name>" --name "<account-name>" --backup-policy-type "Continuous" --continuous-tier "Continuous7Days"
az cosmosdb show --resource-group "<resource-group-name>" --name "<account-name>" --query backupPolicy
```

Check `type`, `continuousModeProperties.tier` and `migrationState`. Without `--continuous-tier`, the tier defaults to 30 days. The [Azure backup documentation](https://learn.microsoft.com/azure/cosmos-db/continuous-backup-restore-introduction) describes a 35-day tier and multi-region-write backup/restore, but that does not establish mirroring compatibility. The [mirroring limitations](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-limitations#account-and-database-limitations) still require 7 or 30 days and exclude multi-region-write accounts; use that narrower connector contract.

Special cases:

- **Analytical store** can coexist with continuous backup, but you cannot turn off the account-level analytical store setting afterwards. Do not delete containers or disable analytical TTL to "prepare" the account ([Migrate an Azure Cosmos DB account to continuous backup](https://learn.microsoft.com/azure/cosmos-db/migrate-continuous-backup)).
- **Customer-managed keys** on the account: before migrating, give a managed identity access in the Key Vault access policy and make it the account's default identity.
- **Moving from Azure Synapse Link:** the [FAQ](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-faq#azure-synapse-link-and-analytical-store) records a planned March 2029 retirement for Synapse Link for NoSQL, not an outage today. Mirroring copies transactional data only. Backfill any analytical-store-only history using the [migration guide](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-migrate-synapse-link) and validate the cutover. Only then consider stopping Synapse Link by setting each container's analytical TTL to `0`. This permanently removes access to its analytical data, does not disable the account-level setting and must not be done before enabling continuous backup.

### Step 2: Prepare the connection credential

**Microsoft Entra ID (organisational account).** Use it where you can; both restricted paths require it.

1. Decide which user signs in to the Fabric connection, and note its object ID.
2. Have a Cosmos DB administrator create or reuse a data-plane custom role with these actions, and assign it to that user at account scope:
   - `Microsoft.DocumentDB/databaseAccounts/readMetadata`
   - `Microsoft.DocumentDB/databaseAccounts/readAnalytics`
3. Microsoft's [rbac-cosmos-mirror.sh sample](https://github.com/Azure-Samples/azure-cli-samples/blob/master/cosmosdb/common/rbac-cosmos-mirror.sh) does this for the signed-in user (run it in Bash). It reuses an existing role by name without fixing its actions.
4. Verify the definition, scope and principal with the [data-plane RBAC guide](https://learn.microsoft.com/azure/cosmos-db/how-to-connect-role-based-access-control); the portal's IAM page does not show these assignments.
5. Both restricted paths also require **Cosmos DB Built-in Data Contributor** or higher for setup. That is broader than read access, so get security approval, and do not add it just for a public connection.

**Account key.** Public networks only.

- Use a read-write key; read-only keys are not supported. Enter it only in the Fabric credential field.
- Name a rotation owner. A rotated key breaks the mirror until you stop replication, update the credential and restart, which reloads every container.

### Step 3: Create the mirror on a public network

1. In the workspace, select **Create** > **Mirrored Azure Cosmos DB**, name the item and select **Create**.
2. Under **New connection**, select **Azure Cosmos DB for NoSQL**.
3. Enter `https://<account-name>.documents.azure.com:443/`, a connection name, and **Account key** or **Organizational account** (Figure 24.2). Select **Connect**.
4. Select the database, then choose the containers or approve them all. You can change the selection later.
5. Select **Mirror database**. After two to five minutes, open **Monitor replication** and refresh.
6. Wait until every container shows its initial copy complete; a database-level **Running** status does not mean they all have. Large containers take longer.

![New connection page for Azure Cosmos DB for NoSQL with the endpoint, a connection name and Account key as the authentication kind](../assets/setup/chapter-13/connection-configuration.png)

*Figure 24.2: Connection settings on a public network. Image: Microsoft, from [Tutorial: Configure Microsoft Fabric mirrored databases from Azure Cosmos DB](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-tutorial), CC BY 4.0.*

### Restricted accounts: use the account firewall without a gateway

Use the [account-firewall procedure](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-private-network?pivots=firewall-path) only if the network owner approves the service allowlist. For a private endpoint, temporarily change public access to **Selected networks**, never **All networks**. For a VNet service endpoint, keep **Selected networks** and preserve the existing virtual-network rules.

1. Follow the guide to allow service-tag IPv4 ranges for `DataFactory` in the Fabric capacity region and `PowerQueryOnline` across all regions. Alternatively, the guide documents a Cosmos DB network security perimeter route in preview, which also needs the regional `PowerBI` tag.
2. Create the mirror in the Fabric portal using **Azure Cosmos DB v2** and **Organizational account**, not an account key. Select and verify the intended containers.
3. For a private endpoint, after confirming replication, restore public access to **Disabled** and check that replication continues with the trusted-workspace bypass in place. If you remove temporary IP rules, allow the required services again before creating another mirror or manually changing the container selection.

### Step 4: Private accounts: prepare the network

Work through these with the Azure and Fabric administrators, following [Configure mirroring for Azure Cosmos DB accounts with network restrictions](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-private-network):

1. Keep the private endpoint and the `privatelink.documents.azure.com` DNS zone, and make sure the gateway's network resolves the account to it.
2. Check that the capacity supports the VNet data gateway. Note the trusted workspace ID from the `/groups/<workspace-id>/` part of its URL.
3. Register the `Microsoft.PowerPlatform` resource provider in the subscription.
4. Create a dedicated subnet of `/27` or larger, delegated to `Microsoft.PowerPlatform/vnetaccesslinks`, with routes to the private endpoint and no other resources.
5. Give the subnet outbound access to `login.microsoftonline.com` through a NAT gateway, not default outbound access.

For a VNet service endpoint instead of a private endpoint, leave public access on **Selected networks**, enable the `Microsoft.AzureCosmosDB` service endpoint on the gateway subnet, and add that subnet to the account's virtual-network rules. Keep the OAuth, role and bypass steps, and do not disable public access.

### Step 5: Private accounts: create the gateway connection

1. In Fabric, go to **Settings** > **Manage connections and gateways** > **Virtual network data gateways** > **New**. Select the capacity, subscription, resource group, VNet and delegated subnet, then save and wait for provisioning.
2. Check that the person creating the connection has connection-creator rights on that gateway; workspace and Cosmos DB roles do not grant them.
3. Under **Connections** > **New**, choose **Virtual network**, the gateway, **Azure Cosmos DB v2**, the account endpoint, **OAuth 2.0** and privacy level **Organizational** (Figure 24.3).
4. Sign in as the principal from Step 2, leave **Skip test connection** cleared and select **Create**.

![New connection pane with Virtual network selected, connection type Azure Cosmos DB v2, OAuth 2.0 authentication and Organizational privacy level](../assets/setup/chapter-13/private-gateway-connection.png)

*Figure 24.3: The gateway connection for a private account. Image: Microsoft, from [Configure mirroring for Azure Cosmos DB accounts with network restrictions](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-private-network), CC BY 4.0.*

### Step 6: Private accounts: create and start the mirror

The mirrored-database wizard cannot select a gateway connection, so create the item with the REST API on this path. A cloud connection is the separate account-firewall path, not a way to reuse the gateway.

1. Find the connection's GUID, not its display name. If several connections match, check the gateway and endpoint.
2. Get a token for the Fabric API, and keep it out of logs:

   ```powershell
   az account get-access-token --resource https://api.fabric.microsoft.com --query accessToken -o tsv
   ```

3. Create the item with the guide's complete definition: a Base64-encoded `mirroring.json` part and a `.platform` metadata part. The [public definition contract](https://learn.microsoft.com/rest/api/fabric/articles/item-management/definitions/mirrored-database-definition#definition-parts) requires `mirroring.json` but makes `.platform` optional; this example retains both guide parts. Put the source connection and target inside `mirroring.json`, not in top-level request `properties`. The call needs the delegated scope `MirroredDatabase.ReadWrite.All` or `Item.ReadWrite.All`.

   ```http
   POST https://api.fabric.microsoft.com/v1/workspaces/<workspace-id>/mirroredDatabases
   Authorization: Bearer <access-token>
   Content-Type: application/json

   {
     "displayName": "<mirror-name>",
     "definition": {
       "parts": [
         { "path": "mirroring.json", "payload": "<base64>", "payloadType": "InlineBase64" },
         { "path": ".platform", "payload": "<base64>", "payloadType": "InlineBase64" }
       ]
     }
   }
   ```

4. If the call returns `202 Accepted`, follow the [long-running operation pattern](https://learn.microsoft.com/rest/api/fabric/articles/long-running-operation) (`Location`, `Retry-After`). Take the new item's ID from the result, not from a name search.
5. Start replication:

   ```http
   POST https://api.fabric.microsoft.com/v1/workspaces/<workspace-id>/mirroredDatabases/<mirrored-database-id>/startMirroring
   Authorization: Bearer <access-token>
   ```

6. In the item's details, confirm the source database and connection GUID. The definition targets the whole database, so check which containers it mirrors before you approve sensitive data.

[Automating Mirroring with the REST API](../part-1-concepts/07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md) covers the API in more depth.

## Verify

Run a canary with one disposable item in a test container.

1. After the initial load, compare counts and a few known item IDs during a quiet period: `SELECT VALUE COUNT(1) FROM c` in Data Explorer (uses request units) against `SELECT COUNT(*) FROM [dbo].[<container-name>]`.
2. In the Azure portal's Data Explorer, insert an item with a unique `id`, the container's real partition-key property and a marker:

   ```json
   { "id": "fabric-canary-001", "<partitionKeyProperty>": "<value>", "validation_stage": "inserted" }
   ```

3. In the SQL analytics endpoint, look it up and note when it appears:

   ```sql
   SELECT id, validation_stage
   FROM [dbo].[<container-name>]
   WHERE id = 'fabric-canary-001';
   ```

4. Change `validation_stage` to `"updated"` in the source, and check that the change arrives.
5. Delete the item (same `id` and partition key) and check that the row disappears. Do not delete containers or wait for TTL as part of this test.

Then check nested data. This query expands an `items` array; replace the names with your own, and use `OUTER APPLY` to keep rows without the array:

```sql
SELECT o.id, i.productId, i.quantity
FROM [dbo].[<container-name>] AS o
CROSS APPLY OPENJSON(o.items)
  WITH (productId varchar(100) '$.productId', quantity int '$.quantity') AS i;
```

- Check nulls, numbers, mixed-case property names and missing properties with a separate sample.
- If Spark shows a row that SQL does not, check query access and endpoint metadata sync. Use Explorer **Refresh**; on endpoints using new metadata sync (V2), check `sys.dm_db_external_tables_log_status`. See [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md). For Spark, add the mirror to a lakehouse (**Get data** > **New shortcut** > **Microsoft OneLake**) and use a notebook.
- If TTL matters to you, prove the behaviour once with a short-TTL test container.
- The **Source database** view reads the live account and uses request units (Figure 24.4), so do not use it to check freshness.

![View ribbon with Source database highlighted; the NoSQL explorer lists OrdersDB containers and shows an order document as JSON](../assets/setup/chapter-13/cosmos-source-explorer-query.png)

*Figure 24.4: The Source database view queries the live account, not the OneLake copy. Image: Microsoft, from [Tutorial: Configure Microsoft Fabric mirrored databases from Azure Cosmos DB](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-tutorial), CC BY 4.0.*

## Limits and data types

| Topic | Limit or behaviour |
| --- | --- |
| Schema drift | New properties add columns; removed ones stay as columns with nulls; a renamed property arrives as a new column. |
| Type changes | Upcast where possible, otherwise null (an array changed to a string becomes null). Mixed types give no guaranteed column type. |
| Type changes to existing items | Appear only after a backup that includes them and a restart. |
| Nested JSON | JSON strings, not flattened; expand with `OPENJSON` and `CROSS APPLY` or `OUTER APPLY`. |
| Large values | `varchar(max)` up to 2 MB in tables created after 18 November 2025; older tables keep `varchar(8000)` until recreated. |
| Column names | Spaces and characters such as `=`, `;`, `{}` and `()` are supported. |
| Partitioning | The partition key is an ordinary column; custom partitioning is not supported. |
| Replaced containers | Deleting a container and adding a similar one replaces the table's data. |
| Deletes | Explicit and TTL deletes replicate; there is no soft delete or analytical TTL. |
| Source Data Explorer | Read-only and always on; it uses Azure permissions and request units. |
| Workspace Viewers | Cannot preview or query the SQL analytics endpoint. |
| Delta change data feed | Conflicting general and source guidance; obtain source-specific confirmation before building on it. |
| CI/CD | No built-in CI/CD for the mirrored database. |
| Customer-managed keys | Source limitations and the security matrix disagree; confirm OneLake coverage before a CMK-mandated deployment. |
| Stop and start | No pause; a restart reloads every container. |

Two support conflicts remain. The [Cosmos DB FAQ](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-faq) says CDF is unsupported, while the [extended-capabilities overview](https://learn.microsoft.com/fabric/mirroring/extended-capabilities#delta-change-data-feed) says it is available for all mirroring sources. The [source limitations](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-limitations#security-limitations) exclude OneLake CMK, while the [security matrix](https://learn.microsoft.com/fabric/security/security-feature-availability#feature-availability-by-fabric-item-type) marks it supported for Mirrored Azure Cosmos DB. Do not infer source support from the general statements; obtain confirmation for the actual mirrored item before relying on either capability.

## Operate

### Handover checklist

- Account, database and containers; Fabric item and connection IDs; connection owner.
- Backup tier, write region and capacity region.
- Credential type, rotation owner, and the reload window that key rotation needs.
- Private route: gateway, subnet, NAT gateway, bypass entries and OAuth principal, each with an owner.
- Initial-load and canary timings, and who can query the endpoint or open the source explorer.

### Day-to-day operation

- Watch each container in **Monitor replication** ([Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md)). **Running with warning** works but needs attention; **Stopping**, **Stopped**, **Failed** and **Error** need action.
- Bursts of updates and deletes can briefly delay replication.
- Stopping replication keeps the OneLake data, but there is no pause. For one stuck container, deselect and reselect it instead of restarting the whole mirror. If you used the account-firewall path and restored the original rules, container changes require the setup allowlist again.

### Cost

- On provisioned Fabric capacity, core replication compute is free and eligible storage is included up to the capacity's allowance; see [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md).
- The 7-day backup tier is free when you enable it for mirroring; the 30-day tier is billed at Azure's price.
- SQL, Spark and Power BI queries use Fabric capacity, not request units.
- The source explorer, validation queries and Spark write-back to Cosmos DB use request units.
- Egress charges and extra latency apply when the account's write region differs from the capacity's region.

### Security

- Workspace users inherit access to the mirror. To keep analysts out of the source explorer, share only the SQL analytics endpoint.
- Rebuild the access controls you need in Fabric; see [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md).

### Restore and recovery

A continuous-backup restore **into a new account** does not restore network settings or data-plane role assignments ([what is not restored](https://learn.microsoft.com/azure/cosmos-db/continuous-backup-restore-introduction#what-isnt-restored)). For that recovery path, recreate the network rules and roles, then a new connection and mirror.

## Troubleshoot

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| An error saying the account does not have continuous backup | Backup is still periodic, or the migration has not finished | Enable it, and wait for **Point in Time Restore** to appear. |
| Continuous backup cannot be enabled | Analytical store was once disabled on a container | Use a new account; do not disable analytical store to prepare for mirroring. |
| A multi-region-write account cannot be mirrored | The mirroring connector excludes it, even though Azure continuous backup supports multi-write restore | Plan an approved single-write-region source; backup enablement alone does not make the account eligible. |
| `SQLAPIendpoint` error when loading databases | The connection's account key is no longer valid | Update the key, then set up mirroring again. |
| "internal server error" in **Monitor replication** | Missing Entra ID data-plane roles, or throttling | Check `readMetadata` and `readAnalytics`; deselect and reselect affected containers; then contact support. |
| A container shows no rows replicated for a long time | Replication is stuck | Deselect and reselect the container; then contact support. |
| No tables, or only the `_rid` column, in the SQL analytics endpoint | Tables or columns are not ready yet | Refresh the **Schemas** and **dbo** nodes; check **Monitor replication**. |
| New items missing from SQL queries | Replication or metadata-sync delay | Check **Last refreshed**; query in Spark; if only SQL lacks the items, contact support. |
| `JSON text isn't properly formatted. Unexpected character '"' is found at position` | A table created before 18 November 2025 holds JSON over 8 KB | Recreate the table to get `varchar(max)`. |
| Old type or null after a type change | The initial load used an older backup, or items have mixed types | Fix the source types; restart after the next backup. |
| Gateway OAuth fails with an invalid-token error | No outbound route to Microsoft Entra ID, or DNS problems | Check the NAT gateway, `login.microsoftonline.com` and DNS. |
| The wizard cannot select the gateway connection, or the mirror stays empty | Portal limitation, or missing source details in the REST definition | Create the item with REST and the guide's complete definition; verify the connection GUID and source database. |
| Gateway test passes but replication will not start | Missing ACL bypass, trusted workspace ID or data-plane roles | Check `EnableFabricNetworkAclBypass`, the workspace resource ID and the roles. |
| The portal cannot test the connection, list databases or change containers on the account-firewall path | Required service IPs are not allowed for setup | Check the region and the guide's DataFactory and PowerQueryOnline allowlist; use the gateway path instead if policy does not allow the firewall changes. |
| **Last refreshed** does not change | No source changes since the last sync | Make a test change. |

## Cosmos DB in Microsoft Fabric

Cosmos DB in Microsoft Fabric is Fabric's own NoSQL database, built on the same engine as Azure Cosmos DB. Every database is mirrored into OneLake as Delta tables automatically, with no connection, backup setting or network setup. As with [SQL Database in Fabric](17%20-%20SQL%20Database%20in%20Fabric.md), the mirror is part of the database.

### What gets mirrored

- Every container, from the moment the database is created. You cannot turn the mirror off or choose containers.
- Inserts, updates and deletes in near real time, typically within seconds, depending on the volume of changes.
- V-ordered Delta tables, so Power BI can use Direct Lake over them.
- Your data stays in your tenant and in the workspace's region.

### Check replication status

Open the database in the Fabric portal and go to its replication section. It shows the status of the last sync and any errors. Opening the SQL analytics endpoint is not proof that every container's initial copy has completed; check replication status and sample rows or counts.

### Query with T-SQL

From the database, switch from the NoSQL Data Explorer to the **SQL analytics endpoint**; you can switch back at any time. Each container is a table named `[<database-name>].[<database-name>].[<container-name>]`:

```sql
SELECT categoryName, COUNT(*) AS quantity
FROM [<database-name>].[<database-name>].[<container-name>]
GROUP BY categoryName;
```

Nested arrays arrive as JSON strings. Expand them with `OPENJSON`. This example, adapted from Microsoft's sample data, unpacks a `priceHistory` array:

```sql
SELECT p.name, ph.priceDate, ph.historicalPrice
FROM [<database-name>].[<database-name>].[<container-name>] AS p
CROSS APPLY OPENJSON(p.priceHistory)
  WITH (priceDate datetime2, historicalPrice float '$.price') AS ph
WHERE p.docType = 'product';
```

Cross-database queries can join Cosmos DB tables with other databases in the same workspace.

### Query with Spark

1. Create a lakehouse, then select **Get data** > **New shortcut**.
2. Select the Cosmos DB database and the tables you want. You need Contributor or higher in the workspace; Viewers cannot create shortcuts.
3. Open a notebook from the lakehouse and query the shortcut table:

   ```python
   df = spark.sql("SELECT * FROM <shortcut-table-name> LIMIT 10")
   display(df)
   ```

### Limits to plan for

- The [Cosmos DB in Fabric limitations](https://learn.microsoft.com/fabric/database/cosmos-db/limitations#data) warn that JSON strings over 8 KB are truncated in its SQL analytics endpoint, with the error `JSON text is not properly formatted. Unexpected character '"' is found at position`. The [general mirroring troubleshooting guide](https://learn.microsoft.com/fabric/mirroring/troubleshooting#some-of-the-data-in-my-column-appears-to-be-truncated) lists 2 MB for newer native Cosmos DB tables. The guides disagree: plan for 8 KB and test your item and endpoint before relying on longer strings, or read large documents with Spark.
- The [native database limitations](https://learn.microsoft.com/fabric/database/cosmos-db/limitations#private-link-support) do not support Private Link. Fabric tenant-level ingress controls do not establish Private Link support for the native Cosmos DB endpoint.
- Customer-managed keys are not available.
- A database holds up to 25 containers by default; a support ticket can raise this.

See [Cosmos DB in Fabric limitations](https://learn.microsoft.com/fabric/database/cosmos-db/limitations) for the full list.

### Compare the two

| Topic | Azure Cosmos DB, mirrored | Cosmos DB in Microsoft Fabric |
| --- | --- | --- |
| Setup | Continuous backup, a connection and a mirrored database item | None: mirroring starts with the database |
| Turning it off | Stop replication; a restart reloads everything | Not possible |
| Containers | You choose | All containers |
| Latency | Near real time; minutes for large volumes | Near real time; typically seconds |
| Source billing | Azure request units and backup tier; mirroring itself uses no request units | Fabric capacity units |
| Authentication | Read-write key or Entra ID | Entra ID only |
| Private networking | Account firewall with trusted workspace, or VNet data gateway with trusted workspace and REST | Private Link not supported for the native database |
| CI/CD | No built-in support for the mirror | Deployment pipelines and Git integration |
| Large JSON in the SQL analytics endpoint | Up to 2 MB in tables created after 18 November 2025 | Plan for truncation above 8 KB |

## Further reading

- [Mirroring Azure Cosmos DB in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db)
- [Tutorial: Configure Microsoft Fabric mirrored databases from Azure Cosmos DB](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-tutorial)
- [Configure mirroring for Azure Cosmos DB accounts with network restrictions](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-private-network)
- [Limitations in Microsoft Fabric mirrored databases from Azure Cosmos DB](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-limitations)
- [FAQ: Microsoft Fabric mirrored databases from Azure Cosmos DB](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-faq)
- [Troubleshoot Microsoft Fabric mirrored databases from Azure Cosmos DB](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-troubleshooting)
- [Mirror OneLake in Cosmos DB in Microsoft Fabric](https://learn.microsoft.com/fabric/database/cosmos-db/mirror-onelake)
- [Access mirrored Cosmos DB in Fabric data from a lakehouse](https://learn.microsoft.com/fabric/database/cosmos-db/how-to-access-data-lakehouse)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 23: Google BigQuery](23%20-%20Google%20BigQuery.md) | **Next:** [Chapter 25: Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md)
