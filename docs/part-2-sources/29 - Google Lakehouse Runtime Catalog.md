# Chapter 29: Google Lakehouse Runtime Catalog

> **Part 2: Source Guides**
>
> **Purpose:** Set up, verify and run a mirrored Google Lakehouse runtime catalog: identity federation, storage grants per credential mode, connection values and common fixes.

**Part index:** [Chapters in Part 2](readme.md)

The Google Lakehouse runtime catalog serves Apache Iceberg tables in Google Cloud Storage (GCS) through an Iceberg REST endpoint. A mirrored Google Lakehouse runtime catalog lets Fabric query those tables in place. Fabric mirrors the catalog and creates OneLake shortcuts; no data is copied. [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) explains how metadata mirroring works.

## At a glance

| Item | Detail |
| --- | --- |
| Status | GA announced (November 2026); setup guides still labelled Preview |
| Mirroring type | Metadata mirroring (catalog federation) |
| How data moves | No copy: Fabric mirrors the catalog and creates shortcuts to the Iceberg files in GCS |
| Gateway | Not supported: the catalog endpoint and GCS locations must be publicly reachable |
| Publishing identity | Not applicable; Fabric signs in as a Microsoft Entra user that Google trusts by object ID |
| Key limits | 500 tables per item; Iceberg V2 with Parquet files; each `metadata.json` up to 1 MB |
| Last verified | 27 November 2026 |

## How it works

Fabric signs in as the Microsoft Entra identity that created the connection. Google Cloud Workload Identity Federation trusts that identity's token through an OpenID Connect (OIDC) provider and maps its object ID to a Google subject. Two Google roles on that subject let Fabric read the catalog. No service-account key is involved.

File access depends on the catalog's credential mode. In credential vending mode, the catalog's own service account reads the buckets. In end-user credentials mode, the federated identity needs bucket access itself.

![The runtime catalog syncs to the mirrored Google catalog and SQL analytics endpoint; GCS reads of Iceberg V2 Parquet files pass through OneLake virtualisation to lakehouse shortcuts](../assets/diagrams/chapter-30/diagram-01.png)

*Figure 29.1: Google Lakehouse runtime catalog mirroring architecture.*

### Catalog mirroring or BigQuery mirroring?

| Question | Lakehouse runtime catalog | Google BigQuery |
| --- | --- | --- |
| Mirroring type | Metadata mirroring | Database mirroring |
| Data after setup | Iceberg tables stay in GCS | Delta tables replicated into OneLake |
| Change mechanism | Catalog and file reads | Export, then change history |
| Authentication | Workload Identity Federation | Service-account credential |
| Role of GCS | Holds the tables | Export staging |

For BigQuery, use [Google BigQuery](23%20-%20Google%20BigQuery.md). Its JSON key, change-history and staging-bucket steps do not apply here, and nor do the HMAC key steps of an ordinary GCS shortcut.

## Before you start

### Go/no-go checks

- **Tables:** Iceberg V2 with Parquet files, each `metadata.json` 1 MB or smaller, and no views. Upgrade V1 tables first.
- **Network:** the catalog endpoint and every GCS location are reachable over the public internet.
- **Google IAM:** someone can create a workload identity pool and provider and grant IAM roles.
- **Connection owner:** a named Microsoft Entra user creates the connection. Service principal and workspace identity sign-in are not documented for this connector.
- **Fabric region:** OneLake cannot virtualise Iceberg tables in Qatar Central or Norway West, or with Private Link on the tenant or workspace.
- **Scale:** fewer than 500 tables, including tables that automatic sync adds later.

### Owners

- **Google project or catalog owner:** enables billing and the BigLake API, picks tables and reports the credential mode.
- **Google IAM admin:** creates the pool and provider, binds identities and grants roles.
- **Storage owner:** grants bucket access for the credential mode.
- **Connection owner:** creates the connection; their Entra object ID becomes the Google subject.
- **Fabric and workspace admins:** turn on **Enable new mirrored catalog items (Preview)**. Provide an F SKU or trial workspace, Contributor or higher, and outbound rules.

