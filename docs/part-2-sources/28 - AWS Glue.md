# Chapter 28: AWS Glue

> **Part 2: Source Guides**
>
> **Purpose:** Set up, verify and run a mirrored AWS Glue catalog: IAM, Lake Formation and KMS permissions, connection values, key rotation and common fixes.

**Part index:** [Chapters in Part 2](readme.md)

The AWS Glue Data Catalog is Amazon's managed catalog for data in Amazon S3, often used for Apache Iceberg tables. A mirrored AWS Glue catalog lets Fabric query those tables in S3: Fabric mirrors the catalog and creates OneLake shortcuts, and no data is copied. [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) explains how metadata mirroring works.

## At a glance

| Item | Detail |
| --- | --- |
| Status | GA announced (November 2026); setup guides still labelled Preview |
| Mirroring type | Metadata mirroring (catalog federation) |
| How data moves | No copy: Fabric mirrors the Glue catalog and creates shortcuts to the Iceberg files in S3 |
| Gateway | Not supported: the Glue endpoint and S3 locations must be publicly reachable |
| Publishing identity | Not applicable; Fabric signs in with an IAM user's access key |
| Key limits | 500 tables per item; Iceberg tables only; Lake Formation row, column and cell filters are not enforced |
| Last verified | 5 December 2026 |

## How it works

Fabric connects to the AWS Glue Iceberg REST endpoint in one AWS Region with an IAM user's access key. That one key lists databases and tables in Glue and reads the Iceberg metadata, manifests and Parquet files in S3. Fabric uses it for the first scan and every metadata sync. Fabric creates a mirrored AWS Glue catalog item with a shortcut per Iceberg table and a SQL analytics endpoint.

![The Glue Iceberg REST catalog and Amazon S3 feed Fabric metadata sync, authenticated with an IAM access key, which builds the mirrored item, SQL analytics endpoint and OneLake shortcuts](../assets/diagrams/chapter-27/diagram-01.png)

*Figure 28.1: AWS Glue catalog mirroring architecture.*

## Before you start

### Go/no-go checks

- **IAM user keys:** your AWS organisation must allow an IAM user access key. The [AWS Glue endpoint](https://docs.aws.amazon.com/glue/latest/dg/connect-glu-iceberg-rest.html) also supports OAuth bearer tokens for compatible clients, but the [Fabric connector](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/aws-glue-tutorial#configure-aws-authentication) documents only access key ID and secret access key. It does not document OAuth, an IAM role ARN or an external ID. If user keys are blocked, do not assume the AWS endpoint's other authentication options work in Fabric.
- **Format:** the tables are Apache Iceberg, not Hive, CSV, JSON or plain Parquet.
- **Iceberg version:** AWS serves v1 and v2 tables, but OneLake supports v2 (and part of v3). Test or upgrade v1 tables.
- **Network:** the regional Glue endpoint and every S3 location are reachable over the public internet.
- **Fabric region:** OneLake cannot virtualise Iceberg tables in Qatar Central or Norway West, or with Private Link on the tenant or workspace.
- **Scale:** at most 500 tables, including tables that automatic sync adds later.

### Owners

- **Glue data owner:** picks the Iceberg tables and approves full-table exposure.
- **AWS IAM admin:** creates the IAM user, its policy and its access keys.
- **Lake Formation admin:** grants **Describe** and **Select**, if Lake Formation governs the catalog.
- **Storage and KMS owner:** confirms reachability, object encryption and key policies.
- **Fabric and workspace admins:** turn on **Enable new mirrored catalog items (Preview)**. Provide an F SKU or trial workspace, Contributor or higher, and outbound rules.

### Pre-check the tables

In this list, Iceberg tables show `ICEBERG`; other tables will not mirror. Also record the account ID, the Region and every bucket that holds table files.

```bash
aws glue get-tables --region us-east-1 --catalog-id 123456789012 --database-name sales \
  --query "TableList[].[Name, Parameters.table_type]" --output table
```

## Network

- Make the regional Glue endpoint and every S3 location reachable from the internet, with bucket authentication still on.
- Source firewall rules, private-only paths and data gateways are not supported. An Amazon S3 shortcut can use an on-premises data gateway, but it never reaches the Glue endpoint.
- With workspace outbound access protection (OAP, Preview), allow the AWS Glue connection type in the data connection rules. Endpoint exceptions are not supported, and S3 needs no rule of its own.

## Set up

![One IAM user's access key branching to three permission sets: Glue and Lake Formation reads, S3 reads of metadata and Parquet files, and kms:Decrypt for SSE-KMS objects](../assets/diagrams/chapter-27/walkthrough-iam-read-dependencies.png)

*Figure 28.2: The permissions behind one AWS Glue connection. Editable source: [Excalidraw](../assets/diagrams/chapter-27/walkthrough-iam-read-dependencies.excalidraw).*

### Step 1: Create the IAM user and policy

Create a dedicated IAM user and attach this policy: Microsoft's tutorial policy plus a `KmsDecrypt` statement. Replace `your-bucket` with each bucket that holds table files. Remove the KMS statement if no objects use SSE-KMS (step 3).

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "GlueCatalogRead",
      "Effect": "Allow",
      "Action": [
        "glue:GetCatalog",
        "glue:GetDatabases",
        "glue:GetDatabase",
        "glue:GetTables",
        "glue:GetTable"
      ],
      "Resource": "*"
    },
    {
      "Sid": "S3DataRead",
      "Effect": "Allow",
      "Action": [
        "s3:GetObject",
        "s3:GetBucketLocation",
        "s3:ListBucket"
      ],
      "Resource": [
        "arn:aws:s3:::your-bucket",
        "arn:aws:s3:::your-bucket/*"
      ]
    },
    {
      "Sid": "KmsDecrypt",
      "Effect": "Allow",
      "Action": "kms:Decrypt",
      "Resource": "arn:aws:kms:<region>:<account-id>:key/<key-id>"
    }
  ]
}
```

For the default Data Catalog, narrow the Glue statement to `arn:aws:glue:<region>:<account-id>:catalog`, the approved database ARNs (`...:database/<database>`) and the approved table ARNs (`...:table/<database>/<table>`). [Glue also checks ancestor permissions](https://docs.aws.amazon.com/glue/latest/dg/glue-specifying-resource-arns.html); a table ARN alone is not enough. Retest catalog discovery and reads after narrowing the grants.

### Step 2: Grant Lake Formation access

Skip this step if Lake Formation does not govern the catalog.

1. Agree full-table exposure with the data owner. Fabric does not enforce Lake Formation row, column or cell filters, and the key reads S3 directly. Leave out tables that consumers may only partly see, or rebuild the filter with OneLake security ([Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md)).
2. In Lake Formation, open **Permissions** › **Data permissions** › **Grant**. Choose the IAM user under **IAM users and roles**, then **Named data catalog resources**.
3. Grant **Describe** on each approved database and **Select** on the approved tables with **All data access**. Leave **Grantable permissions** clear.

**Describe** alone exposes only metadata. Lake Formation access does not replace the connector's separate IAM permissions on S3 and KMS. Leave cross-account, Lake Formation tag (LF-Tag) and hybrid-access setups to the Lake Formation admin, and never grant `lakeformation:*`.

### Step 3: Allow KMS decryption

Check the encryption on the objects themselves, not only the bucket default:

```bash
aws s3api head-object --bucket your-bucket \
  --key path/to/table/metadata/00001-example.metadata.json \
  --query "[ServerSideEncryption, SSEKMSKeyId]"
