# Chapter 7: Automating Mirroring with the REST API

> **Part 1: Concepts and Architecture**
>
> **Purpose:** Create, configure, start and check mirrored databases from code, with the identities, definitions and scripts you need for the first call to succeed.

**Part index:** [Chapters in Part 1](readme.md)

The Fabric REST API covers a mirrored database's whole lifecycle: it creates the item, changes its table selection, starts and stops replication, and reports status. Automated deployments build on it (see [Deploying Mirrored Databases with CI/CD](08%20-%20Deploying%20Mirrored%20Databases%20with%20CICD.md)), and so do scheduled health checks (see [Monitoring a Mirrored Database](06%20-%20Monitoring%20a%20Mirrored%20Database.md)).

**Scope.** These APIs manage mirrored database items, for both database mirroring and open mirroring. [Azure Databricks Unity Catalog](../part-2-sources/26%20-%20Azure%20Databricks%20Unity%20Catalog.md) mirroring, [Dataverse Link to Fabric](../part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md), SAP Business Data Cloud Connect ([SAP via SAP Datasphere](../part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md)) and [Fabric HorizonDB](../part-2-sources/21%20-%20Fabric%20HorizonDB.md) have their own interfaces. [Dynamics 365 Business Central](../part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md) publishes into an open mirrored database, but these calls do not configure it.

![Users, service principals and managed identities obtain bearer tokens; callers such as CI/CD pipelines, Logic Apps or Power Automate, Azure Functions and scripts call the startMirroring, stopMirroring, getMirroringStatus and list mirroredDatabases operations](../assets/diagrams/chapter-06/diagram-01.png)

*Figure 7.1: Who calls the mirroring REST API, and how they authenticate.*

The examples manage independently created mirrored database items. Automatic SQL database mirroring uses the native SQL database APIs described in [SQL Database in Fabric](../part-2-sources/17%20-%20SQL%20Database%20in%20Fabric.md); do not substitute a parent SQL database ID into a `mirroredDatabases` route. Application-managed links and catalog items also have their own contracts.

## Before you start

### Choose an identity and get a token

Every call needs a Microsoft Entra ID bearer token. You can call as:

- **A user**, with delegated permissions, for interactive scripts and development.
- **A service principal**, for CI/CD and scheduled jobs.
- **A managed identity**, where the automation host supports one.

For a service principal or managed identity, the tenant setting **Service principals can call Fabric public APIs** (under Developer settings) must be on. If your automation also creates connections, workspaces or deployment pipelines, a Fabric administrator must turn on **Service principals can create workspaces, connections, and deployment pipelines** as well. The identity also needs a workspace role or item permissions (below).

Sign in with `az login`, as yourself or with `--service-principal`. For a service principal, use a certificate or a federated credential (GitHub OIDC or Azure DevOps workload identity) rather than a client secret: a secret typed on the command line ends up in shell history. Then get a token for the Fabric API:

```bash
TOKEN=$(az account get-access-token \
  --resource https://api.fabric.microsoft.com \
  --query accessToken -o tsv)
```

In Python, `DefaultAzureCredential` gets and refreshes the token for you, as the scripts below show.

### Permissions

| Operation | Minimum permission |
| --- | --- |
| Read mirroring status | Workspace Viewer, or item Read |
| Start or stop mirroring | Workspace Contributor, or item Read and Write |
| Create a mirrored database | Workspace Contributor |
| Get or update the definition | Workspace Contributor, or item Read and Write |
| Add a workspace role assignment | Workspace Member |

With user tokens, mirrored-database status calls accept `MirroredDatabase.Read.All`, `Item.Read.All` or either corresponding ReadWrite scope. Create, start, stop and definition calls need `MirroredDatabase.ReadWrite.All` or `Item.ReadWrite.All`; even `getDefinition` needs Read **and** Write. Workspace role assignments have a separate delegated scope, `Workspace.ReadWrite.All`; do not reuse a mirror-only token for that call.

### Grant the source's managed identity access

