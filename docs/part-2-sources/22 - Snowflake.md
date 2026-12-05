# Chapter 22: Snowflake

> **Part 2: Source Guides**
>
> **Purpose:** Mirror Snowflake managed tables into OneLake, add Iceberg tables through shortcuts, and keep the Snowflake-side cost under control.

**Part index:** [Chapters in Part 2](readme.md)

Snowflake is a multi-cloud data platform with separate storage and compute. Fabric Mirroring keeps selected Snowflake tables in OneLake as Delta tables, close to real time, so Power BI, Spark and T-SQL users can work with them without pipelines. Core mirroring compute is free on provisioned Fabric capacities (F2 or higher), but mirroring runs queries in Snowflake, so plan Snowflake credits as part of the design.

## At a glance

| Item | Detail |
| --- | --- |
| Status | GA, including scheduled mirroring of supported views |
| Mirroring type | Database mirroring for managed tables and views; metadata mirroring with shortcuts for Iceberg tables |
| How data moves | Pull: Fabric polls Snowflake streams, and Snowflake unloads change batches to a OneLake staging path |
| Gateway | Not needed for public accounts; VNet or on-premises data gateway for private accounts |
| Publishing identity | Not applicable: Fabric signs in as a Snowflake service user (key pair) or with Microsoft Entra ID SSO |
| Key limits | 1,000 tables; views refresh every 12 hours; no Private Link from Fabric to Snowflake |
| Last verified | 5 December 2026 |

## How it works

Snowflake objects reach Fabric by four routes. Keep them apart when you plan, test and budget.

| Route | What lands in Fabric | Freshness | Snowflake compute |
| --- | --- | --- | --- |
| Managed tables, mirrored | Delta tables copied into OneLake | Near real time; quiet tables back off to hourly polls | Warehouse credits for change reads; cloud-services credits for polling |
| Views and materialized views, mirrored | Query results copied into OneLake | Every 12 hours | Warehouse credits for each refresh; Fabric also charges for view mirroring |
| Iceberg tables in a mirrored database | Shortcuts; OneLake reads the source Parquet files as Delta | Latest Iceberg snapshot, seconds to minutes after a commit | Metadata discovery only; storage requests and egress at the cloud provider |
| Iceberg table through a lakehouse shortcut | A shortcut, with no mirrored database | As above | None from Fabric |

### Managed tables

Fabric creates a stream on each mirrored table and polls it. When the stream shows changes, Snowflake unloads the batch to a OneLake staging location and Fabric merges it into a Delta table (Figure 22.1). Quiet tables back off to one poll an hour and speed up when data changes. There is no schedule to set.

![Fabric polls Snowflake streams; Snowflake writes change batches through an inline URL to a OneLake landing zone; Fabric applies them to Delta tables](../assets/diagrams/edition-2/snowflake-staging.png)

*Figure 22.1: Managed tables: Fabric polls, Snowflake exports, Fabric applies the changes. [Editable Excalidraw source](../assets/diagrams/edition-2/snowflake-staging.excalidraw). [SVG](../assets/diagrams/edition-2/snowflake-staging.svg).*

Two network paths matter. The Snowflake connection (direct or through a gateway) carries Fabric's queries. The unload to OneLake staging needs its own authorisation: an inline SAS URL by default, or a storage integration if your account blocks inline unloads. A connection that signs in can still fail at the unload, so test both.

A stream stores an offset, not data, and depends on the table's retained history. If Fabric cannot read the changes before that history expires, the stream goes stale and the table needs a full reload (Figure 22.2).

![Stream states: created, consuming changes, caught up; if STALE_AFTER passes first, the stream goes stale and mirroring needs a new snapshot](../assets/diagrams/chapter-22/diagram-02.png)

*Figure 22.2: Snowflake stream lifecycle and the staleness risk.*

### Views

View mirroring is a paid extended capability that copies each view's results, not its definition. Complex views with unsupported functions or nested subqueries may fail. See [Extended Capabilities](../part-1-concepts/10%20-%20Extended%20Capabilities.md).

### Iceberg tables

Iceberg tables stay in their own storage: ADLS Gen2, Amazon S3 or Google Cloud Storage. Fabric mirrors the metadata and creates shortcuts, and OneLake generates Delta metadata over the existing Parquet files. This needs a second connection, to the storage, shared by every Iceberg table in the mirrored database. [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) explains how Fabric reads Iceberg tables.

