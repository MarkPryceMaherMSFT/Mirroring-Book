# Chapter 40: Tools, SDK and APIs

> **Part 3: Open Mirroring**
>
> **Purpose:** Create, start and monitor an open mirrored database with the Fabric REST APIs, and use Microsoft's Python SDK to learn the OneLake calls a publisher makes.

**Part index:** [Chapters in Part 3](readme.md)

A publisher talks to Fabric through two APIs. The Fabric REST API creates, starts and monitors the mirrored database; OneLake's ADLS Gen2-compatible API receives the table folders, metadata and data files. Open Mirroring is generally available.

## Two APIs, two tokens

| Plane | Endpoint | Token scope | Use it for |
| --- | --- | --- | --- |
| Control plane | `https://api.fabric.microsoft.com/v1` | `https://api.fabric.microsoft.com/.default` | Create the item, read or update its definition, start, stop and monitor replication |
| Data plane | `https://onelake.dfs.fabric.microsoft.com` | `https://storage.azure.com/.default` | Create table folders and `_metadata.json`, upload and rename data files |

A token for one plane does not work on the other. For regional and private-link OneLake hosts, see [Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md). The mirroring REST APIs accept users, service principals and managed identities; a service principal also needs the **Service principals can call Fabric public APIs** tenant setting. [Automating Mirroring with the REST API](../part-1-concepts/07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md) covers the authentication patterns every mirror shares.

![Control plane: a Fabric-audience token and the mirroring.json definition drive create, start and status calls. Data plane: a Storage-audience token writes _metadata.json and numbered data files to the landing zone.](../assets/diagrams/chapter-34/walkthrough-item-versus-table.png)

*Figure 40.1: The item definition and the table metadata belong to different APIs. Editable source: [Excalidraw](../assets/diagrams/chapter-34/walkthrough-item-versus-table.excalidraw).*

The item definition, `mirroring.json`, describes the whole mirrored database. Each table's `_metadata.json` describes one table and lives in the landing zone; see [The Landing-Zone Contract](38%20-%20The%20Landing-Zone%20Contract.md). Never upload the item definition to the landing zone.

## Fabric REST API reference

