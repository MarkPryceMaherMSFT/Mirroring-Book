# Chapter 5: Securing Mirrored Data

> **Part 1: Concepts and Architecture**
>
> **Purpose:** Decide who can read mirrored data on each read path, set up least-privilege access, and protect the connections, network and audit trail around a mirror.

**Part index:** [Chapters in Part 1](readme.md)

Core mirroring does not carry over source row-level security, column-level security, masking or sensitivity labels. Decide again in Fabric who can read the replica, and test the controls for each permitted read path. Snowflake security-role replication was [announced in preview](10%20-%20Extended%20Capabilities.md); do not rely on it without a supported setup and verification.

[Policy Weaver](https://github.com/microsoft/Policy-Weaver) is a separate open-source accelerator that maps supported Snowflake, Databricks and Dataverse policies to OneLake roles. Its Dataverse adapter is labelled Beta. A translated policy is not proof of enforcement: review its scope, privileges and limitations, and test with restricted users before sharing.

Microsoft runs the service, its authentication and its encryption. You own the identities, the permissions, the source credentials, the network policy and the rules about who sees what.

> **Warning:** Changing a SQL analytics endpoint's data access mode makes every SQL analytics endpoint in the workspace briefly unavailable and cancels their running and queued queries. Switching to user identity mode deletes the endpoint's SQL roles, and switching either way removes table-valued and scalar functions. Plan it as a change, not a fix.

![1.00](../assets/diagrams/chapter-04/diagram-03.png)

*Figure 5.1: Credential, encryption and access-control families. The right-hand chain is conceptual: the endpoint's mode determines whether OneLake reader roles or SQL table policies govern a SQL read, rather than requiring both for every request.*

## Three layers of permission

| Layer                                | What it decides                                                          | Default                                                                                         |
| ------------------------------------ | ------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------- |
| Workspace roles and item permissions | Who can open, configure and share the mirrored database and its endpoint | Workspace roles cover every item; sharing grants Read on the mirrored database and its endpoint |
| OneLake security                     | Which tables, rows and columns a reader can read through OneLake         | The DefaultReader role gives everyone with ReadAll every table                                  |
| SQL permissions                      | What a SQL query on the endpoint can read                                | New endpoints use delegated identity mode, where SQL permissions decide                         |

* To use the SQL analytics endpoint at all, a reader needs Fabric **Read** on the item, through a workspace role or sharing. A SQL `GRANT` alone cannot make the endpoint connectable, and Read alone does not grant every table.
* Give consumers the **Viewer** role or item sharing. **Admin**, **Member** and **Contributor** are authoring roles that include Write, which overrides OneLake read rules apart from a few SQL analytics endpoint cases covered below. So never test security with your own admin account.
* The Azure Databricks Storage item works differently: workspace roles alone do not grant its data. See [Azure Databricks Unity Catalog](../part-2-sources/26%20-%20Azure%20Databricks%20Unity%20Catalog.md).

## Which security applies on each read path

| Read path                                                           | Identity that reads                           | Rules that apply                                                                                                                                                          |
| ------------------------------------------------------------------- | --------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| SQL analytics endpoint, delegated identity mode (the default)       | The item owner, on the reader's behalf        | SQL permissions, RLS, CLS and masking authorise the reader. The owner's OneLake access is still required; the reader's OneLake filters do not carry across automatically. |
| SQL analytics endpoint, user identity mode                          | The signed-in reader                          | OneLake roles for tables, rows and columns; SQL permissions for views, procedures and functions. No dynamic data masking.                                                 |
| Power BI, Direct Lake on SQL                                        | The viewer (SSO) or a fixed identity          | The endpoint's permissions. SQL views and SQL RLS make queries fall back to DirectQuery.                                                                                  |
| Power BI, Direct Lake on OneLake                                    | The viewer (SSO) or a fixed identity          | OneLake security only. **SQL RLS on the endpoint is not applied.** Use OneLake roles or semantic-model RLS.                                                               |
| Power BI, Import                                                    | The identity that refreshes the model         | Endpoint rules at refresh time only. Recreate per-viewer rules as semantic-model RLS.                                                                                     |
| Power BI, DirectQuery                                               | The viewer (SSO) or the connection's identity | The endpoint's permissions.                                                                                                                                               |
| Spark and notebooks                                                 | The user, or the identity the job runs as     | OneLake security. SQL rules do not apply.                                                                                                                                 |
| Other OneLake readers (ADLS APIs, Azure Databricks, Table Read API) | The caller                                    | OneLake security. A reader that cannot filter rows or columns is blocked from tables with those rules.                                                                    |
| Lakehouse shortcut                                                  | Whichever engine reads it                     | The rules at both the shortcut and the mirrored table.                                                                                                                    |
| Fabric data agent                                                   | The user asking the question                  | Only what that user can read directly. Sharing the agent does not grant data access.                                                                                      |
| IQ Sharing to another tenant                                        | Users in the consumer tenant                  | Source OneLake security is not honoured. The consumer secures the data.                                                                                                   |

A SQL rule protects reads through that SQL engine only. It is not applied by Spark, direct OneLake readers or Direct Lake on OneLake. Secure each permitted path using the controls and actual reader identity for that path.

**Search indexes.** The Azure AI Search (Foundry IQ) OneLake indexer reads lakehouse files, not Delta tables, so it cannot index mirrored tables directly. Its permission-aware retrieval excludes shortcut content, and the search service needs Contributor on the workspace. Treat any index built from mirrored data as a separate copy, with its own access rules and its own delay after you revoke access.

## OneLake security for mirrored databases

OneLake security roles live on the Fabric item that holds the data, not on the source database. Mirrored databases, mirrored catalogs and Azure Databricks mirrored catalogs support **Read** roles.

A role has a permission (Read), a scope (tables, schemas or folders) and members: Microsoft Entra users, groups, service principals or managed identities. It can also filter rows with row-level security (RLS) and hide columns with column-level security (CLS). Folder grants apply to everything below them.

Roles only grant. Without a grant, access is denied, and there is no Deny role that cancels another role's grant (unlike SQL `DENY`).

### DefaultReader and how roles combine

* **Check DefaultReader first.** On a mirrored database, its members are everyone with ReadAll. On a mirrored catalog, including an Azure Databricks mirrored catalog, they are everyone with Read, so sharing a catalog can expose every table unless you narrow DefaultReader.
* On a OneLake-secured item, ReadAll gives data access through DefaultReader. If you delete or narrow DefaultReader, ReadAll alone no longer grants data.
* Within one role, its table, row and column rules all apply.
* Across roles, table grants add up and RLS filters on the same table combine with OR. A second, unrestricted role defeats a row filter.
* Allowed columns also combine across roles, except on the SQL analytics endpoint, where they intersect.
* Keep RLS and CLS that must work together in the same role. Overlapping roles that expose different columns of a table, where either role filters its rows, are not supported.
* DefaultReader membership that comes from ReadAll cannot be removed one person at a time. Remove the underlying item permission instead.

### Create a least-privilege reader role

Follow [Create and manage OneLake security roles](https://learn.microsoft.com/fabric/onelake/security/create-manage-roles), starting with a small synthetic dataset.

1. List what already grants access: workspace roles, item shares, groups, existing OneLake roles, DefaultReader, the endpoint's access mode, and the identities your reports and apps use.
2. Open the mirrored database and select **Manage OneLake security**. You need Write or Reshare on the item, which normally means Admin or Member.
3. Select **New**, give the role a descriptive alphanumeric name, and choose **Grant** › **Read**. Keep the name to 124 characters or fewer, or it will not sync to the SQL analytics endpoint.
4. Choose **Selected data** and the approved tables. **All data**, or a parent folder, includes tables added later, so approve that on purpose.
5. Add RLS and CLS to the selected table, in the same role.
6. Add an Entra security group as the member; mail-enabled security groups and distribution lists are not supported. Check that DefaultReader or another role does not still grant broader access, then save the role.
7. Grant the group Fabric Read on the item. If SQL queries must apply the role, switch the endpoint to user identity mode, as described below. Never grant Contributor to fix a reader's error.
8. Use the role's **Members** view to see a principal's roles, and **Data** to see who can read a table. Test as an allowed and as a denied non-admin user, on every engine you approve.

For example, a UK sales role could include only `dbo.Orders`, filter it to UK rows and hide `CustomerEmail`. In the role's row security editor, enter:

```sql
SELECT * FROM [dbo].[Orders]
WHERE [SalesRegion] = 'UK'
```

This defines the role's filter; it does not create a SQL security policy. OneLake RLS uses a [subset of SQL](https://learn.microsoft.com/fabric/onelake/security/row-level-security-syntax): one table per rule, with no dynamic or multi-table rules. Hide `CustomerEmail` in the column security editor.

OneLake roles restrict Viewers and people you share the item with. Admins, Members and Contributors keep their access. The SQL analytics endpoint has three exceptions: RLS in user identity mode applies to everyone, shortcut-backed tables can deny them, and a failed security sync can restrict them. Test with a real least-privilege account.

## SQL analytics endpoint security

The endpoint's data access mode decides which system controls table reads.

| Security target                 | Delegated identity mode (default)                | User identity mode                          |
| ------------------------------- | ------------------------------------------------ | ------------------------------------------- |
| Who reads OneLake               | The item owner                                   | The signed-in user                          |
| Tables                          | SQL `GRANT`, `REVOKE` and `DENY`                 | OneLake roles; SQL table grants are ignored |
| Rows                            | SQL security policies (`CREATE SECURITY POLICY`) | RLS in OneLake roles                        |
| Columns                         | SQL `GRANT SELECT` on a column list              | CLS in OneLake roles                        |
| Dynamic data masking            | SQL masking rules on columns                     | Not supported                               |
| Views, procedures and functions | SQL permissions                                  | SQL permissions                             |

Both modes require Fabric Read on the item. Creating OneLake roles does not change the mode, and new metadata sync has nothing to do with it.

### Change the access mode

1. As an Admin or Member, open the SQL analytics endpoint and select the **Security** tab.
2. Select **View data access mode** › **Data access mode settings**.
3. Select **User's identity access mode** (OneLake roles govern tables) or **Delegated identity access mode** (SQL governs everything), then select **Apply** › **Continue**.

![1.00](../assets/setup/chapter-04/sql-endpoint-user-identity-mode.png)

*Figure 5.2: Choosing the SQL analytics endpoint's data access mode. Image: Microsoft, from* *[OneLake security for SQL analytics endpoints](https://learn.microsoft.com/fabric/onelake/security/sql-analytics-endpoint-onelake-security), CC BY 4.0.*

Before you switch:

* Script the SQL roles, memberships, grants, security policies and functions you need. Switching back does not restore them.
* Before moving to user identity mode, create the OneLake roles: readers without a role lose table access.
* Before moving to delegated identity mode, make sure the item owner has OneLake access. Queries can fail if the owner cannot read the data.
* Agree an outage window, because every endpoint in the workspace is interrupted. Microsoft suggests outside business hours.

### SQL controls in delegated mode

| Control                               | Use it to                                                                                                                                 |
| ------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| Object permissions and database roles | Limit readers to approved schemas, tables, views or procedures. Prefer these to the broad **Read all SQL analytics endpoint data** share. |
| SQL RLS                               | Filter the rows that SQL queries return. Spark and other OneLake readers do not see this filter.                                          |
| SQL CLS                               | Grant only approved columns. Queries must list their columns, because `SELECT *` fails on a denied column.                                |
| Dynamic data masking                  | Hide values from casual readers. It does not encrypt data or stop inference, and users with `UNMASK` see the real values.                 |

You do not run `CREATE USER` on the endpoint: `GRANT` and `DENY` create the database principal, and the reader still needs Fabric item access. See [SQL granular permissions](https://learn.microsoft.com/fabric/data-warehouse/sql-granular-permissions).

To check a user's SQL permissions on an object, connect as that user and run:

```sql
SELECT *
FROM sys.fn_my_permissions('dbo.Orders', 'OBJECT');
```

This shows SQL permissions only. It does not list workspace or item grants, and in user identity mode SQL table permissions do not decide access. Use it alongside **Manage permissions** and the role's **Members** and **Data** views.

#### Share a view without sharing the base table

Use this pattern when a SQL consumer needs an approved projection but should not see the underlying mirrored table. Test it in **delegated identity mode** with a non-admin reader and a same-owner view and non-shortcut table in the **same endpoint**. Where SQL ownership chaining applies, the view can read the table without granting direct access. Do not rely on a view to bypass OneLake security on a shortcut.

1. As an authorised endpoint administrator, create a view with an explicit column list. Share the item with **Read** only; leave **Read all SQL analytics endpoint data** (`ReadData`) and **Read all OneLake data** (`ReadAll`) off. Check group memberships, workspace roles and any inherited SQL grants as well.
2. Grant `SELECT` on the view to the existing Microsoft Entra reader. The example uses a placeholder identity and excludes customer details:

   ```sql
   CREATE OR ALTER VIEW dbo.vw_OrderSummary AS
       SELECT OrderID, OrderDate, TotalAmount
       FROM dbo.Orders;
   GO
   GRANT SELECT ON OBJECT::dbo.vw_OrderSummary TO [report-reader@contoso.com];
   ```

3. Connect as that reader. `SELECT TOP (1) * FROM dbo.vw_OrderSummary;` should work; `SELECT TOP (1) * FROM dbo.Orders;` should fail. Also test that the reader cannot open the raw OneLake data. If an unauthorised read works, find the broader grant rather than assuming the view is a boundary.

A report author can build a DirectQuery report in a separate workspace using the endpoint's SQL connection string. Sign in as the restricted reader for the test and confirm the semantic model uses the intended identity in the service. Contributor on the **report** workspace need not grant anything in the **source** workspace. If the author also needs to load and join their own tables, use a separate writable Warehouse or Lakehouse with scoped access. Do not give the author write permission on the mirror or try to create a writable sandbox in its read-only SQL analytics endpoint.

SQL rules stop at SQL. A Warehouse's SQL RLS and CLS do not follow its data through a shortcut, and a view or a filtered report does not protect a raw OneLake path. Review every path you have granted.

## Shortcuts and the identity that reads

* The engine's identity and the shortcut's authentication are separate settings. A pass-through OneLake shortcut checks both paths with the identity supplied by the engine; delegated SQL and Direct Lake on SQL can supply the owner rather than the viewer. A delegated shortcut uses its configured connection identity at the target. See [OneLake shortcut security](https://learn.microsoft.com/fabric/onelake/onelake-shortcut-security).
* External shortcuts, such as ADLS, Amazon S3 and Dataverse, read with the connection's stored credential. OneLake controls who can use the shortcut; the source application's own rules do not follow each reader.
* For a consumer SQL analytics endpoint that reads shortcuts to OneLake-secured data:
  * Use user identity mode. In delegated mode, the endpoint blocks shortcuts to tables with producer RLS or CLS, even if the reader has SQL permissions on the shortcut.
  * For a pass-through shortcut, grant the intended reader access to the consumer item and read access to the target data through OneLake security. Confirm the reader's effective group membership and use the same group at both ends where possible. Do not grant broad producer item permissions to fix a narrower target-path error.
  * Do not change the owner of shortcut-backed tables (`ALTER AUTHORIZATION`) or edit the `OLS_` roles to fix access.
* Keep the policy on the item that owns the data, and test the consumer's route.

## Test access before you share

Use synthetic records. A successful admin query proves nothing about a reader.

| Test                                                    | Expected result                                                                                  |
| ------------------------------------------------------- | ------------------------------------------------------------------------------------------------ |
| Allowed non-admin user, SQL                             | Connects, and sees only the approved rows and columns                                            |
| Same user, supported Spark path                         | The subset approved for that identity's OneLake roles; investigate any unexpected broader access |
| Restricted user, direct file read or unsupported engine | Blocked                                                                                          |
| Denied user, unapproved table or column                 | Fails, or the data is absent                                                                     |
| User in several groups, plus DefaultReader              | Access matches the approved combination                                                          |
| Shortcut and Power BI consumers                         | The intended result under the real model and endpoint identities                                 |
| Membership removed, or a column renamed                 | Access ends after propagation, and the policy is still valid                                     |

Allow for propagation:

* Role changes take up to about five minutes to reach the SQL analytics endpoint. Group membership changes take about an hour, and engines can cache for longer.
* Until security sync completes in user identity mode, the endpoint can still evaluate the prior SQL permission state. Verify both allowed and denied reads before opening access or declaring a revocation effective.
* In delegated mode, the endpoint caches the owner's storage token, so a change to the owner's access can take 30 to 60 minutes.
* Plan urgent revocations with the security owner, and check that they took effect.

### Keep security in step with schema changes

* Renaming a table breaks its role association. Policies do not move with it, which can expose data until you reapply them.
* Renaming or removing a column that CLS allows makes the rule deny all access to the table until you fix it. Dropping a column used in RLS stalls metadata sync.
* In user identity mode, security sync copies OneLake roles to the endpoint as `OLS_` roles. Do not edit them, because sync overwrites them. Repeated sync errors pause the sync, which resumes when you change or create a role. Fix the role in the item where it was defined, instead of toggling modes.
* Schema names, and columns in `sys.columns`, can stay visible to readers who cannot read the data. That is expected.

### Troubleshoot access

| Symptom or error                                                          | Cause                                           | Fix                                                                                         |
| ------------------------------------------------------------------------- | ----------------------------------------------- | ------------------------------------------------------------------------------------------- |
| The reader cannot connect to the endpoint, despite SQL grants             | No Fabric Read on the item                      | Share the item or give the reader Viewer                                                    |
| "Row-level security policy references a column that no longer exists."    | A column in a role's RLS was renamed or dropped | Update the role in the item where it was created, or restore the column                     |
| "Column-level security policy references a column that no longer exists." | A column in a role's CLS was renamed or dropped | Update the role, or restore the column                                                      |
| "Security policy references a table that no longer exists."               | The table was renamed or dropped                | Update or remove the affected roles                                                         |
| "User principal is not supported."                                        | A role member's Entra account was deleted       | Remove the user from the role, often DefaultReader                                          |
| A shortcut query fails in delegated mode                                  | The producer table has OneLake RLS or CLS       | Plan a consumer-endpoint migration to user identity mode using the change precautions above |
| Every query fails after a switch to delegated mode                        | The item owner lacks OneLake access             | Restore the owner's access                                                                  |
| A Direct Lake report shows unfiltered rows                                | Direct Lake on OneLake ignores SQL RLS          | Add OneLake roles or semantic-model RLS                                                     |

## Sharing and permissions

Sharing gives a person or group access to the mirrored database and its SQL analytics endpoint without making them a workspace member. The default grant is **Read**: they can open the items, not read every table.

| Sharing option                           | Grants                             | Effect                                                                                          |
| ---------------------------------------- | ---------------------------------- | ----------------------------------------------------------------------------------------------- |
| **Read all SQL analytics endpoint data** | ReadData                           | Broad SQL read in delegated identity mode. In user identity mode, OneLake roles decide instead. |
| **Read all OneLake data**                | ReadAll and SubscribeOneLakeEvents | Data access through DefaultReader, plus OneLake event subscriptions.                            |
| **Read and write**                       | Write                              | Configuration changes and landing-zone access, but not editing the mirrored Delta tables.       |

* Admins and Members can share. Anyone with the Share permission can also manage grants through **Manage permissions**.
* Some sources publish with a managed identity: Azure SQL Database, Azure SQL Managed Instance on its change-feed route, Azure Database for PostgreSQL, Azure Database for MySQL and SQL Server 2025. That identity needs **Read and write** on the mirrored database. Check the portal's grant, especially if changing publishing identities. For mirrors created with the API, make the required grant before starting replication; see [Automating Mirroring with the REST API](07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md).
* To revoke access, check every route: direct shares, workspace roles, groups, OneLake roles including DefaultReader, SQL grants, and the identities that models and owners use.

### Share with another tenant

IQ Sharing, in preview, shares a whole supported Fabric item with another tenant. The consumer gets a read-only **Mirrored OneLake** item made of shortcuts, and reaches it through a lakehouse for notebooks, models and data agents. The source's OneLake security rules are not honoured, and producer SQL permissions do not travel: the consumer secures the data. Approve access to the entire item, including tables added later, not just the tables currently visible. Shares need an expiry date, and some regions, including UK South, are not supported. The [IQ Sharing overview](https://learn.microsoft.com/fabric/onelake/iq-share/onelake-share-overview) compares it with external data sharing, which can select individual tables.

## Credentials, connections and owners

* Fabric connections store source credentials. Readers of the mirror never need them.
* Keep these identities separate, and give each the least it needs. They are the source publishing identity, the connection principal, the deployment or API identity, the endpoint owner in delegated mode, and the readers. A publisher with Write has broad powers, so never reuse it as a reader.
* You cannot change a mirrored database's owner. If the owner leaves or becomes invalid, you must recreate the mirror, so create production mirrors with an automation identity ([Deploying Mirrored Databases with CI/CD](08%20-%20Deploying%20Mirrored%20Databases%20with%20CICD.md)). Changing a connection's owner does not fix an item owner problem, and it does not transfer OAuth credentials.
* Tenant admins can restrict the authentication methods and tenants that cloud connections may use, with [data connection policies](https://learn.microsoft.com/fabric/data-factory/data-connection-policies). A policy change can take an hour to apply, and can turn a working connection **Offline** with **Policy Evaluation Failure**. Check the policies when a mirror loses its connection with no change at the source.
* If you run Fabric for a whole tenant, the [admin connection APIs](https://learn.microsoft.com/fabric/data-factory/data-source-management#manage-connections-tenant-wide-with-the-admin-apis) list every connection, including on-premises and VNet data gateway connections, not just your own. Use them to find which mirrors depend on a connection before you rotate a credential or delete it. List Connections allows 10 requests a minute, so page through results and back off.
* Gateway roles, connection roles (Owner and User), workspace roles and the source credential's rights are all separate. See [gateway and connection roles](https://learn.microsoft.com/data-integration/vnet/manage-vnet-security-roles).

## Network

Treat these as separate controls, not one "private" switch:

* **Source networking.** The source firewall, its public or private endpoint and any data gateway decide how Fabric reaches the source. Push sources also need an outbound route to OneLake. Each source chapter in Part 2 covers its route, and [Appendix B: Data Gateway Reference](../appendix/gateway-reference.md) lists the gateway's role for each source.
* **Fabric Private Link.** Tenant or workspace Private Link controls access to Fabric itself. Gateway support does not imply Private Link support, so check the source chapter. The on-premises data gateway has [registration limits when Private Link is on](https://learn.microsoft.com/data-integration/gateway/service-gateway-install#related-considerations); agree the topology with your network owner rather than turning a tenant policy off.
* **Workspace outbound access protection.** Allow the required external sources in **Workspace settings** › **Outbound networking** › **Data connection rules**. The [separate Preview rules for the supported catalog providers](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-mirrored-catalogs-snowflake-database) use connection type, not individual endpoints. These rules restrict Fabric outbound traffic; they do not make a route private or grant an Open Mirroring publisher inbound access to OneLake. See [outbound access protection for mirrored databases](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-mirrored-databases).
* **OneLake outbound access protection.** It covers external and cross-workspace shortcuts; same-workspace shortcuts are unaffected. See [OneLake outbound access management](https://learn.microsoft.com/fabric/onelake/onelake-manage-outbound-access).

The Azure SQL Database network security perimeter has its own inbound and outbound rules: see [Azure SQL Database](../part-2-sources/13%20-%20Azure%20SQL%20Database.md). VNet data gateways support enterprise certificates and proxies, using individual certificate files rather than bundles: see [manage VNet data gateways](https://learn.microsoft.com/data-integration/vnet/manage-data-gateways#certificate--proxy-support).

## Encryption, governance and audit

* Data in transit uses TLS, and OneLake encrypts data at rest.
* Customer-managed-key support is source- and item-specific. [Azure Cosmos DB mirroring limitations](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-limitations) exclude OneLake CMK, while the [Fabric security availability matrix](https://learn.microsoft.com/fabric/security/security-feature-availability) marks the mirrored item supported. Obtain source-specific confirmation for the actual item before making CMK a deployment requirement.
* Microsoft Purview data loss prevention (DLP) supports mirrored databases. A restrict-access policy can block guests or all users when it detects sensitive data, while workspace admins keep access to fix it. If a reader suddenly loses access, check for a DLP restriction before you grant broader roles. See [DLP for Fabric and Power BI](https://learn.microsoft.com/purview/dlp-powerbi-get-started).
* Encryption, Conditional Access, Private Link and sensitivity labels add protection, but none replaces the right table, row and column rules.
* Fabric activity logs record control-plane events such as sharing and role changes. [OneLake diagnostics](https://learn.microsoft.com/fabric/onelake/onelake-diagnostics-overview) records data access through OneLake. Neither records every SQL statement.
* [SQL audit log configuration](https://learn.microsoft.com/fabric/data-warehouse/configure-sql-audit-logs) documents Warehouse, not mirrored SQL analytics endpoints. [Warehouse execution telemetry](https://learn.microsoft.com/fabric/data-warehouse/warehouse-workspace-monitoring) includes completed, user-initiated distributed queries on supported SQL analytics endpoints in Preview. It is not a complete SQL audit trail.

## Checklist before you share

* Agree the audience and the read paths you will allow.
* Put OneLake roles on the mirrored database, and narrow DefaultReader if it grants too much.
* Choose the endpoint's access mode before go-live: changing it later interrupts every SQL analytics endpoint in the workspace.
* Secure Direct Lake on OneLake models with OneLake roles or semantic-model RLS, not SQL RLS.
* Test with real least-privilege identities on every path, and test again after schema changes.
* Create the production mirror with an automation identity, and record every identity it depends on.

## Further reading

* [Fabric security overview](https://learn.microsoft.com/fabric/security/security-overview)
* [How OneLake security controls data access](https://learn.microsoft.com/fabric/onelake/security/data-access-control-model)
* [OneLake security for SQL analytics endpoints](https://learn.microsoft.com/fabric/onelake/security/sql-analytics-endpoint-onelake-security)
* [Create and manage OneLake security roles](https://learn.microsoft.com/fabric/onelake/security/create-manage-roles)
* [Share your mirrored database and manage permissions](https://learn.microsoft.com/fabric/mirroring/share-and-manage-permissions)
* [SQL granular permissions](https://learn.microsoft.com/fabric/data-warehouse/sql-granular-permissions)
* [Integrate Direct Lake security](https://learn.microsoft.com/fabric/fundamentals/direct-lake-security-integration)
* [Engines that read OneLake-secured data](https://learn.microsoft.com/fabric/onelake/security/read-secured-data)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 4: The Anatomy of a Mirrored Database](04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) | **Next:** [Chapter 6: Monitoring a Mirrored Database](06%20-%20Monitoring%20a%20Mirrored%20Database.md)