```

`aws:kms` means server-side encryption with AWS KMS keys (SSE-KMS). The IAM user then needs `kms:Decrypt` on that key, and the key policy must allow it. Check organisation, bucket and key policies for deny statements. Never disable encryption or grant KMS wildcards instead.

### Step 4: Create an access key

Create an access key for the IAM user and keep the key ID and secret in your secret store, never in notebooks. Do not use root-account keys. Record the creation date and the rotation owner.

### Step 5: Create the mirrored AWS Glue catalog

1. In the Fabric workspace, select **+ New item** › **Mirrored AWS Glue catalog**.
2. Reuse a connection only after checking its account, Region and key. Otherwise create one:

| Field | Value |
| --- | --- |
| URL | `https://glue.<Region>.amazonaws.com/iceberg`, using the catalog's Region |
| Warehouse | The 12-digit AWS account ID (the Glue catalog ID), not a database name, S3 URI or role ARN |
| Authentication kind | **Access Key** |
| Access Key ID and Secret Access Key | The IAM user's key |

### Step 6: Choose databases and tables

1. On **Choose data**, select **Catalog scope** and the approved databases and Iceberg tables. The picker shows what IAM and Lake Formation both allow.
2. Agree **Automatically sync future tables** (on by default) with the data owner, and leave room under the 500-table limit.
3. Select **Next**, name the item (unique in the workspace) and select **Create**.

Fabric creates a shortcut per Iceberg table. Databases with no tables are not shown.

## Verify

Run the shared checks in [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md). For the AWS side, ask the table owner to run these in Amazon Athena one at a time, checking Fabric a few minutes after each. Under Lake Formation, grant the connection's IAM user **Select** on the probe after **CREATE TABLE**, before checking Fabric.

```sql
CREATE TABLE sales.fabric_probe (id int, note string)
LOCATION 's3://your-bucket/fabric_probe/'
TBLPROPERTIES ('table_type' = 'ICEBERG');
INSERT INTO sales.fabric_probe VALUES (1, 'inserted');
UPDATE sales.fabric_probe SET note = 'updated' WHERE id = 1;
DELETE FROM sales.fabric_probe WHERE id = 1;
```