### Pre-check the tables

Each pilot table's newest `metadata.json` must be 1 MB or smaller and show format version 2:

```bash
gcloud storage ls -l "gs://your-bucket/path/to/table/metadata/*.metadata.json"
gcloud storage cat "gs://your-bucket/path/to/table/metadata/NEWEST.metadata.json" \
  | grep -o '"format-version" *: *[0-9]'
```

## Network

- Use the global endpoint, `https://biglake.googleapis.com/iceberg/v1/restcatalog`. Microsoft does not document Google's regional endpoints for this connector.
- Make the endpoint and every GCS location reachable from the internet, with bucket authentication on. Source firewall rules, private-only paths and data gateways are not supported.
- With workspace outbound access protection (OAP, Preview), allow the Google Lakehouse runtime connection type in the data connection rules. Endpoint exceptions are not supported, and GCS needs no rule of its own.

## Set up

### Step 1: Create the workload identity pool and provider

In the Google Cloud console, select the project that will own the pool and open **IAM & Admin** › **Workload Identity Federation** › **Create Pool**. Create an enabled, global pool, then add an enabled **OpenID Connect (OIDC)** provider:

| Setting | Value |
| --- | --- |
| Issuer URL | `https://sts.windows.net/{TENANT_ID}/`, including the trailing slash |
| Allowed audience | `https://analysis.windows.net/powerbi/connector/MirroredGoogleLakehouseRuntimeCatalog` |
| Attribute mapping | `google.subject = assertion.oid` |

The issuer and audience must match the Entra token exactly. Record the Pool ID, Provider ID, project ID and numeric project number; the ID and number are not interchangeable.

### Step 2: Bind the Entra identity and grant catalog roles

Bind each approved identity by its object ID, not an application client ID:

```text
principal://iam.googleapis.com/projects/PROJECT_NUMBER/locations/global/workloadIdentityPools/POOL_ID/subject/ENTRA_OID
```

Grant it **BigLake Viewer** (`roles/biglake.viewer`) on the catalog project and **Service Usage Consumer** (`roles/serviceusage.serviceUsageConsumer`) on the project billed for requests, at the narrowest workable scope. These projects can differ from the pool project. Avoid the pool-wide `principalSet://…/*`, which covers every identity federated through the pool, including other providers' identities. Bind a second named owner as a backup.

Steps 1 and 2 as a one-time script. Review any existing pool and provider rather than rerunning creation; the script stops on a failed command:

```bash
set -euo pipefail

POOL_PROJECT_ID="identity-project"      # owns the pool
POOL_PROJECT_NUMBER="123456789012"      # its numeric project number
CATALOG_PROJECT_ID="lakehouse-project"  # holds the catalog
BILLING_PROJECT_ID="lakehouse-project"  # Fabric connection's Project ID
POOL_ID="fabric-pool"
PROVIDER_ID="entra-oidc"
TENANT_ID="your-tenant-id"
ENTRA_OID="connection-owner-object-id"

gcloud iam workload-identity-pools create "$POOL_ID" \
  --project="$POOL_PROJECT_ID" --location="global" \
  --display-name="Fabric catalog mirroring"

gcloud iam workload-identity-pools providers create-oidc "$PROVIDER_ID" \
  --project="$POOL_PROJECT_ID" --location="global" \
  --workload-identity-pool="$POOL_ID" \
  --issuer-uri="https://sts.windows.net/$TENANT_ID/" \
  --allowed-audiences="https://analysis.windows.net/powerbi/connector/MirroredGoogleLakehouseRuntimeCatalog" \
  --attribute-mapping="google.subject=assertion.oid"

MEMBER="principal://iam.googleapis.com/projects/$POOL_PROJECT_NUMBER/locations/global/workloadIdentityPools/$POOL_ID/subject/$ENTRA_OID"

gcloud projects add-iam-policy-binding "$CATALOG_PROJECT_ID" \
  --member="$MEMBER" --role="roles/biglake.viewer"
gcloud projects add-iam-policy-binding "$BILLING_PROJECT_ID" \
  --member="$MEMBER" --role="roles/serviceusage.serviceUsageConsumer"
```