**Not to be confused with the Snowflake database item**, where Snowflake writes Iceberg tables straight into OneLake as a single copy. That is not mirroring and has its own setup and network rules; see [Write Iceberg tables from Snowflake to OneLake](https://learn.microsoft.com/fabric/onelake/snowflake/create-snowflake-database-item).

## Before you start

Bring in the Fabric administrator (capacity, a workspace other than My workspace, connections), the Snowflake security administrator (user, role, keys, network policy), the table and warehouse owners (change tracking, retention, budget, DDL schedules) and, for Iceberg, the storage administrator. Then agree the basics:

1. Record the account hostname, warehouse, database, schemas and objects with their exact casing.
2. Check object types and the 1,000-table limit in [Limits and data types](#limits-and-data-types), and pick a small pilot.
3. Put the Fabric capacity in Snowflake's cloud region. Cross-region mirroring adds latency and egress charges.
4. Agree a DDL schedule with the owners of dbt and other schema tools, because each DDL change reloads the table.
5. Agree how long a stream may go unread, and what happens if the warehouse or the Fabric capacity is suspended.

Primary keys are not required. Inventory each schema you plan to mirror:

```sql
SHOW TABLES IN SCHEMA ANALYTICS_DB.SOURCE_SCHEMA;
SHOW ICEBERG TABLES IN SCHEMA ANALYTICS_DB.SOURCE_SCHEMA;
SHOW DYNAMIC TABLES IN SCHEMA ANALYTICS_DB.SOURCE_SCHEMA;
SHOW EXTERNAL TABLES IN SCHEMA ANALYTICS_DB.SOURCE_SCHEMA;
```

In the `SHOW TABLES` output, `kind` must be `TABLE` (not `TRANSIENT` or `TEMPORARY`), and `change_tracking` shows whether it is on. There is no published type-mapping table, so list the columns to test in each Fabric engine you plan to use:

```sql
SELECT table_name, column_name, data_type
FROM ANALYTICS_DB.INFORMATION_SCHEMA.COLUMNS
WHERE table_schema = 'SOURCE_SCHEMA'
  AND data_type IN ('VARIANT', 'OBJECT', 'ARRAY', 'GEOGRAPHY', 'GEOMETRY', 'VECTOR')
ORDER BY table_name, column_name;
```

## Network

Choose the route for the Snowflake connection, then check the staging path.

| Scenario | Supported? | Note |
| --- | --- | --- |
| Public Snowflake endpoint | Yes, direct | Select **None** for the gateway if Snowflake's network policy allows it. |
| Private endpoint or firewall-restricted account | Yes, through a gateway | VNet data gateway, or a standard-mode on-premises data gateway. |
| Private Link from the Fabric workspace to Snowflake | No | Not available yet; use a gateway. |
| Tenant **Block Public Internet Access**, or workspace inbound public access denied | No | Snowflake is not on the supported-source lists; the mirror pauses or will not start. |
| Workspace outbound access protection | Yes | Allow the Snowflake connection in the workspace's data connection rules. |
| Inline unloads blocked (`PREVENT_UNLOAD_TO_INLINE_URL = TRUE`) | Yes, with a storage integration | Without one, direct connections fall back to slower reads that can time out; gateway routes are blocked. |
| Iceberg tables where tenant or workspace Private Link is enabled | No | Iceberg virtualisation is not supported there, with or without a gateway. |

Microsoft lists the supported sources for [tenant-level Private Link](https://learn.microsoft.com/fabric/security/security-private-links-overview), [workspace-level Private Link](https://learn.microsoft.com/fabric/security/security-workspace-level-private-links-support) and [outbound access protection](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-mirrored-databases).

For a gateway route, use a standard-mode on-premises data gateway (not personal mode) on a supported release (see [Appendix B: Data Gateway Reference](../appendix/gateway-reference.md)), or a VNet data gateway whose delegated subnet has DNS and routes to Snowflake's private endpoint.

A connection test proves only that Fabric can sign in. Check the unload policy as well:

```sql
SHOW PARAMETERS LIKE 'PREVENT_UNLOAD_TO_INLINE_URL' IN ACCOUNT;
```

If it is `true`, configure a storage integration (Step 4). It changes how staging is authorised but does not remove staging. Do not weaken the policy to make mirroring work.

## Set up

Start with managed tables, and add Iceberg tables (Step 6) once the pilot works.

### Step 1: Prepare tables, retention and a probe table

The table owner, not the mirror role, enables change tracking before Fabric creates the first stream ([Snowflake: CREATE STREAM](https://docs.snowflake.com/en/sql-reference/sql/create-stream)). Do it for every mirrored table and in the process that creates new ones. It can lock the table while it runs, so schedule it with the application owner.

```sql
ALTER TABLE ANALYTICS_DB.SOURCE_SCHEMA.ORDERS
SET CHANGE_TRACKING = TRUE;
```

Check retention rather than assuming it from the edition:

```sql
SHOW PARAMETERS LIKE 'DATA_RETENTION_TIME_IN_DAYS'
IN TABLE ANALYTICS_DB.SOURCE_SCHEMA.ORDERS;
SHOW PARAMETERS LIKE 'MAX_DATA_EXTENSION_TIME_IN_DAYS'
IN TABLE ANALYTICS_DB.SOURCE_SCHEMA.ORDERS;
```

- Keep retention above zero. Standard edition allows at most one day of Time Travel for permanent tables; Enterprise and higher allow more. Do not reduce an existing setting.
- `MAX_DATA_EXTENSION_TIME_IN_DAYS` (14 days by default) lets Snowflake extend retention for unread streams. It is a ceiling, not a promise: check each stream's `STALE_AFTER` once Fabric creates it ([Snowflake: stream staleness](https://docs.snowflake.com/en/user-guide/streams-intro#data-retention-period-and-staleness)).
- Do not create, replace or read Fabric's streams yourself. Another consumer's DML would move the offset.

Create a disposable probe table in a test schema. The one-day retention is for the probe only.

```sql
CREATE TABLE ANALYTICS_DB.TEST_SCHEMA.FABRIC_MIRROR_PROBE (
  PROBE_ID NUMBER(10,0) NOT NULL,
  MARKER VARCHAR(30)
)
CHANGE_TRACKING = TRUE
DATA_RETENTION_TIME_IN_DAYS = 1;

INSERT INTO ANALYTICS_DB.TEST_SCHEMA.FABRIC_MIRROR_PROBE
VALUES (1, 'snapshot');
```

### Step 2: Create the mirror role and grants

Fabric needs `CREATE STREAM`, `SELECT`, `SHOW` and `DESCRIBE`; the last two come with the usage and select grants. The names are examples, and each object's owner runs its grants.

```sql
CREATE ROLE FABRIC_MIRROR_ROLE;
GRANT USAGE ON WAREHOUSE ANALYTICS_WH TO ROLE FABRIC_MIRROR_ROLE;
GRANT USAGE ON DATABASE ANALYTICS_DB TO ROLE FABRIC_MIRROR_ROLE;
GRANT USAGE ON SCHEMA ANALYTICS_DB.SOURCE_SCHEMA TO ROLE FABRIC_MIRROR_ROLE;
GRANT SELECT ON TABLE ANALYTICS_DB.SOURCE_SCHEMA.ORDERS TO ROLE FABRIC_MIRROR_ROLE;
GRANT CREATE STREAM ON SCHEMA ANALYTICS_DB.SOURCE_SCHEMA TO ROLE FABRIC_MIRROR_ROLE;

GRANT USAGE ON SCHEMA ANALYTICS_DB.TEST_SCHEMA TO ROLE FABRIC_MIRROR_ROLE;
GRANT SELECT ON TABLE ANALYTICS_DB.TEST_SCHEMA.FABRIC_MIRROR_PROBE TO ROLE FABRIC_MIRROR_ROLE;
GRANT CREATE STREAM ON SCHEMA ANALYTICS_DB.TEST_SCHEMA TO ROLE FABRIC_MIRROR_ROLE;
```

- Keep `CREATE STREAM` at schema scope and `SELECT` at object scope. Do not grant `ACCOUNTADMIN` or table ownership.
- Grant views one at a time, for example `GRANT SELECT ON VIEW ANALYTICS_DB.SOURCE_SCHEMA.APPROVED_VIEW TO ROLE FABRIC_MIRROR_ROLE;`.
- **Mirror all data** also picks up tables created later. If you use it, add a future grant and enable change tracking when tables are created:

```sql
GRANT SELECT ON FUTURE TABLES IN SCHEMA ANALYTICS_DB.SOURCE_SCHEMA
  TO ROLE FABRIC_MIRROR_ROLE;
```

### Step 3: Create the service user and key pair

Use a key-pair service user (`TYPE = SERVICE`), which cannot authenticate with a password. Snowflake's [strong-authentication rollout](https://docs.snowflake.com/en/user-guide/security-mfa-rollout) scheduled phase 3 for August to October 2026, with each account's enforcement date shown in its Strong Authentication Hub. Human password users require MFA; legacy service password users must migrate. The wizard's password option is not a safe unattended design. Microsoft Entra ID user SSO is a separate supported alternative, not a password for this service user.

Generate an encrypted key pair in a protected directory, and enter the passphrase when prompted rather than on the command line:

```bash
openssl genrsa 2048 | openssl pkcs8 -topk8 -v2 aes-256-cbc -inform PEM -out fabric_mirror_key.p8
openssl rsa -in fabric_mirror_key.p8 -pubout -out fabric_mirror_key.pub
```

Create the user and register the public key as a single line, without the `BEGIN` and `END` lines; never paste the private key. You need `OWNERSHIP` or `MODIFY PROGRAMMATIC AUTHENTICATION METHODS` on the user.

```sql
CREATE USER FABRIC_REPL TYPE = SERVICE
  DEFAULT_ROLE = FABRIC_MIRROR_ROLE
  DEFAULT_WAREHOUSE = ANALYTICS_WH;
GRANT ROLE FABRIC_MIRROR_ROLE TO USER FABRIC_REPL;
ALTER USER FABRIC_REPL SET RSA_PUBLIC_KEY = '<PUBLIC_KEY_BODY>';
```

Confirm that Snowflake holds the right key. The two outputs must match:

```sql
DESC USER FABRIC_REPL
  ->> SELECT SUBSTR((SELECT "value" FROM $1 WHERE "property" = 'RSA_PUBLIC_KEY_FP'), LEN('SHA256:') + 1) AS key;
```

```bash
openssl rsa -pubin -in fabric_mirror_key.pub -outform DER | openssl dgst -sha256 -binary | openssl enc -base64
```

- `DEFAULT_ROLE` does not grant the role; `GRANT ROLE` does. The connection must run as `FABRIC_MIRROR_ROLE`.
- Snowflake now recommends named key pairs (`ALTER USER … ADD KEY PAIR`), which add expiry and role restriction. Test one with Fabric before you standardise on it.
- A service user cannot use Snowsight. Test it from a key-pair client such as SnowSQL or the Snowflake CLI:

```sql
SELECT CURRENT_USER(), CURRENT_ROLE(), CURRENT_WAREHOUSE();
SELECT * FROM ANALYTICS_DB.TEST_SCHEMA.FABRIC_MIRROR_PROBE LIMIT 1;
```

That proves read access, not that Fabric can create streams or unload data. For **Microsoft Entra ID SSO** instead, the administrator configures the connector's [External OAuth integration and user mapping](https://docs.snowflake.com/en/user-guide/oauth-powerbi), then grants the mapped signed-in user's Snowflake role. A Snowsight SAML login alone is not that configuration, and the `TYPE = SERVICE` RSA example above is not the user-SSO recipe. [Mirroring supports both key pairs and Entra ID SSO, but not workspace identity](https://learn.microsoft.com/fabric/mirroring/snowflake-how-to-data-security#supported-authentication-methods); do not import other Snowflake connector experiences' identity options.

### Step 4: Check the warehouse and the unload policy

The mirror role needs only `USAGE` on the warehouse. Make sure the warehouse can resume and that its resource monitor will not suspend it. Microsoft recommends reusing the warehouse your applications use to write the source tables, because it is usually awake when changes arrive; a dedicated warehouse isolates the budget but usually costs more.

If inline unloads are blocked (see [Network](#network)), create a storage integration. Microsoft's tutorial gives the steps but not the SQL, so this sketch uses Snowflake's syntax for Azure storage. Copy the OneLake URL from the wizard's **Additional settings** page (Figure 22.3):

```sql
CREATE STORAGE INTEGRATION FABRIC_MIRROR_STAGING
  TYPE = EXTERNAL_STAGE
  STORAGE_PROVIDER = 'AZURE'
  ENABLED = TRUE
  AZURE_TENANT_ID = '<entra-tenant-id>'
  STORAGE_ALLOWED_LOCATIONS = ('<OneLake URL from the wizard>');

GRANT USAGE ON INTEGRATION FABRIC_MIRROR_STAGING TO ROLE FABRIC_MIRROR_ROLE;
DESC STORAGE INTEGRATION FABRIC_MIRROR_STAGING;
```

`DESC` returns a consent URL and the name of Snowflake's multi-tenant app. An Entra administrator consents to the app, and a workspace administrator gives its service principal access to the workspace; the wizard asks for owner or contributor permission. Test the integration before production.

The `USAGE` grant lets the mirror role reference the integration when staging is configured; Snowflake's [storage-integration procedure](https://docs.snowflake.com/en/user-guide/data-load-azure-config#step-3-create-an-external-stage) distinguishes that permission from access to the staged files. Use the staging URL's required OneLake `azure://` form from the [storage-integration reference](https://docs.snowflake.com/en/sql-reference/sql/create-storage-integration), not an arbitrary browser or DFS URL.

### Step 5: Create the mirrored database

1. In the workspace, select **Create** > **Mirrored Snowflake**, name the item and select **Create**.
2. Under **New connection**, select **Snowflake**, or an existing connection you are authorised to use.
3. Enter the account hostname without `https://`, in lower case, and the **Warehouse** name with its exact casing.
4. Select the gateway: **None**, or the VNet or on-premises data gateway you tested.
5. For **Key Pair**, enter the user name, upload the private-key file and enter its passphrase. Keep key material out of scripts, screenshots and repositories.
6. Select the database, clear **Mirror all data** and choose only the pilot tables. Leave views and Iceberg tables for later.
7. If inline unloads are blocked, open **Additional settings** > **Storage integration**, select **Refresh** and choose the integration.
8. Finish the wizard (**Connect** or **Create mirrored database**), then open **Monitor replication** (Figure 22.4) and check each table.

![Mirrored Snowflake wizard, Additional settings page, with three numbered steps for setting up a Snowflake storage integration and an empty Storage integration drop-down](../assets/setup/chapter-22/snowflake-storage-integration.png)

*Figure 22.3: Optional storage-integration settings; leave them empty to use the default SAS-based staging. Image: Microsoft, from [Tutorial: Configure Microsoft Fabric mirrored databases from Snowflake](https://learn.microsoft.com/fabric/mirroring/snowflake-tutorial), CC BY 4.0.*

![Confirmation screen with a paper-clip illustration, the message Mirrored Snowflake is running, and a Monitor replication button](../assets/setup/chapter-22/mirrored-snowflake-is-running.png)

*Figure 22.4: The confirmation after the mirror starts; it does not mean every table has finished its snapshot. Image: Microsoft, from [Tutorial: Configure Microsoft Fabric mirrored databases from Snowflake](https://learn.microsoft.com/fabric/mirroring/snowflake-tutorial), CC BY 4.0.*

### Step 6: Add Iceberg tables

Iceberg tables need the Snowflake setup and storage access. The table owner finds the storage location. The function needs `OWNERSHIP`, so do not give ownership to the mirror role to run it:

```sql
SELECT SYSTEM$GET_ICEBERG_TABLE_INFORMATION(
  'ANALYTICS_DB.SOURCE_SCHEMA.ICEBERG_ORDERS'
);
```

1. Record `metadataLocation`. The table folder must hold the metadata and the Parquet data. Do not copy metadata files elsewhere, because they contain absolute paths.
2. Have the storage administrator create a storage connection (see the table) and test its firewall, expiry and encryption-key access.
3. In the mirror configuration, select the Iceberg tables, select **Connect** and give the storage connection when prompted.
4. Keep all Iceberg tables in one mirrored database on one storage connection; use another mirrored database for tables stored elsewhere.

| Storage | Endpoint | Access needed |
| --- | --- | --- |
| ADLS Gen2 | `https://<account>.dfs.core.windows.net`, hierarchical namespace on | Entra identity with data read access and the user delegation key action, or a SAS with Read, List and Execute |
| Amazon S3 | Regional bucket HTTPS endpoint | IAM access key with `s3:GetObject`, `s3:GetBucketLocation` and `s3:ListBucket`, plus any SSE-KMS key requirements |
| Google Cloud Storage | Bucket endpoint | HMAC key with `storage.objects.get` and `storage.objects.list`; `storage.buckets.list` for the global endpoint |

Details: [ADLS](https://learn.microsoft.com/fabric/onelake/create-adls-shortcut#authorization), [Amazon S3](https://learn.microsoft.com/fabric/onelake/create-s3-shortcut#authorization) and [Google Cloud Storage](https://learn.microsoft.com/fabric/onelake/create-gcs-shortcut#authorization) shortcut authorisation. The GCS HMAC key is not the JSON key that BigQuery mirroring uses.

To read one Iceberg table without a mirrored database, create a lakehouse shortcut under **Tables** (or under the schema in a schema-enabled lakehouse) that targets the table folder containing `metadata` and `data` (Figure 22.5).

![OneLake shortcut browser with the DIM_Customers_TEST folder ticked; it contains data and metadata subfolders](../assets/setup/chapter-22/shortcut-target.png)

*Figure 22.5: Target the Iceberg table folder, not its data or metadata subfolder. Image: Microsoft, from [Use Iceberg tables with OneLake](https://learn.microsoft.com/fabric/onelake/onelake-iceberg-tables), CC BY 4.0.*

## Verify

In the SQL analytics endpoint, confirm the probe's first row arrived:

```sql
SELECT PROBE_ID, MARKER
FROM [TEST_SCHEMA].[FABRIC_MIRROR_PROBE];
```

Then, as the probe's owner, run each statement on its own, and wait for it to reach Fabric before the next:

```sql
INSERT INTO ANALYTICS_DB.TEST_SCHEMA.FABRIC_MIRROR_PROBE
VALUES (2, 'insert');
UPDATE ANALYTICS_DB.TEST_SCHEMA.FABRIC_MIRROR_PROBE
SET MARKER = 'updated' WHERE PROBE_ID = 2;
DELETE FROM ANALYTICS_DB.TEST_SCHEMA.FABRIC_MIRROR_PROBE
WHERE PROBE_ID = 2;
```

Row 2 should appear, change and disappear, while row 1 stays. Run all three at once and you may see nothing, because a stream returns only the net change.

- Record commit and arrival times. A quiet table can wait up to an hour for its next poll, so check table status before you restart anything.
- **Rows replicated** counts operations, not rows. For production tables, compare a stable key range, not two moving totals.
- If Spark shows a change that SQL does not, check the endpoint and permissions, then metadata sync. Use Explorer **Refresh**; `sys.dm_db_external_tables_log_status` is available only on endpoints using new metadata sync (V2). See [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md).

Inspect Fabric's streams without consuming them, and record `stale` and `stale_after`. Never run `CREATE OR REPLACE STREAM` or DML against them.

```sql
SHOW STREAMS IN SCHEMA ANALYTICS_DB.TEST_SCHEMA;
```

For Iceberg tables, read `_delta_log/latest_conversion_log.txt` (**View files** in a lakehouse, or a OneLake file client). Test changes on a disposable Iceberg table, no more than one commit every two minutes, checking the log after each.

After sign-off, deselect the probe and ask its owner to drop it. Deselecting deletes a table's data from OneLake, so never use it as a production reset without approval.

## Limits and data types

| Topic | Limit or behaviour |
| --- | --- |
| Objects | Managed tables, Iceberg tables, views and materialized views; not external, transient, temporary or dynamic tables. |
| Tables | 1,000 per mirrored database; **Mirror all data** takes the first 1,000 by schema, then table name. |
| Identifiers | Case-sensitive in the wizard and the REST API. |
| Schema changes | DDL reloads the table; some changes appear only after the next insert, update or delete. |
| Names and schemas | Kept, including spaces and special characters. Older mirrors flatten schemas (recreate to fix) and skip such columns (restart to fix). |
| Data types | No published mapping; test semi-structured, spatial and vector columns in each engine. |
| Security policies | Row-level and column-level security, including masking, is not replicated. |
| Iceberg conversion | Under 5,000 commits; one table's metadata per folder; no equality deletes; metadata changes wait for a data commit; no column renames. |
| Iceberg drop and recreate | Old metadata kept for `UNDROP` can break conversion. |
| Iceberg availability | Not in Qatar Central or Norway West, or with tenant or workspace Private Link enabled. |
| Snowflake-written Iceberg files | Some `INT64`, `double` and decimal (precision 10 or more) columns fail in Spark; see [Troubleshoot](#troubleshoot). |

[Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) lists the other Iceberg virtualisation limits.

## Operate

### Choose how to deliver view or dynamic-table results

Use the paid [Mirroring Views capability](https://learn.microsoft.com/fabric/mirroring/extended-capabilities-views) for a supported view or materialized view when the 12-hour refresh is enough. Select the objects under **Views** during creation or in the configuration dashboard of an existing mirror, and acknowledge the billing prompt. Fabric runs the view query and stores its result as a Delta table; this is not stream-based change capture. A [dynamic table is not a supported native mirroring source](https://learn.microsoft.com/fabric/mirroring/snowflake-limitations#supported-object-types). If the cadence or object coverage is not sufficient, materialise the approved result into a supported regular Snowflake table and mirror that table, or run a separately scheduled copy where the connector supports the object.

For a custom Open Mirroring publisher, check whether Snowflake can supply a reliable change set:

- [Streams on views](https://docs.snowflake.com/en/user-guide/streams-intro#label-streams-views) require an eligible query and change tracking on the view and its base tables. For example, `GROUP BY` and `DISTINCT` are not eligible. Snowflake streams cannot track materialized views, even though Fabric can mirror their results on the 12-hour schedule.
- [Streams on dynamic tables](https://docs.snowflake.com/en/user-guide/dynamic-tables/streams-on-dts) require incremental refresh and a standard delta stream created with `ON DYNAMIC TABLE`, not an append-only stream. If the mode is `AUTO`, check the resolved `refresh_mode` in `SHOW DYNAMIC TABLES`. Measure the dynamic table's own refresh delay separately from publishing delay. Reinitialisation can produce a large batch of delete/insert pairs with `METADATA$ISUPDATE = FALSE`; do not use that flag alone to decide what to delete.

Prove that the output has stable keys and use a stream dedicated to the publisher. Consume it into durable Snowflake staging in a committed transaction, retain the batch for replay until verified publication, and map the net changes by key to the landing-zone contract. Do not reset the offset to mark a batch processed. If the object cannot provide reliable changes or a stream loses its history, reconcile from a complete keyed snapshot. See [the notebook profile](../part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md#fabric-toolbox-notebooks) for recovery risks in the sample.

### Handover checklist

- Connection: service user, role, warehouse, authentication method, key owner and next rotation date.
- Route: direct or gateway, gateway owner and servicing schedule, storage integration.
- Scope: selected tables and views, future-grant rule, Iceberg storage connections.
- Source settings: change tracking, retention and stream `STALE_AFTER`.
- Budget: Snowflake credit baseline, resource monitors, Fabric extended-capability charges.
- Security: the Fabric permissions that replace Snowflake's policies.

### Schema changes and reloads

DDL reloads the table it touches, and a stop and restart reloads every table, as can a long Fabric capacity pause. A dbt job that drops and recreates tables every few minutes can keep large tables in a constant reload loop.

- Batch schema changes into maintenance windows, and watch **Monitor replication** for tables that keep returning to their initial copy.
- To rewrite most of a large table, a stop and restart can be faster than replicating billions of row changes, even though it reloads every table.

### Rotate the key

Use Snowflake's second key slot so the mirror keeps running:

```sql
ALTER USER FABRIC_REPL SET RSA_PUBLIC_KEY_2 = '<NEW_PUBLIC_KEY_BODY>';
-- Update the Fabric connection with the new private key and confirm replication, then:
ALTER USER FABRIC_REPL UNSET RSA_PUBLIC_KEY;
```

Update the connection under **Settings** > **Manage connections and gateways**. Keys set with `RSA_PUBLIC_KEY` do not expire, so put the rotation date in a calendar. Named key pairs rotate with `ALTER USER … ROTATE KEY PAIR`, which keeps the old key valid for 24 hours by default.

### Monitor replication and streams

Use **Monitor replication** and the guidance in [Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md). In Snowflake, watch stream staleness (`SHOW STREAMS`), query history and resource monitors.

### Snowflake cost

Fabric does not charge compute for replication, but Snowflake charges for the work it does (Figure 22.6):

- **Warehouse compute.** Queries that return data, such as reading a snapshot or a change batch, wake the warehouse. Snowflake bills per second, with a 60-second minimum each time a warehouse resumes.
- **Cloud services.** Metadata queries (checking streams, `SHOW`, `DESCRIBE`) do not use the warehouse but do use cloud services. Snowflake bills cloud services only above 10% of that day's warehouse usage, so constant polling against a quiet warehouse is what crosses the line.
- **Reloads.** A reload re-reads and rewrites the whole table. Microsoft's example is a 226-million-row table (about 26.5 GB) that takes significant compute time.

![Snowflake bar chart of daily credits for one warehouse over four weeks: after mirroring starts, cloud-services bars of up to 4.5 credits dwarf tiny compute bars](../assets/setup/chapter-22/walkthrough-snowflake-credit-components.png)

*Figure 22.6: Microsoft's example: after mirroring starts, cloud-services credits (yellow) far exceed warehouse compute (blue). Image: Microsoft, from [Mirroring Snowflake in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/snowflake), CC BY 4.0.*

To estimate, run the pilot for a week with representative tables and measure daily credits with the queries below. Each table's initial copy shows roughly what a reload of it costs. Then:

> Monthly credits ≈ 30 × steady daily credits + (reloads per month × credits per reload)

Multiply by your price per credit. The queries need a role that can read `SNOWFLAKE.ACCOUNT_USAGE`, whose views lag by up to a few hours.

```sql
-- Queries and cloud-services credits for the mirror user, per day
SELECT DATE_TRUNC('day', start_time) AS usage_day,
       COUNT(*) AS queries,
       SUM(credits_used_cloud_services) AS cloud_services_credits
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE user_name = 'FABRIC_REPL'
  AND start_time >= DATEADD(day, -7, CURRENT_TIMESTAMP())
GROUP BY 1
ORDER BY 1;

-- Warehouse credits per day for the mirror's warehouse
SELECT DATE_TRUNC('day', start_time) AS usage_day, SUM(credits_used_compute) AS compute_credits
FROM SNOWFLAKE.ACCOUNT_USAGE.WAREHOUSE_METERING_HISTORY
WHERE warehouse_name = 'ANALYTICS_WH' AND start_time >= DATEADD(day, -7, CURRENT_TIMESTAMP())
GROUP BY 1 ORDER BY 1;

-- Cloud services billed after the daily 10% adjustment (whole account)
SELECT usage_date, credits_used_cloud_services, credits_adjustment_cloud_services,
       credits_used_cloud_services + credits_adjustment_cloud_services AS billed_cloud_services
FROM SNOWFLAKE.ACCOUNT_USAGE.METERING_DAILY_HISTORY
WHERE usage_date >= DATEADD(month, -1, CURRENT_TIMESTAMP())
  AND credits_used_cloud_services > 0
ORDER BY 4 DESC;
```

### Fabric cost

- On provisioned capacities (F2 or higher), core replication compute is free and mirrored storage is free up to your capacity's allowance; see [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md).
- View mirroring and Delta change data feed are billed extended capabilities ([extended-capability billing](https://learn.microsoft.com/fabric/mirroring/extended-capabilities-billing)). Approve them before you enable them.
- A VNet data gateway uses 4 capacity units per running member ([VNet data gateway capacity consumption](https://learn.microsoft.com/data-integration/vnet/data-gateway-business-model)). Mirroring polls all the time, so budget for the gateway running all day.
- Iceberg shortcuts avoid a OneLake copy but add storage requests and egress at the provider.

### Security in Fabric

Snowflake's row-level and column-level policies do not travel with the data, and the mirror holds whatever the service user can read. Rebuild the controls you need in Fabric ([Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md); [Secure data in mirrored Snowflake](https://learn.microsoft.com/fabric/mirroring/snowflake-how-to-data-security)).

Microsoft announced Snowflake security roles replication in preview at FabCon Europe 2026, intended to bring Snowflake role hierarchies, role assignments and grants into OneLake security (**Manage OneLake security**). This announcement is not a setup or support contract. Before you rely on it, confirm which identities and grants it maps, how often it syncs, how revocations flow, what it costs, and whether your row access and masking policies are covered. Until then, manage Fabric access yourself.

## Troubleshoot

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| `SQL compilation error: Cannot unload to an inlined external location. Please create a stage first and unload to the stage instead.` | Inline unloads are blocked and no working storage integration is set; gateway routes have no fallback. | Create and select a storage integration (Step 4). |
| Error about the storage integration | Wrong OneLake URL, consent, workspace access or selected integration | Check each against the wizard's **Additional settings** page. |
| A username-and-password connection stops signing in | Snowflake's strong-authentication enforcement blocks single-factor passwords | Switch to a key-pair service user or Microsoft Entra ID SSO (Step 3). |
| Key-pair sign-in fails | Wrong key, user or passphrase, or a key split across lines | Compare `RSA_PUBLIC_KEY_FP` with the local fingerprint; set the key on one line. |
| Tables missing, or the connection fails without a clear error | Identifier casing differs from Snowflake | Enter names exactly as Snowflake shows them. |
| Fabric cannot create a stream | Change tracking is off and the role does not own the table, or no `CREATE STREAM` | The owner enables change tracking; grant `CREATE STREAM` on the schema. |
| A new table from **Mirror all data** fails | No `SELECT` grant or change tracking on it | Add a future grant; enable change tracking when tables are created. |
| Stream is stale | Retained history no longer covers the stream's offset | Check `STALE_AFTER`; let Fabric reload the table; do not drop its stream. |
| High credits, or tables keep returning to their initial copy | Reload loop from DDL or dbt, or too many tables | Match query history to DDL; schedule schema changes; narrow the selection. |
| Mirror pauses after inbound public access is blocked | Snowflake mirroring does not support tenant or workspace inbound restrictions | Use a workspace without inbound deny. |
| Iceberg table stale or unavailable | Storage access or format conversion failed | Test the storage connection; read `latest_conversion_log.txt`. |
| Snowflake-written Iceberg table fails in Spark or lakehouse preview with a Parquet type mismatch | Numeric type width in the files | In Spark, `spark.conf.set("spark.sql.parquet.enableVectorizedReader","false")`; in preview, switch to the SQL analytics endpoint and back. |
| **Last refresh** does not move on a quiet table | Backoff of up to an hour | Make a test change and wait. |

## Further reading

- [Mirroring Snowflake in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/snowflake)
- [Tutorial: Configure Microsoft Fabric mirrored databases from Snowflake](https://learn.microsoft.com/fabric/mirroring/snowflake-tutorial)
- [Limitations in Microsoft Fabric mirrored databases from Snowflake](https://learn.microsoft.com/fabric/mirroring/snowflake-limitations)
- [Snowflake mirroring FAQ](https://learn.microsoft.com/fabric/mirroring/snowflake-mirroring-faq)
- [Use Iceberg tables with OneLake](https://learn.microsoft.com/fabric/onelake/onelake-iceberg-tables)
- [Snowflake: Key-pair authentication and key-pair rotation](https://docs.snowflake.com/en/user-guide/key-pair-auth)
- [Snowflake: Planning for the deprecation of single-factor password sign-ins](https://docs.snowflake.com/en/user-guide/security-mfa-rollout)
- [Snowflake: Understanding compute cost](https://docs.snowflake.com/en/user-guide/cost-understanding-compute)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 21: Fabric HorizonDB](21%20-%20Fabric%20HorizonDB.md) | **Next:** [Chapter 23: Google BigQuery](23%20-%20Google%20BigQuery.md)