With automatic sync off, include the probe in the item's table selection first. Athena creates V2 tables and uses [position deletes for `UPDATE` and `DELETE`](https://docs.aws.amazon.com/athena/latest/ug/querying-iceberg-updating-iceberg-table-data.html), which OneLake can translate. The test passes when the table appears and each change reaches the SQL analytics endpoint. For a table that lists but cannot be read, check S3 and KMS first, then the conversion log and Fabric reader access.

## Limits and data types

| Limit | Detail |
| --- | --- |
| Table format | Iceberg only; other tables are not mirrored and can show an error on the item |
| Tables per item | 500, counting selected and automatically synced tables |
| Lake Formation filters | Row, column and cell filters are not enforced; use OneLake security |
| Writes | Read-only: no writes back to Glue through the item |
| Database selection | Deselecting a database deselects its tables; reselecting it reselects them all |
| Catalog types | Microsoft documents the account's default catalog. S3 Tables (`s3tablescatalog`) and nested, federated or cross-account catalogs are untested |
| Iceberg conversion | Table features, commit counts and regions: see [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) |

## Operate

### Rotate the access key

Rotating, deactivating or deleting the key stops metadata sync until the connection has a valid key. Revoked Glue or S3 permissions stop it until they are restored. Rotate without a gap:

1. Create a second access key for the IAM user (IAM allows two).
2. In Fabric, open **Settings** › **Manage connections and gateways**, edit the AWS Glue connection and enter the new key.
3. Check that the tables still list and that a query returns rows.
4. Deactivate the old key, then delete it once nothing has failed.

### Schema and table changes

- Agree schema changes with the table owner: renames and incompatible type changes break conversion.
- Recreating a database or table loses its Lake Formation grants, because [AWS does not recover them](https://docs.aws.amazon.com/lake-formation/latest/dg/granting-catalog-permissions.html). Grant them again.
- Deleting the Fabric item or its shortcuts leaves the tables in S3 untouched.

### Cost notes

Queries consume Fabric capacity. Budget for S3 requests and any data transfer out, along with applicable Glue and KMS charges. The full cost model is in [Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md).

### Handover record

- Account ID, Region, approved tables and the automatic-sync decision
- IAM user, policy, Lake Formation grants, buckets and KMS keys
- Access key ID (never the secret), creation date and rotation owner
- OneLake security that replaces any Lake Formation filters
- Fabric item, workspace and owner. Plan as if mirrored items cannot change owner: create production items with the identity that will keep them

## Troubleshoot

[Catalog Federation: Mirroring Metadata, Not Data](25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md) covers failures common to every catalog source. They include a missing item type (tenant setting), stale data or missing columns (conversion log), and SQL lagging behind Spark (`sys.dm_db_external_tables_log_status` on new metadata sync).

| Symptom | Cause | Fix |
| --- | --- | --- |
| The connection fails | Wrong Region in the URL, a Warehouse that is not the account ID, or an invalid key | Correct the values and check that the key is active |
| Sync stops after a key change | The connection holds the old key, or permissions were revoked | Update the connection; recheck Glue and S3 permissions |
| A database or table is missing from **Choose data** | A missing `glue:Get*` action, or no Lake Formation **Describe** or **Select** | Grant the missing permission |
| A selected table is not mirrored or shows an error | It is not an Iceberg table | Run the pre-check; mirror Iceberg tables only |
| Tables are listed but reads fail | A missing S3 permission, or no `kms:Decrypt` for SSE-KMS objects | Find the key with `head-object`, then fix the IAM and key policies. A new access key will not help |
| Grants vanished after a table was recreated | Lake Formation does not recover them | Grant **Describe** and **Select** again |
| The item fails after OAP is turned on | The AWS Glue connection type is not allowed | Allow it in the data connection rules; an S3-only rule is not enough |

## Further reading

- [AWS Glue catalog mirroring overview](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/aws-glue)
- [Tutorial: Configure mirrored AWS Glue catalog](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/aws-glue-tutorial)
- [Limitations in Microsoft Fabric catalog mirroring for AWS Glue](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/aws-glue-limitations)
- [AWS Glue Iceberg REST endpoint](https://docs.aws.amazon.com/glue/latest/dg/connect-glu-iceberg-rest.html)
- [Granting permissions on Data Catalog resources (Lake Formation)](https://docs.aws.amazon.com/lake-formation/latest/dg/granting-catalog-permissions.html)
- [Using server-side encryption with AWS KMS keys (SSE-KMS)](https://docs.aws.amazon.com/AmazonS3/latest/userguide/UsingKMSEncryption.html)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 27: Dremio](27%20-%20Dremio.md) | **Next:** [Chapter 29: Google Lakehouse Runtime Catalog](29%20-%20Google%20Lakehouse%20Runtime%20Catalog.md)