### Step 3: Grant storage access for the credential mode

**BigLake Viewer** covers the catalog, not the files. Check the **Authentication method** on the catalog's **Catalog details** page, then grant on every associated bucket:

| Credential mode | Grant |
| --- | --- |
| Credential vending | **Storage Object User** (`roles/storage.objectUser`) to the catalog's auto-provisioned service account; the federated identity needs none |
| End-user credentials | **Storage Object Viewer** (`roles/storage.objectViewer`) to the federated principal |

For credential vending, the console route is **Set bucket permissions** (or **Set permissions for buckets**) under **Authentication method**, then **Confirm**. With gcloud:

```bash
# Credential vending: the catalog's service account
gcloud storage buckets add-iam-policy-binding gs://your-bucket \
  --member="serviceAccount:CATALOG_SERVICE_ACCOUNT_EMAIL" \
  --role="roles/storage.objectUser"
# End-user credentials: the federated identity
gcloud storage buckets add-iam-policy-binding gs://your-bucket \
  --member="$MEMBER" --role="roles/storage.objectViewer"
```

Google creates the catalog's service account asynchronously, so an early grant can fail. Wait a few minutes and retry. Never create a key for that service account.

![An Entra token checked by the Google OIDC provider, then the BigLake Viewer and Service Usage Consumer grants, then a choice: credential vending through the catalog's service account, or end-user credentials for the federated principal](../assets/diagrams/chapter-30/walkthrough-federation-storage-modes.png)

*Figure 29.2: Federate the identity, then authorise storage for the catalog's credential mode. Editable source: [Excalidraw](../assets/diagrams/chapter-30/walkthrough-federation-storage-modes.excalidraw).*

### Step 4: Create the mirrored Google catalog

1. Sign in to Fabric as the connection owner and select **+ New item** › **Mirrored Google Lakehouse runtime catalog**.
2. Reuse a connection only after checking its values and owner. Otherwise create one:

| Field | Value |
| --- | --- |
| URL | `https://biglake.googleapis.com/iceberg/v1/restcatalog` |
| Warehouse | `bl://projects/PROJECT_ID/catalogs/CATALOG_ID`, or `gs://CLOUD_STORAGE_BUCKET_NAME` for a single-bucket catalog |
| Project ID | The project billed for catalog requests |
| Project number | The numeric number of the project that owns the pool |
| Pool ID and Provider ID | From step 1 |

1. Authenticate as the connection owner, whose object ID is now the Google subject.

### Step 5: Choose namespaces and tables

1. On **Choose data**, select the **Catalog scope**, then the namespaces and tables. You see only what the federated identity can access.
2. Agree **Automatically sync future tables** (on by default) with the data owner, and stay under 500 tables.
3. Select **Next**, name the item (unique in the workspace) and select **Create**.

Reselecting a namespace reselects all its tables, so recheck exclusions afterwards.

## Verify

Run the shared checks in [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md). For the Google side, ask the table owner to run these in Spark one at a time, checking Fabric a few minutes after each:

```sql
CREATE TABLE sales.fabric_probe (id INT, note STRING) USING iceberg
TBLPROPERTIES ('format-version' = '2');
INSERT INTO sales.fabric_probe VALUES (1, 'inserted');
UPDATE sales.fabric_probe SET note = 'updated' WHERE id = 1;
DELETE FROM sales.fabric_probe WHERE id = 1;
```

With automatic sync off, include the probe in the item's table selection first. The test passes when the probe table appears and each change reaches the SQL analytics endpoint. A missing object points to federation or scope; an unreadable one points to the storage grant.

## Limits and data types

| Limit | Detail |
| --- | --- |
| Iceberg version | V2 only; upgrade V1 tables first |
| Data files | Parquet only |
| Metadata size | Each `metadata.json` up to 1 MB; Google says to ask your Google account team for more |
| Views | Database, metastore and Iceberg views are not available |
| Tables per item | 500, counting selected and automatically synced tables |
| Writes | Read-only: no writes back to Google tables through the item |
| Source security | Google row- and column-level security is not enforced; use OneLake security |
| Federation | Disabling the pool or provider, deleting the provider, removing a binding or revoking a role cuts Fabric off |
| Iceberg conversion | Table features, commit counts and regions: see [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) |

## Operate

### Plan for identity changes

There is no secret to rotate, but the connection depends on one Entra object ID, so record whose it is. A deleted and recreated account gets a new object ID: bind the new ID. If the owner leaves, the backup owner signs in to update the connection's credentials under **Settings** › **Manage connections and gateways**.

### Schema and table changes

- Agree schema changes with the table owner: renames and incompatible or narrowing type changes break conversion.
- On busy tables, expire old snapshots to keep `metadata.json` under 1 MB.

### Cost notes

Queries use Fabric capacity and read from GCS, so Google bills GCS operations and egress. BigLake API requests are billed to the connection's Project ID. The full cost model is in [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md).

### Handover record

- Pool project ID and number, Pool ID and Provider ID
- Bound object IDs and their owners, with no wildcard bindings
- Catalog ID, warehouse path, credential mode and bucket grants
- Approved namespaces, the automatic-sync decision, and the connection and backup owners
- Fabric item, workspace and owner. Plan as if mirrored items cannot change owner: create production items with the identity that will keep them

## Troubleshoot

[Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) covers failures common to every catalog source. They include a missing item type (tenant setting), stale data or missing columns (conversion log), and SQL lagging behind Spark (`sys.dm_db_external_tables_log_status` on new metadata sync).

| Symptom | Cause | Fix |
| --- | --- | --- |
| Sign-in or federation fails | A disabled pool or provider, no trailing slash on the issuer, a wrong audience or mapping, or the project ID used as the number | Correct the provider and connection values |
| The catalog connects but shows nothing | No binding for the signing-in object ID, or a missing catalog role | Bind the object ID and grant both roles |
| The connection stops after an account change | The identity has a new object ID, or the owner left | Bind the new ID, or sign in as the backup owner |
| Tables are listed but reads fail | Storage granted for the wrong credential mode, or a bucket missed | Grant for the catalog's mode on every associated bucket |
| A table is rejected | A V1 table, non-Parquet files, a view, or `metadata.json` over 1 MB | Upgrade to V2, expire old snapshots, or ask Google to raise the limit |
| The item fails after OAP is turned on | The connection type is not allowed | Allow it in the data connection rules; a GCS-only rule is not enough |

## Further reading

- [Google Lakehouse runtime catalog mirroring overview](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/google-lakehouse-runtime)
- [Tutorial: Configure mirrored Google Lakehouse runtime catalog](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/google-lakehouse-runtime-tutorial)
- [Limitations in Microsoft Fabric catalog mirroring for Google Lakehouse runtime catalog](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/google-lakehouse-runtime-limitations)
- [Set up the Apache Iceberg REST catalog endpoint (Google Cloud)](https://docs.cloud.google.com/lakehouse/docs/set-up-lakehouse-iceberg-rest-catalog)
- [Configure Workload Identity Federation with other identity providers (Google Cloud)](https://docs.cloud.google.com/iam/docs/workload-identity-federation-with-other-providers)
- [Quota-project permissions (Google Cloud)](https://docs.cloud.google.com/docs/quotas/set-quota-project#permissions-required-to-set-and-use-the-quota-project)
- [Google BigQuery](23%20-%20Google%20BigQuery.md)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 28: AWS Glue](28%20-%20AWS%20Glue.md) | **Next:** [Chapter 30: Azure Monitor](30%20-%20Azure%20Monitor.md)
