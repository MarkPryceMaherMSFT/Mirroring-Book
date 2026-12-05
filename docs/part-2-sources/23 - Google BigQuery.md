# Chapter 23: Google BigQuery

> **Part 2: Source Guides**
>
> **Purpose:** Set up Google BigQuery mirroring with the change history, keys, staging bucket and permissions it needs, and keep the Google Cloud bill predictable.

**Part index:** [Chapters in Part 2](readme.md)

Google BigQuery is Google Cloud's serverless data warehouse. Fabric Mirroring keeps selected BigQuery tables current in OneLake as Delta tables, without pipelines. The reads run in BigQuery and can incur Google Cloud charges even if your Fabric capacity does not bill core replication. For Iceberg tables in Google's lakehouse, use [Google Lakehouse Runtime Catalog](29%20-%20Google%20Lakehouse%20Runtime%20Catalog.md) instead; for custom extraction through Open Mirroring, see FabricBQSync in [Open-Source Project Profiles](../part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md).

## At a glance

| Item | Detail |
| --- | --- |
| Status | [GA](https://learn.microsoft.com/fabric/mirroring/google-bigquery) (since August 2026) |
| Mirroring type | Database mirroring |
| How data moves | Pull: Fabric exports a snapshot through a Cloud Storage staging bucket, then polls BigQuery's `CHANGES` function |
| Gateway | Not needed for direct access; an on-premises data gateway (build 3000.286.6 or later) or VNet data gateway is optional |
| Publishing identity | Not applicable: Fabric reads with a Google service account and its JSON key |
| Key limits | Regular tables only; tables without a primary key are insert-only; changes are readable only within the time travel window (seven days by default) |
| Last verified | 5 December 2026 |

## How it works

Mirroring a table has two phases:

1. **Snapshot.** Fabric exports the table to a Cloud Storage staging bucket in your project, then copies the files into OneLake.
2. **Changes.** Fabric polls `CHANGES`, a GoogleSQL table function that returns the rows inserted, updated or deleted in a table during a time range. It needs change history turned on (`enable_change_history = TRUE`), covers at most one day per call, and can look back only as far as the table's time travel window. History before enablement can be incomplete, and results use the table's current schema, not its historical schema. Fabric picks the windows and applies the rows by primary key.

![BigQuery tables with change history feed an initial export to a Cloud Storage staging bucket and CHANGES polling; the mirroring reader writes files to the OneLake landing zone and the replicator applies them to Delta tables](../assets/diagrams/chapter-16/diagram-01.png)

*Figure 23.1: The initial export and CHANGES polling paths for BigQuery.*

The [Fabric tutorial](https://learn.microsoft.com/fabric/mirroring/google-bigquery-tutorial#monitor-fabric-mirroring) says to allow about 15 minutes after the snapshot before change reads. It attributes this to a Google delay, but the [current `CHANGES` reference](https://docs.cloud.google.com/bigquery/docs/reference/standard-sql/time-series-functions#changes) no longer states a fixed ten-minute minimum. Use Fabric's initial-wait guidance rather than treating that attribution as a GoogleSQL constraint. [Backoff is per table](https://learn.microsoft.com/fabric/mirroring/google-bigquery-faq): no new data or a transient error can increase polling intervals up to an hour, and polling speeds up when new data appears.

Without a primary key, Fabric cannot apply updates or deletes, so the table is insert-only: any update or delete makes Fabric copy the whole table again (a reseed). Repeated reseeds put the table into backoff for a while.

## Before you start

| Owner | Responsibility |
| --- | --- |
| Fabric administrator | A workspace on a Fabric capacity (not **My workspace**), the network route and access in Fabric |
| Google Cloud administrator | Billing, APIs, service account and key, IAM roles, staging bucket, cost alerts |
| BigQuery data owner | Approves tables and keys, turns on change history, knows how applications write |

### Check tables, keys and change history

Run this in the BigQuery console for each dataset you plan to mirror. It reads metadata only.

```sql
-- GoogleSQL: run in BigQuery
SELECT t.table_name, t.table_type,
       o.option_value AS change_history,
       c.constraint_name AS primary_key
FROM `<PROJECT_ID>.<DATASET_ID>.INFORMATION_SCHEMA.TABLES` AS t
LEFT JOIN `<PROJECT_ID>.<DATASET_ID>.INFORMATION_SCHEMA.TABLE_OPTIONS` AS o
  ON o.table_name = t.table_name AND o.option_name = 'enable_change_history'
LEFT JOIN `<PROJECT_ID>.<DATASET_ID>.INFORMATION_SCHEMA.TABLE_CONSTRAINTS` AS c
  ON c.table_name = t.table_name AND c.constraint_type = 'PRIMARY KEY'
ORDER BY t.table_name;
```

- `table_type` must be `BASE TABLE`; views, materialized views and external tables cannot be mirrored.
- An empty or `false` `change_history` means change history is off. Read the next section before you turn it on.
- An empty `primary_key` means insert-only. If the table gets updates or deletes, declare a key in [Step 5](#step-5-prepare-the-source-tables).

### What turning on change history changes

Change history affects every writer, not just Fabric. Agree these points with the application owner, and test the application's writes on a copy of the table first:

- **DML on recently streamed rows fails.** DML statements, such as `UPDATE`, `DELETE` and `MERGE`, over recently streamed data fail once change history is on. Applications that stream rows and correct them soon afterwards will break.
- **Multi-statement transactions block reads.** `CHANGES` cannot read a window in which one was committed to the table.
- **BigQuery CDC tables are excluded.** `CHANGES` does not work on tables with BigQuery change data capture turned on.
- **Partition expiration is not captured.** Do not rely on expiration to remove mirrored rows. BigQuery does capture explicit partition deletes.
- **Fine-grained DML can add delete events.** Google documents extra delete events from `CHANGES` for `TRUNCATE TABLE`, `WRITE_TRUNCATE`, or some whole-partition deletes when fine-grained DML is enabled. Check the mirrored result on a pilot before relying on those operations.
- **Some streams have inconsistent timestamps.** This affects the Storage Write API's pending and buffered streams, not the default and committed streams.
- **Clones and snapshots start fresh.** They do not carry the source table's change history.
- **It adds a small cost** for change metadata, more for tables with many changes or large deletes.

### Check the time travel window

Find each dataset's time travel window (the `max_time_travel_hours` option; seven days by default, and it can be lower). Your longest outage plus catch-up must fit inside it.

## Network

| Question | Answer |
| --- | --- |
| Gateway needed? | No, if Fabric can reach Google's public APIs directly |
| On-premises data gateway? | Optional; standard mode, build 3000.286.6 or later |
| VNet data gateway? | Optional |
| Fabric tenant Private Link with Block Public Internet Access | Not supported: BigQuery mirrors pause and cannot start |
| Workspace inbound protection (deny public access) | Not supported |
| Workspace outbound access protection | Supported: add a data connection rule for the BigQuery connection |

Direct access calls Google's BigQuery, Cloud Storage and IAM APIs with the service-account key, so check that VPC Service Controls and organisation policies allow these calls. Use a gateway when policy requires traffic to leave from a network you control; it does not change the key, staging or permission requirements. See [Appendix B: Data Gateway Reference](../appendix/gateway-reference.md).

## Set up

### Step 1: Prepare the project and APIs

Select the project in the Google Cloud console and confirm that billing is active. Microsoft publishes no required-API list; these six cover the permissions in Step 3.

| API | Used for |
| --- | --- |
| BigQuery, BigQuery Storage | Reading tables and change history |
| Cloud Storage | The staging bucket |
| IAM, IAM Service Account Credentials | Signing export URLs |
| Cloud Resource Manager | Finding the project |

An administrator with `serviceusage.services.enable` can check and enable them:

```bash
gcloud services list --enabled --project=<PROJECT_ID>
gcloud services enable bigquery.googleapis.com bigquerystorage.googleapis.com \
  storage.googleapis.com iam.googleapis.com iamcredentials.googleapis.com \
  cloudresourcemanager.googleapis.com --project=<PROJECT_ID>
```

### Step 2: Create the service account and key

1. In **IAM & Admin › Service Accounts**, create a dedicated account such as `fabric-mirror`. Do not make it a project Owner.
2. Select **Keys › Add key › Create new key › JSON**. The file downloads once; Google cannot show it again.
3. Keep the key in your secret store, never in source control, screenshots or support tickets.

BigQuery mirroring supports service-account keys only, with no single sign-on (SSO). If your organisation policy blocks keys, agree an exception first.

### Step 3: Grant permissions

Put these permissions in a custom role for the service account. Grant all of them, even for a small pilot: tables over 10 GB need the export, read-session and signing permissions.

| Purpose | Permissions |
| --- | --- |
| Find projects and datasets; create temporary datasets | `resourcemanager.projects.get`, `bigquery.datasets.get`, `bigquery.datasets.create` |
| Table metadata and working tables | `bigquery.tables.list`, `bigquery.tables.get`, `bigquery.tables.create`, `bigquery.tables.updateData` |
| Routine discovery | `bigquery.routines.get`, `bigquery.routines.list` |
| Read data and change history | `bigquery.tables.getData` |
| Jobs | `bigquery.jobs.create`, `bigquery.jobs.get`, `bigquery.jobs.list` |
| Read sessions | `bigquery.readsessions.create`, `bigquery.readsessions.getData` |
| Export | `bigquery.tables.export` |
| Bucket discovery | `storage.buckets.list`, `storage.buckets.get` |
| Staging objects | `storage.objects.create`, `storage.objects.list`, `storage.objects.delete` |
| Signed export URLs | `iam.serviceAccounts.signBlob` |
| Optional: Fabric turns on change history | `bigquery.tables.update` |
| Optional: Fabric creates the bucket | `storage.buckets.create` |

- Grant project, dataset-creation and job permissions at project level. Scope object permissions to the bucket, and `signBlob` to this service account.
- Skip the optional permissions if the data owner turns on change history and you create the bucket.
- BigQuery Admin and Storage Admin grant far more than mirroring needs and do not provide [`iam.serviceAccounts.signBlob`](https://docs.cloud.google.com/iam/docs/service-account-permissions#token-creator-role). Check the signing permission separately.
- Tables that have ever had row-level access policies also need `bigquery.rowAccessPolicies.overrideTimeTravelRestrictions`. Column-level security hides history for columns the account cannot read.

### Step 4: Create the staging bucket

1. In **Cloud Storage › Buckets**, create a bucket named exactly `<project_id_in_lowercase>_fabric_staging_bucket`. Fabric finds it by this name.
2. Put it in the dataset's location, regional or multi-region.
3. Keep it private; its objects are copies of source data.
4. Make sure lifecycle rules and retention locks let Fabric create, list and delete objects.

Alternatively, grant `storage.buckets.create` and let Fabric create it. The [FAQ](https://learn.microsoft.com/fabric/mirroring/google-bigquery-faq) describes direct reads without staging, but the [setup guide](https://learn.microsoft.com/fabric/mirroring/google-bigquery-tutorial#google-cloud-storage-bucket-for-staging-required) explicitly requires this bucket. Follow the required-bucket recipe and budget for it. If the name is taken, or a project has datasets in several locations, ask Microsoft for a supported design.

### Step 5: Prepare the source tables

> **Warning:** Read [What turning on change history changes](#what-turning-on-change-history-changes) before you run the next statement. Once change history is on, DML on recently streamed rows fails.

As the data owner, in the dataset's location:

```sql
-- GoogleSQL: turn on change history
ALTER TABLE `<PROJECT_ID>.<DATASET_ID>.<TABLE_NAME>`
SET OPTIONS (enable_change_history = TRUE);
```

For a table that gets updates or deletes but has no key, test the proposed key first. This scan is billed:

```sql
-- GoogleSQL: key values that are NULL or duplicated
SELECT <KEY_COLUMN>, COUNT(*) AS row_count
FROM `<PROJECT_ID>.<DATASET_ID>.<TABLE_NAME>`
GROUP BY <KEY_COLUMN>
HAVING <KEY_COLUMN> IS NULL OR COUNT(*) > 1;
```

If it returns nothing, and the application owner confirms that every key value will stay unique and non-NULL, declare it:

```sql
-- GoogleSQL: declare an unenforced primary key
ALTER TABLE `<PROJECT_ID>.<DATASET_ID>.<TABLE_NAME>`
ADD PRIMARY KEY (<KEY_COLUMN>) NOT ENFORCED;
```

[BigQuery does not enforce the key](https://docs.cloud.google.com/bigquery/docs/primary-foreign-keys), including its non-NULL requirement, so a wrong one gives wrong results in queries and in the mirror. For a composite key, check the whole combination and every column for NULLs. Keep validating the writer's key contract after setup, not just this one scan. Then rerun the pre-check query.

### Step 6: Create the mirrored database

1. In the workspace, open **Create**, select **Mirrored Google BigQuery**, name the item and select **Create**.
2. Under **New connection**, select **BigQuery**. Enter the **Service Account Email**, paste the **Service Account JSON key file contents**, and select a gateway if you use one.
3. Select the project and dataset, checking that it is the right one.
4. On **Configure mirroring**, turn off **Mirror all data** and select your pilot tables. **Mirror all data** also mirrors tables created later.
5. Select **Mirror database**, then open **Monitor replication**. A time in **Last completed** means that a table's initial copy has finished.

### Step 7: Create a probe table

As the data owner, create a new table in the dataset selected in Step 6 (use a test dataset for the pilot), and add it to that mirror. A probe in another dataset would need a separate mirror. Do not use `CREATE OR REPLACE`:

```sql
-- GoogleSQL: probe table with a key and change history
CREATE TABLE `<PROJECT_ID>.<DATASET_ID>.fabric_mirror_probe` (
  probe_id INT64 NOT NULL,
  marker STRING,
  PRIMARY KEY (probe_id) NOT ENFORCED
)
OPTIONS (enable_change_history = TRUE);

INSERT INTO `<PROJECT_ID>.<DATASET_ID>.fabric_mirror_probe`
VALUES (1, 'snapshot');
```

Microsoft publishes no type mapping, so create a second probe table with a column of each type you use, such as `NUMERIC`, `BIGNUMERIC`, `DATETIME`, `TIMESTAMP`, `JSON`, `ARRAY`, `STRUCT` and `GEOGRAPHY`.

## Verify

| Stage | What to expect |
| --- | --- |
| Initial copy | Row 1 appears; **Last completed** shows a time |
| First changes | About 15 minutes after the snapshot finishes |
| Quiet table | Up to an hour between polls, because of backoff |

Run each change as a separate statement in the selected dataset's project, not inside a multi-statement transaction, and wait for the result before the next.

| Change | Run in BigQuery | Expect in Fabric |
| --- | --- | --- |
| Insert | `INSERT INTO <DATASET_ID>.fabric_mirror_probe VALUES (2, 'insert');` | Row 2 appears |
| Update | `UPDATE <DATASET_ID>.fabric_mirror_probe SET marker = 'updated' WHERE probe_id = 2;` | Row 2 shows `updated` |
| Delete | `DELETE FROM <DATASET_ID>.fabric_mirror_probe WHERE probe_id = 2;` | Row 2 disappears; row 1 remains |

Check the target in the SQL analytics endpoint, using the schema name shown in its explorer:

```sql
-- T-SQL: run in the mirrored database's SQL analytics endpoint
SELECT probe_id, marker
FROM [<schema>].[fabric_mirror_probe]
ORDER BY probe_id;
```

- **Rows replicated** counts operations, not rows. Compare `COUNT(*)` on both sides instead, for a stable key range on busy tables.
- If the change is in OneLake but not in SQL, check metadata sync. On an endpoint using new metadata sync (V2), run `SELECT * FROM sys.dm_db_external_tables_log_status;`. Explorer **Refresh** works with either version; see [The Anatomy of a Mirrored Database](../part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md).
- After sign-off, deselect the probe tables, which deletes their OneLake copies, and drop them.

### Read change history yourself

If a change is late, query change history as the mirroring service account, in the same project and location. This query is billed.

```sql
-- GoogleSQL: what CHANGES returns for a known change
SELECT _CHANGE_TYPE, _CHANGE_TIMESTAMP, _CHANGE_IS_FOR_UPDATE
FROM CHANGES(
  TABLE `<PROJECT_ID>.<DATASET_ID>.<TABLE_NAME>`,
  TIMESTAMP '<START_UTC>',
  TIMESTAMP '<END_UTC>'
)
ORDER BY _CHANGE_TIMESTAMP;
```

Use UTC times after change history was turned on, at most a day apart and inside the time travel window; the end is exclusive and cannot be in the future. An update generates a `DELETE` for the old row (`_CHANGE_IS_FOR_UPDATE = TRUE`) and an `UPDATE` for the new row. If the change appears here but not in OneLake, check the mirror's status and polling window before restarting it.

## Limits and data types

| Area | Limit |
| --- | --- |
| Tables | Up to 1,000 per mirrored database; regular tables only |
| Keys | With a key: inserts, updates and deletes. Without: insert-only, and other changes reseed the table |
| Change history | Must be on; readable only within the time travel window; a longer outage means a reseed |
| Source rules | See [What turning on change history changes](#what-turning-on-change-history-changes) |
| Large changes | If most of a large table changes, stopping and restarting the mirror is quicker than replaying the changes |
| Data types | No published mapping; test each type you use |

## Operate

### Handover checklist

- Mirrored database and connection IDs; project, dataset, location, bucket and tables.
- Custom roles and grants, saved in your change record.
- Gateway and version, if you use one.
- Key ID, expiry and rotation owner, but never the key itself.
- Time travel window, and the longest outage it allows.

### Day-to-day operations

- **New tables.** With **Mirror all data**, new tables join automatically, so give them keys and change history first.
- **Schema changes.** Microsoft lists no schema-change rules for BigQuery mirroring; test column changes on the probe table first.
- **Key rotation.** Create a new key, update the connection, confirm that replication continues, then delete the old key.
- **Stop and start.** Starting again copies every table in full, so never use it as a refresh button.
- **Outages.** If an outage plus catch-up exceeds the time travel window, plan a reseed.
- **Monitoring and access.** Alert on table errors, change lag, bucket growth and billing; see [Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md). Row and column security is not copied, so recreate it before you share data; see [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md).

### Cost on the Google side

On provisioned Fabric capacity, core replication compute and ingress are free, and eligible storage is included up to the capacity's allowance; see [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md). Google bills for:

- **Initial export:** compute to export each table, and staging storage.
- **`CHANGES` polling:** compute, because each call processes all data written to the table in its window.
- **Change history:** storage and compute for change metadata.
- **Staging bucket:** Cloud Storage objects and API operations.
- **Egress:** data leaving Google Cloud, depending on locations and your billing agreement.
- **Reseeds:** a full export whenever a keyless table reseeds or you stop and start the mirror.

With on-demand pricing you pay for bytes processed; with capacity pricing (BigQuery editions) the same jobs use slots from your reservation. Set BigQuery budgets and alerts before you mirror large tables. To see what the mirror costs, total the jobs run by its service account:

```sql
-- GoogleSQL: jobs run by the mirroring service account in the last 24 hours
SELECT job_type, COUNT(*) AS jobs,
       SUM(total_bytes_processed) AS bytes_processed,
       SUM(total_slot_ms) AS slot_ms
FROM `region-<location>`.INFORMATION_SCHEMA.JOBS_BY_PROJECT
WHERE user_email = '<SERVICE_ACCOUNT_EMAIL>'
  AND creation_time > TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 1 DAY)
GROUP BY job_type;
```

Fabric cannot map these jobs to individual tables, so treat the total as the cost of the whole mirror.

## Troubleshoot

Most failures come from a missing permission, a misplaced staging bucket or change history that has aged out. Before you change anything, capture the table error, mirrored database ID, UTC time and BigQuery job error.

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| Authentication fails | Key revoked or deleted, or the wrong service account email | Create a new key and update the connection |
| Permission denied, or only large tables fail | A Step 3 permission is missing, often export, read-session or `signBlob` | Grant the full permission set |
| Initial copy fails | Bucket missing, misnamed or in another location, or object permissions missing | Fix the bucket; grant the staging object permissions |
| No changes after the snapshot | The 15-minute wait, backoff, or change history is off | Wait; check `enable_change_history`; [read change history yourself](#read-change-history-yourself) |
| Table keeps reseeding | A table without a key gets updates or deletes | Declare a validated primary key, or accept insert-only |
| Changes stop after an outage | The gap passed the time travel window | Reseed; keep outages shorter than the window |
| `CHANGES` fails for some windows | A multi-statement transaction was committed, or BigQuery CDC is on | Change the write pattern; do not mirror CDC tables |
| Application `UPDATE` or `DELETE` fails after change history is turned on | DML over recently streamed rows fails on these tables | Stop the affected mirror and agree the application fix; turn change history off only with the owner's approval. Restoring mirroring needs a new snapshot |
| Expired partitions still in Fabric | Partition expiration is not captured | Remove old data with DML or by deleting partitions, not by expiration |
| High BigQuery bill | Large `CHANGES` scans, reseeds, stop and start, staging or egress | Run the jobs query; fix keyless tables; set budgets |
| Data type error | A value cannot be mapped | Capture the type and error; test it in a probe table; mirror a compatible physical table instead |

## Further reading

- [Google BigQuery mirroring overview](https://learn.microsoft.com/fabric/mirroring/google-bigquery)
- [Tutorial: Set up mirroring for Google BigQuery](https://learn.microsoft.com/fabric/mirroring/google-bigquery-tutorial)
- [Limitations of Google BigQuery mirroring](https://learn.microsoft.com/fabric/mirroring/google-bigquery-limitations)
- [The cost of mirroring for Google BigQuery](https://learn.microsoft.com/fabric/mirroring/google-bigquery-cost)
- [Google BigQuery mirroring FAQ](https://learn.microsoft.com/fabric/mirroring/google-bigquery-faq)
- [Google BigQuery mirroring security](https://learn.microsoft.com/fabric/mirroring/google-bigquery-security)
- [BigQuery: Work with change history](https://docs.cloud.google.com/bigquery/docs/change-history)
- [BigQuery: the CHANGES function](https://docs.cloud.google.com/bigquery/docs/reference/standard-sql/time-series-functions#changes)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 22: Snowflake](22%20-%20Snowflake.md) | **Next:** [Chapter 24: Azure Cosmos DB and Cosmos DB in Fabric](24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md)