Use the [mirrored database item APIs](https://learn.microsoft.com/rest/api/fabric/mirroreddatabase/items) for the item's lifecycle and the [mirroring APIs](https://learn.microsoft.com/rest/api/fabric/mirroreddatabase/mirroring) to control and monitor replication. Paths are relative to `https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}`.

| Method and path | Purpose |
| --- | --- |
| `POST /mirroredDatabases` | Create an item from its definition; returns `201 Created` |
| `GET /mirroredDatabases` | List items |
| `GET`, `PATCH`, `DELETE /mirroredDatabases/{id}` | Read, rename or delete an item |
| `POST /mirroredDatabases/{id}/getDefinition` | Read the item definition |
| `POST /mirroredDatabases/{id}/updateDefinition` | Update the item definition |
| `POST /mirroredDatabases/{id}/startMirroring` | Start replication; returns `200 OK` |
| `POST /mirroredDatabases/{id}/stopMirroring` | Stop replication |
| `POST /mirroredDatabases/{id}/getMirroringStatus` | Read the database status |
| `POST /mirroredDatabases/{id}/getTablesMirroringStatus` | Read table status and metrics, one page at a time |

Create needs the workspace Contributor role, start needs read and write permission on the item, and status calls need read permission. On `429 Too Many Requests`, wait `Retry-After` seconds, then retry. Table status comes in pages: repeat the call with each `continuationToken` until none is returned.

The database status moves through `Initializing`, `Initialized`, `Starting`, `Running`, `Paused`, `Stopping` and `Stopped`. Each table reports `Initialized`, `Snapshotting`, `Replicating`, `Reseeding`, `Stopped` or `Failed`, so a `Running` database can hold a failed table. Code against these values, not portal labels such as **Running with warning**.

Do not call `stopMirroring` as a retry: for Open Mirroring, stopping and starting again restarts replication from the beginning. Read [Troubleshooting Open Mirroring](41%20-%20Troubleshooting%20Open%20Mirroring.md) first.

### The item definition

For Open Mirroring, the decoded `mirroring.json` uses the `GenericMirror` source type, which needs no connection:

```json
{
  "properties": {
    "source": {
      "type": "GenericMirror",
      "typeProperties": {}
    },
    "target": {
      "type": "MountedRelationalDatabase",
      "typeProperties": {
        "defaultSchema": "dbo",
        "format": "Delta",
        "retentionInDays": 1
      }
    }
  }
}
```

Base64-encode it and send it as the `InlineBase64` payload of the `mirroring.json` part, as the script below does.

`retentionInDays` (1 to 30) sets how long Fabric retains the mirrored data's history. Portal-created mirrors default to 1 day (since mid-June 2025); API-created and older mirrors default to 7. Set it in every definition so that portal and API items match; longer retention uses more storage.

To turn on the Delta change data feed, add `"enableDeltaChangeDataFeed": true` to `target.typeProperties`. Change feed readers must read more often than the retention period, or they lose changes; see [Extended Capabilities](../part-1-concepts/10%20-%20Extended%20Capabilities.md).

## Create, start and poll a mirrored database

A portal-created item is ready at once: upload files and Fabric processes them. An API-created item waits in the `Initialized` state until you start it, so publish its table folders, `_metadata.json` files and first data files first ([Quick Start: Your First Open Mirrored Table](37%20-%20Quick%20Start%20-%20Your%20First%20Open%20Mirrored%20Table.md) shows how).

This script creates the item, waits for `Initialized`, pauses while you publish, starts replication and prints each table's status. It runs as a service principal with workspace Contributor and reads its settings from environment variables.

```python
import base64, json, os, time

import requests
from azure.identity import ClientSecretCredential

API = "https://api.fabric.microsoft.com/v1"
WORKSPACE = os.environ["FABRIC_WORKSPACE_ID"]
credential = ClientSecretCredential(os.environ["AZURE_TENANT_ID"],
                                    os.environ["AZURE_CLIENT_ID"],
                                    os.environ["AZURE_CLIENT_SECRET"])

def call(path, body=None, params=None, attempts=5):
    for attempt in range(attempts):
        token = credential.get_token("https://api.fabric.microsoft.com/.default")
        response = requests.post(f"{API}{path}", json=body, params=params,
                                 timeout=60,
                                 headers={"Authorization": f"Bearer {token.token}"})
        if response.status_code == 429:
            if attempt + 1 == attempts:
                break
            delay = int(response.headers.get("Retry-After", "30"))
            if delay < 0:
                raise ValueError("Retry-After must be non-negative seconds")
            time.sleep(delay)
            continue
        response.raise_for_status()
        if response.status_code not in (200, 201):
            raise RuntimeError(f"Unexpected HTTP {response.status_code} for {path}")
        return response.json() if response.content else {}
    raise TimeoutError(f"{path} remained throttled after {attempts} attempts")

def wait_for(path, wanted, attempts=40):
    pending = {"Initialized": {"Initializing"},
               "Running": {"Initialized", "Starting"}}
    for attempt in range(attempts):
        result = call(path)
        status = result["status"]
        print("Database status:", status)
        if result.get("error"):
            raise RuntimeError(f"Mirroring error: {result['error']}")
        if status == wanted:
            return
        if status not in pending[wanted]:
            raise RuntimeError(f"Unexpected status {status}; expected {wanted}")
        if attempt + 1 < attempts:
            time.sleep(15)
    raise TimeoutError(f"Status never reached {wanted}")

definition = {"properties": {
    "source": {"type": "GenericMirror", "typeProperties": {}},
    "target": {"type": "MountedRelationalDatabase", "typeProperties": {
        "defaultSchema": "dbo", "format": "Delta", "retentionInDays": 1}}}}
payload = base64.b64encode(json.dumps(definition).encode()).decode()
item = call(f"/workspaces/{WORKSPACE}/mirroredDatabases", {
    "displayName": "OpenMirrorDemo",
    "definition": {"parts": [{"path": "mirroring.json", "payload": payload,
                              "payloadType": "InlineBase64"}]}})
base = f"/workspaces/{WORKSPACE}/mirroredDatabases/{item['id']}"
wait_for(f"{base}/getMirroringStatus", "Initialized")

input("Publish the table folders and first files, then press Enter.")
call(f"{base}/startMirroring")
wait_for(f"{base}/getMirroringStatus", "Running")

token = None
seen_tokens = set()
tables_seen = 0
failed_tables = []
for _ in range(100):
    page = call(f"{base}/getTablesMirroringStatus",
                params={"continuationToken": token} if token else None)
    for table in page["data"]:
        tables_seen += 1
        print(table["sourceSchemaName"], table["sourceTableName"],
              table["status"], table.get("metrics"), table.get("error"))
        if table["status"] not in ("Initialized", "Snapshotting", "Replicating",
                                   "Reseeding", "Stopped", "Failed"):
            raise RuntimeError(f"Unexpected table status: {table['status']}")
        if table.get("error") or table["status"] in ("Failed", "Stopped"):
            failed_tables.append(table["sourceTableName"])
    token = page.get("continuationToken")
    if not token:
        break
    if token in seen_tokens:
        raise RuntimeError("Repeated table-status continuation token")
    seen_tokens.add(token)
else:
    raise RuntimeError("Table-status paging exceeded the lab's 100-page limit")
if not tables_seen:
    raise RuntimeError("No tables discovered yet; check files and poll again")
if failed_tables:
    raise RuntimeError(f"Tables need attention: {failed_tables}")
```

The script caps throttling retries and paging, and stops on unexpected states or table errors. It prints a current status snapshot, not proof that every file has been applied or is queryable. A missing `Retry-After` uses a 30-second delay; a malformed header fails rather than guessing.

In automation, replace the `input()` pause with your publisher's first run. A duplicate display name returns `ItemDisplayNameAlreadyInUse`, and the item's `properties.sqlEndpointProperties.provisioningStatus` shows whether the SQL analytics endpoint is ready. `metrics.processedRows` matches the portal's **Rows replicated**, which is not a row count; see [Troubleshooting Open Mirroring](41%20-%20Troubleshooting%20Open%20Mirroring.md). For pipelines, see [Deploying Mirrored Databases with CI/CD](../part-1-concepts/08%20-%20Deploying%20Mirrored%20Databases%20with%20CICD.md).

## Pinned requirements

Pin the versions you test, so that a scheduled publisher does not change underneath you. Save this as `requirements.txt` for the examples in this part (pyarrow 26 needs Python 3.11 or later):

```text
azure-identity==1.27.0               # Microsoft Entra tokens
azure-storage-file-datalake==12.26.1 # OneLake folders and files
pyarrow==26.0.1                      # Parquet files
requests==2.34.2                     # Fabric REST calls; the SDK's rename call
```

```bash
python -m pip install -r requirements.txt
```

Pin `pandas`, `openpyxl` (file examples) and `psycopg2-binary` (the PostgreSQL example in [Use Cases and Patterns](36%20-%20Use%20Cases%20and%20Patterns.md)) the same way. Publishers write Parquet or delimited text, never Delta logs: only Fabric writes to mirrored tables.

## Development tools

Use **Azure Storage Explorer** to browse landing-zone files, and **Postman** or **Bruno** to try REST calls. Query the SQL analytics endpoint with **SQL Server Management Studio**, **VS Code with the MSSQL extension** or **DBeaver**; [Azure Data Studio is retired](https://learn.microsoft.com/sql/tools/whats-happening-azure-data-studio?view=sql-server-ver17).

## The Open Mirroring Python SDK

Microsoft publishes the [Open Mirroring Python SDK](https://github.com/microsoft/fabric-toolbox/tree/main/tools/OpenMirroringPythonSDK) in the Fabric Toolbox: one MIT-licensed module, `openmirroring_operations.py`, with an `OpenMirroringClient` class and [best-effort support](https://github.com/microsoft/fabric-toolbox#support). The methods and gaps below refer to the [reviewed module at `b0183fb`](https://github.com/microsoft/fabric-toolbox/blob/b0183fb1841367fd0eaa4aae28949f7911ff4f05/tools/OpenMirroringPythonSDK/openmirroring_operations.py), not a promise about later revisions. There is no PyPI package; copy the module into your project. **Use it** to learn the OneLake calls or for a lab; **do not rely on it** for unattended delivery until you have dealt with the known gaps below.

The SDK creates table folders and `_metadata.json`, picks the next file name, uploads and renames, and prints Fabric's monitoring files. Everything else is yours: capturing changes and deletes, building valid Parquet, durable checkpoints, coordinating writers, and creating, starting and scheduling the mirror.

![The application supplies captured changes, valid Parquet and a durable batch journal; the SDK creates the folder and _metadata.json, picks the next file name, uploads a temporary file and renames it, printing rename errors instead of raising them.](../assets/diagrams/chapter-38/walkthrough-sdk-boundaries.png)

*Figure 40.2: What the SDK does, and what your application must supply. Editable source: [Excalidraw](../assets/diagrams/chapter-38/walkthrough-sdk-boundaries.excalidraw).*

### Methods

- `create_table(schema_name=None, table_name="", key_cols=[])` creates the table folder (`<schema>.schema/<table>` when you pass a schema) and a `_metadata.json` with `keyColumns`. It does not validate your data.
- `get_next_file_name(schema_name=None, table_name="")` returns the highest final `.parquet` number plus one, as a 20-digit name.
- `upload_data_file(schema_name=None, table_name="", local_file_path="")` reads the whole file into memory, uploads it under an underscore-prefixed name, then renames it with a REST call.
- `get_mirrored_database_status()` and `get_table_status(schema_name=None, table_name=None)` print `Monitoring/replicator.json` and `Monitoring/tables.json` and return nothing. To filter tables, pass both names.
- `remove_table(schema_name=None, table_name="", remove_schema_folder=False)` deletes the table folder, which drops the mirrored table. `remove_schema_folder=True` also deletes every table in that schema.

Pass arguments by keyword: a table name passed by position lands in `schema_name`.

### Try the SDK in a lab

Create an open mirrored database and give the service principal **Read and write** on it, as in [Quick Start: Your First Open Mirrored Table](37%20-%20Quick%20Start%20-%20Your%20First%20Open%20Mirrored%20Table.md). Copy the **Landing zone** URL from the item's home page; the client accepts it with or without a trailing `/`.

```python
import os
from pathlib import Path

import pyarrow as pa
import pyarrow.parquet as pq
from openmirroring_operations import OpenMirroringClient

def upload_checked(client, table_name, local_file_path, schema_name=None):
    """Lab-only check: a return or printed message is not proof of publication."""
    expected = Path(local_file_path).read_bytes()
    name = client.get_next_file_name(schema_name=schema_name, table_name=table_name)
    folder = f"{schema_name}.schema/{table_name}" if schema_name else table_name
    landing_zone = client.service_client.get_file_system_client("LandingZone")
    final = landing_zone.get_file_client(f"{folder}/{name}")
    if final.exists():
        raise FileExistsError(f"{name} already exists; do not overwrite it")
    client.upload_data_file(schema_name=schema_name, table_name=table_name,
                            local_file_path=local_file_path)
    if final.download_file().readall() != expected:
        raise RuntimeError(f"{name} does not match the intended batch")
    return name

client = OpenMirroringClient(
    client_id=os.environ["AZURE_CLIENT_ID"],
    client_secret=os.environ["AZURE_CLIENT_SECRET"],
    client_tenant=os.environ["AZURE_TENANT_ID"],
    host=os.environ["FABRIC_LANDING_ZONE_URL"],
)

landing_zone = client.service_client.get_file_system_client("LandingZone")
if landing_zone.get_directory_client("demo.schema/customers").exists():
    raise FileExistsError("Use a new table for this one-shot SDK lab")
client.create_table(
    schema_name="demo", table_name="customers", key_cols=["id"]
)

schema = pa.schema([
    pa.field("id", pa.int64(), nullable=False),
    pa.field("name", pa.string()),
])
snapshot = pa.Table.from_pylist([
    {"id": 1, "name": "Ada"},
    {"id": 2, "name": "Grace"},
], schema=schema)
pq.write_table(snapshot, "customers-initial.parquet")
upload_checked(client, "customers", "customers-initial.parquet", schema_name="demo")
```

Run this once against a new table; the folder guard refuses a rerun. Do not remove the guard or schedule just the upload cells: another marker-free snapshot inserts those rows again. After an error, stop rather than rerunning all cells as recovery. In the same lab session, send a full-row upsert and a key-based delete:

```python
change_schema = schema.append(
    pa.field("__rowMarker__", pa.int32(), nullable=False)
)
changes = pa.Table.from_pylist([
    {"id": 1, "name": "Ada Lovelace", "__rowMarker__": 4},
    {"id": 2, "name": None, "__rowMarker__": 2},
], schema=change_schema)
pq.write_table(changes, "customers-changes.parquet")
upload_checked(client, "customers", "customers-changes.parquet", schema_name="demo")
client.get_table_status(schema_name="demo", table_name="customers")
```

The change file keeps the full typed schema with `__rowMarker__` last: `4` upserts key 1 with a new name, and `2` deletes key 2 (non-key values can be null in a delete).

When the table shows `Replicating`, query the SQL analytics endpoint. The schema comes from the folder name, so the table is `[demo].[customers]`, not `[dbo].[customers]`:

```sql
SELECT id, name
FROM [demo].[customers];
```

Expect one row: `1`, `Ada Lovelace`. `upload_checked` raises on a missing or different final file instead of accepting the SDK's success message. That is publication verification, not ingestion acknowledgement. The lab shows the methods; it is not a crash-safe publisher, because it saves neither a durable batch assignment nor a source checkpoint, and it does not repair the SDK's unconditional rename.

### Known gaps

The reviewed SDK code has these gaps:

1. **A failed rename can look like success.** The rename helper prints HTTP errors instead of raising them, sets no timeout and has no destination `If-None-Match: *` guard, so it can report success with no final file or overwrite a conflicting path. The lab checks the final bytes, not existence alone. For unattended use, fix the rename to raise on failure and never overwrite; verify the same durably assigned batch before advancing a checkpoint. A pre-upload existence check is not a substitute for a conditional rename.

2. **File-name discovery is not reservation.** Two writers can pick the same name, and a crash between upload and checkpoint can republish a batch under a new name. Keep a durable batch-to-file assignment, as [Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md) describes.
3. **`create_table` does not check for an existing folder.** Call it once per table, after your own existence check; [The Landing-Zone Contract](38%20-%20The%20Landing-Zone%20Contract.md) explains why a recreated folder matters.
4. **The status methods only print.** Use the REST status calls in automation.
5. **There is no protocol validation.** Basic table-name and local-file checks do not validate Parquet or row markers. It does not write delimited-text metadata or set `LastUpdateTimeFileDetection`; it names any file `.parquet`, reads whole files into memory and supports only client secrets.

Report and follow SDK bugs in the [Fabric Toolbox issue tracker](https://github.com/microsoft/fabric-toolbox/issues).

## Samples and projects

The Toolbox's [Open Mirroring samples](https://github.com/microsoft/fabric-toolbox/tree/main/samples/open-mirroring) are proof-of-concept code. [Open-Source Project Profiles](42%20-%20Open-Source%20Project%20Profiles.md) describes them and the community projects, and [Choosing a Solution](43%20-%20Choosing%20a%20Solution.md) compares them.

## Further reading

- [Open Mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/open-mirroring)
- [Tutorial: Configure Microsoft Fabric open mirrored databases](https://learn.microsoft.com/fabric/mirroring/open-mirroring-tutorial)
- [Mirrored database item definition](https://learn.microsoft.com/rest/api/fabric/articles/item-management/definitions/mirrored-database-definition)
- [Create Mirrored Database API](https://learn.microsoft.com/rest/api/fabric/mirroreddatabase/items/create-mirrored-database)
- [Get Tables Mirroring Status API](https://learn.microsoft.com/rest/api/fabric/mirroreddatabase/mirroring/get-tables-mirroring-status)
- [OneLake access with APIs](https://learn.microsoft.com/fabric/onelake/onelake-access-api)
- [Open Mirroring Python SDK](https://github.com/microsoft/fabric-toolbox/tree/main/tools/OpenMirroringPythonSDK)
- [Fabric Toolbox issue tracker](https://github.com/microsoft/fabric-toolbox/issues)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 39: Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md) | **Next:** [Chapter 41: Troubleshooting Open Mirroring](41%20-%20Troubleshooting%20Open%20Mirroring.md)