Some sources publish their changes with their own managed identity, which is not the identity that calls the API. Azure SQL Database, Azure SQL Managed Instance, Azure Database for PostgreSQL, Azure Database for MySQL and SQL Server 2025 work this way. That identity needs Read and Write on the mirrored database before you start mirroring. The portal grants it when you create a mirror there; the API and deployment pipelines do not.

You can grant it by sharing the item in the portal, or by giving the identity a workspace role with the Add Workspace Role Assignment API. Only the API runs unattended:

```http
POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/roleAssignments
Authorization: Bearer {token}
Content-Type: application/json

{
  "principal": {
    "id": "<object (principal) ID of the source's managed identity>",
    "type": "ServicePrincipal"
  },
  "role": "Contributor"
}
```

A **201 Created** response means the role was added. Contributor is the lowest workspace role that can write, but it applies to every item in the workspace; if that is too broad, keep mirrors in their own workspace. The caller needs Member or Admin on the workspace. Take the object (principal) ID from the managed identity's page in the Azure portal.

### Find the IDs

Item calls need the workspace ID and the mirrored database ID. Both appear in the item's URL in the Fabric portal, or you can list them (following `continuationToken` across pages):

```http
GET https://api.fabric.microsoft.com/v1/workspaces

GET https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/mirroredDatabases
```

## The mirroring.json definition

Create and update calls carry the mirror's configuration as a Base64-encoded definition part called `mirroring.json`. Decoded, a definition for Azure SQL Database that mirrors one table looks like this:

```json
{
  "properties": {
    "source": {
      "type": "AzureSqlDatabase",
      "typeProperties": {
        "connection": "00000000-0000-0000-0000-000000000000"
      }
    },
    "target": {
      "type": "MountedRelationalDatabase",
      "typeProperties": {
        "defaultSchema": "dbo",
        "format": "Delta",
        "retentionInDays": 1
      }
    },
    "mountedTables": [
      {
        "source": {
          "typeProperties": {
            "schemaName": "dbo",
            "tableName": "Orders"
          }
        }
      }
    ]
  }
}
```

- **`source.type`** names the source (table below). **`connection`** is the ID of a Fabric connection you created first; credentials never go in the definition. Snowflake and Cosmos DB also need **`database`**.
- **`target.type`** is always `MountedRelationalDatabase`, and **`format`** is always `Delta`.
- **`defaultSchema`**: always set it. For mirrors created through the API, it tells Fabric to keep the source's schema hierarchy.
- **`retentionInDays`** sets how long Fabric keeps old Delta files, from 1 to 30 days. Omit it and an API-created mirror keeps 7 days, while the portal has defaulted to 1 day since mid-June 2025. Set it explicitly: longer retention costs storage, and change data feed readers must read more often than this period or they lose changes (see [Extended Capabilities](10%20-%20Extended%20Capabilities.md)).
- **`enableDeltaChangeDataFeed`**: add it as `true` under `target.typeProperties` to turn on change data feed.
- **`mountedTables`** lists the tables to mirror. Omit it to mirror every supported table, including tables added later.

| `source.type` | Source |
| --- | --- |
| `AzureSqlDatabase` | Azure SQL Database |
| `AzureSqlMI` | Azure SQL Managed Instance |
| `MSSQL` | SQL Server 2016–2022 |
| `SqlServer2025` | SQL Server 2025 |
| `AzurePostgreSql` | Azure Database for PostgreSQL |
| `AzureMySql` | Azure Database for MySQL |
| `Oracle` | Oracle |
| `Snowflake` | Snowflake (needs `database`; optional `externalStorages`, such as Amazon S3) |
| `CosmosDb` | Azure Cosmos DB (needs `database`) |
| `GoogleBigQuery` | Google BigQuery |
| `SAP` | SAP via SAP Datasphere (uses `subType` and `landingZone`; no `connection`) |
| `SharePointList` | SharePoint List |
| `GenericMirror` | Open mirroring (no `connection`; see [Tools, SDK and APIs](../part-3-open-mirroring/40%20-%20Tools%2C%20SDK%20and%20APIs.md)) |

Microsoft adds source types over time; the [mirrored database definition reference](https://learn.microsoft.com/rest/api/fabric/articles/item-management/definitions/mirrored-database-definition) has the current list. Encode and decode definitions on your own machine, never with an online converter.

## Create, start and wait

Create the item with `POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/mirroredDatabases` and a body like this. A successful call returns **201 Created** and the new item's `id`:

```json
{
  "displayName": "Sales Database Mirror",
  "definition": {
    "parts": [
      {
        "path": "mirroring.json",
        "payload": "<base64-encoded-definition>",
        "payloadType": "InlineBase64"
      }
    ]
  }
}
```

Create also accepts two optional top-level fields. `folderId` places the item in a folder (omit it for the workspace root). `sensitivityLabelSettings` takes a `labelId` and a `sensitivityLabelApplyStrategy`; the default, `ApplyOrFail`, fails the call if the label cannot be applied, which is usually what you want.

Two gates follow:

1. **The mirror is ready to start.** Wait for `getMirroringStatus` to return `Initialized`, never start while it is `Initializing`, and do not repeat a start while it is `Starting`. The endpoint has a separate provisioning state.
1. **The data and consumer are ready.** After starting, wait for database `Running` and inspect every table. Then validate the endpoint and representative rows; a table state alone does not prove consumer freshness.

Database status values are `Initializing`, `Initialized`, `Starting`, `Running`, `Paused`, `Stopping` and `Stopped`. Table status values are `Initialized`, `Snapshotting`, `Replicating`, `Reseeding`, `Stopped` and `Failed`. Microsoft may add values, so treat unknown ones as "not ready".

This script creates the mirror from a local `mirroring.json`, waits for `Initialized`, starts mirroring, and waits for reported table readiness. Where a source publisher needs access, arrange its approved workspace-level grant before running. For item-only grants, split creation and start into two stages and grant Read and Write to the new item ID between them:

```python
"""Create a new mirror and wait for its reported table states.
Usage: python create_mirror.py <workspace-id> <display-name>"""
import base64, sys, time
import requests
from azure.identity import DefaultAzureCredential

WORKSPACE_ID, DISPLAY_NAME = sys.argv[1], sys.argv[2]
API = f"https://api.fabric.microsoft.com/v1/workspaces/{WORKSPACE_ID}"
credential = DefaultAzureCredential()

def post(path, body=None, params=None):
    token = credential.get_token("https://api.fabric.microsoft.com/.default").token
    r = requests.post(f"{API}/{path}", headers={"Authorization": f"Bearer {token}"},
                      json=body, params=params, timeout=60)
    r.raise_for_status()
    return r.json() if r.content else {}

# 1. Create the item from a local mirroring.json
with open("mirroring.json", "rb") as f:
    payload = base64.b64encode(f.read()).decode()
item = post("mirroredDatabases", {"displayName": DISPLAY_NAME, "definition": {"parts": [
    {"path": "mirroring.json", "payload": payload, "payloadType": "InlineBase64"}]}})
mirror = f"mirroredDatabases/{item['id']}"

# 2. Grant the source publisher Read and Write before the start step.
# Workspace role assignment is a separate, separately authorised operation.

# 3. Wait for mirror initialisation, then start
for _ in range(40):
    if post(f"{mirror}/getMirroringStatus")["status"] == "Initialized":
        break
    time.sleep(30)
else:
    sys.exit("The mirror did not reach Initialized")
post(f"{mirror}/startMirroring")

# 4. Wait until every table has finished its snapshot
for _ in range(120):
    database_state = post(f"{mirror}/getMirroringStatus")["status"]
    if database_state != "Running":
        time.sleep(60)
        continue
    tables, params = [], None
    seen_tokens = set()
    while True:
        page = post(f"{mirror}/getTablesMirroringStatus", params=params)
        tables += page["data"]
        if not page.get("continuationToken"):
            break
        token = page["continuationToken"]
        if token in seen_tokens:
            raise RuntimeError("The table-status API repeated a continuation token")
        seen_tokens.add(token)
        params = {"continuationToken": token}
    failed = [t["sourceTableName"] for t in tables
              if t["status"] == "Failed" or t.get("error")]
    if failed:
        sys.exit(f"Failed tables: {failed}")
    if tables and all(t["status"] == "Replicating" for t in tables):
        print(f"{len(tables)} tables replicating")
        break
    time.sleep(60)
else:
    sys.exit("Timed out waiting for tables to replicate")
```

Run this once for a new item. If a create response is lost, inspect the workspace before retrying; do not create a duplicate automatically. HTTP failures exit instead of reporting readiness. For `429`, honour `Retry-After`; validate endpoint provisioning and actual data separately after the script completes.

![Flow showing that a 202 Accepted request is followed by polling the operation until it succeeds or fails; success leads to reading the result and validating the mirror table by table, failure leads to capturing the error before any retry](../assets/diagrams/chapter-06/walkthrough-api-completion-and-readiness.png)

*Figure 7.2: An accepted request is not a ready mirror. Editable source: [Excalidraw](../assets/diagrams/chapter-06/walkthrough-api-completion-and-readiness.excalidraw).*

## Change a mirror's definition

### Grant a source publisher access

For a dedicated workspace where the broader grant is approved, [Add Workspace Role Assignment](https://learn.microsoft.com/rest/api/fabric/core/workspaces/add-workspace-role-assignment) can grant a source publisher Contributor:

```http
POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/roleAssignments
```

```json
{
  "principal": {
    "id": "<source-publisher-object-id>",
    "type": "ServicePrincipal"
  },
  "role": "Contributor"
}
```

The caller needs Member or Admin and, for a user token, `Workspace.ReadWrite.All`. This grants access to other items in the workspace too; it is not an item-only permission. If that boundary is too broad, use approved item-level sharing between creation and start.

### Update item configuration

| Operation | Request (under `/v1/workspaces/{workspaceId}`) | Purpose |
| --- | --- | --- |
| Update item metadata | `PATCH /mirroredDatabases/{mirroredDatabaseId}` | Change `displayName` or `description` |
| Get definition | `POST /mirroredDatabases/{mirroredDatabaseId}/getDefinition` | Retrieve the Base64-encoded parts |
| Update definition | `POST /mirroredDatabases/{mirroredDatabaseId}/updateDefinition` | Replace the configuration |

To change the configuration, for example to add tables to `mountedTables`, get the current definition, decode `mirroring.json`, change only what you need, and send the whole definition back. `updateDefinition` replaces the definition; it is not a patch, so keep the existing table selection.

`getDefinition` and `updateDefinition` can return **202 Accepted** with `Location`, `x-ms-operation-id` and `Retry-After` headers. A 202 is not completion: poll the operation until it succeeds or fails, then read the result for `getDefinition`:

```python
import time
import requests

def wait_for_operation(response, get_headers, has_result=False,
                       timeout_seconds=1800):
    """Follow an LRO with bounded polling and fresh authentication headers."""
    response.raise_for_status()
    if response.status_code != 202:
        return response.json() if response.content else None
    op_url = f"https://api.fabric.microsoft.com/v1/operations/{response.headers['x-ms-operation-id']}"
    deadline = time.monotonic() + timeout_seconds
    while True:
        delay = int(response.headers.get("Retry-After", 20))
        if delay < 0:
            raise ValueError("Retry-After cannot be negative")
        if time.monotonic() + delay >= deadline:
            raise TimeoutError("Fabric operation did not complete before the deadline")
        time.sleep(delay)
        response = requests.get(op_url, headers=get_headers(), timeout=30)
        if response.status_code == 429:
            continue
        response.raise_for_status()
        state = response.json()["status"]
        if state == "Succeeded":
            if not has_result:
                return None
            result = requests.get(f"{op_url}/result", headers=get_headers(),
                                  timeout=30)
            result.raise_for_status()
            return result.json()
        if state in ("Failed", "Undefined"):
            raise RuntimeError(f"Fabric operation {state}: {response.json().get('error')}")
        if state not in ("NotStarted", "Running"):
            raise RuntimeError(f"Unknown Fabric operation state: {state}")
```

Pass a function that returns current bearer-token headers as `get_headers`. A successful operation-state response is not a successful result download; inspect operation-specific table failures and preflight blockers too.

`updateDefinition` accepts a new connection ID, database name or `defaultSchema` only while the mirror is `Initialized` or `Stopped`. Use that to repoint the same database, for example after replacing a connection, and expect a full reseed when you restart. Switching to a different source database is not supported: create a new mirror instead.

## Start, stop and delete

```http
POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/mirroredDatabases/{mirroredDatabaseId}/startMirroring

POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/mirroredDatabases/{mirroredDatabaseId}/stopMirroring

DELETE https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/mirroredDatabases/{mirroredDatabaseId}
```

- **Start** has an empty body and returns **200 OK**. On a new mirror it takes the initial snapshot, then replicates changes.
- **Stop** also returns **200 OK**. The Delta tables stay in OneLake and remain queryable. Poll until the status is `Stopped` before a change that needs a stopped mirror.
- **Restarting can reseed.** External SQL mirrors and Snowflake copy again after stop/start; other source and native-control contracts can differ. Use a restart only when its source-specific consequences are acceptable. Never use it to recover one Open Mirroring table: follow the [table-level recovery procedure](https://learn.microsoft.com/fabric/mirroring/open-mirroring-best-practices#plan-for-recovery).
- **Delete** removes the item, for example when a pipeline tears down a test environment.

## Errors and rate limits

| Error | Cause | Fix |
| --- | --- | --- |
| `ItemDisplayNameAlreadyInUse` | The workspace already has an item with that name. | Choose another name, or update the existing mirror. |
| `CorruptedPayload` | The definition could not be read. | Check the Base64 encoding and the JSON inside it. |
| `WorkspaceItemsLimitExceeded` | The workspace has reached its item limit. | Use another workspace or remove unused items. |
| `429 Too Many Requests` | The API is throttling you. | Wait for the number of seconds in `Retry-After`, then retry. |
| `503 Service Unavailable` | A transient service problem. | Retry a few times with backoff. |

Error responses include `isRetriable`; retry only when it is true. Check the status before you repeat a start or stop. For polling, 30 to 60 seconds is a sensible starting interval, not a published limit.

## Automation patterns

Typical uses are scheduled health checks (run the script in [Monitoring a Mirrored Database](06%20-%20Monitoring%20a%20Mirrored%20Database.md) from an Azure Function timer, for example), holding back downstream jobs until their tables are `Replicating`, deployments like the script above, and restarts where a full reseed is acceptable. Logic Apps and Power Automate can make any of these calls with an HTTP action.

![Sequence diagram: a scheduled timer triggers a Logic App or flow every 5 minutes; it calls getMirroringStatus, posts an alert to Microsoft Teams if the database is unexpectedly Paused or Stopped, and otherwise records the result without escalating](../assets/diagrams/chapter-06/diagram-02.png)

*Figure 7.3: A scheduled status check that alerts in Teams.*

## Further reading

- [Microsoft Fabric mirroring public REST API](https://learn.microsoft.com/fabric/mirroring/mirrored-database-rest-api)
- [Mirrored database item definition](https://learn.microsoft.com/rest/api/fabric/articles/item-management/definitions/mirrored-database-definition)
- [Create Mirrored Database (REST API reference)](https://learn.microsoft.com/rest/api/fabric/mirroreddatabase/items/create-mirrored-database)
- [Add Workspace Role Assignment (REST API reference)](https://learn.microsoft.com/rest/api/fabric/core/workspaces/add-workspace-role-assignment)
- [Long-running operations in the Fabric REST API](https://learn.microsoft.com/rest/api/fabric/articles/long-running-operation)
- [Identity support in the Fabric REST API](https://learn.microsoft.com/rest/api/fabric/articles/identity-support)
- [Share and manage permissions for mirrored databases](https://learn.microsoft.com/fabric/mirroring/share-and-manage-permissions)
- [Developer tenant settings](https://learn.microsoft.com/fabric/admin/service-admin-portal-developer)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 6: Monitoring a Mirrored Database](06%20-%20Monitoring%20a%20Mirrored%20Database.md) | **Next:** [Chapter 8: Deploying Mirrored Databases with CI/CD](08%20-%20Deploying%20Mirrored%20Databases%20with%20CICD.md)
