# Chapter 37: Quick Start: Your First Open Mirrored Table

> **Part 3: Open Mirroring**
>
> **Purpose:** Create an open mirrored database, prove it with a no-code upload, then publish a snapshot, an update and a delete with a small Python script.

**Part index:** [Chapters in Part 3](readme.md)

This chapter gets one table working from end to end. It leaves out what a production publisher needs; [Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md) adds that.

## Before you start

- A workspace on a running Fabric capacity. A paused or deleted capacity stops replication.
- Permission to create items in that workspace.
- Python 3 with three packages ([Tools, SDK and APIs](40%20-%20Tools%2C%20SDK%20and%20APIs.md) lists current versions to pin):

```bash
python -m pip install azure-identity azure-storage-file-datalake pyarrow
```

## Step 1: Create the open mirrored database

1. In your workspace, open the **Create** hub.
2. Select the **Mirrored Database** card.
3. Enter a name, such as `MyOpenMirror`, and select **Create**.

Fabric provisions a landing zone and an empty SQL analytics endpoint. An item created in the portal is ready at once; there is nothing to start. On its Home page, copy the **Landing zone** URL from the details section:

```text
https://onelake.dfs.fabric.microsoft.com/<workspace-id>/<mirrored-database-id>/Files/LandingZone/
```

Use this URL, not the SQL analytics endpoint or a lakehouse URL. Both GUIDs also appear in the browser's address bar. In [OneLake URL syntax](https://learn.microsoft.com/fabric/onelake/onelake-access-api#uri-syntax), use either both GUIDs with no item-type suffix or both names with the item-type suffix; don't mix the two formats. In an ADLS SDK, the workspace is the file system and the path starts with the mirrored item. Do not prepend an Azure storage account or repeat the item segment.

![Mirrored database Home page: the toolbar has Stop replication and Upload files buttons, and the details panel shows the mirrored database ID and the Landing zone URL, each with a copy button](../assets/setup/chapter-33/microsoft-landing-zone-url.png)

*Figure 37.1: The Upload files button and the Landing zone URL on the item's Home page. Image: Microsoft, from [Tutorial: Configure Microsoft Fabric open mirrored databases](https://learn.microsoft.com/fabric/mirroring/open-mirroring-tutorial), CC BY 4.0.*

For an independent check, attach the copied URL to [Azure Storage Explorer](https://learn.microsoft.com/fabric/onelake/onelake-azure-storage-explorer) as an **ADLS Gen2 container or directory** with OAuth. In the **open** mirror, browse the publisher's schema and table folders and check the assigned file name and `_metadata.json`. Fabric can clean up processed files: an absent file alone doesn't tell you whether it never arrived or has already been processed. Check **Replication status** and then query the Delta or SQL table. Use Storage Explorer to inspect, not to repair the mirror by deleting files.

## Step 2: Run the no-code smoke test

Prove the item works before you write code. Save these lines as `00000000000000000001.csv`, because uploaded files must follow the landing-zone naming rules:

```text
id,name
1,Ada
2,Grace
```

1. On the item's Home page, select **Upload files** and upload the file.
2. On **Preview data**, check the rows, enter `smoke_test` as the table name, set `id` as the primary key column, and select **Create table**.
3. After a few minutes, select **Replication status** in the Explorer. The table appears with its row count and any errors.

If this works, the item and capacity can process these files with your portal identity. It does not prove that a different publisher identity, network route or later file is valid.

## Step 3: Choose an identity

The script authenticates with `DefaultAzureCredential`, which accepts either identity:

- **Your own account, for a lab.** Run `az login`; your workspace role already lets you write to the landing zone.
- **A service principal, for anything unattended.** Register an app in Microsoft Entra ID with a client secret kept out of your code. Give it **Read and write** on the mirrored database, or the workspace Contributor role, and set `AZURE_TENANT_ID`, `AZURE_CLIENT_ID` and `AZURE_CLIENT_SECRET`.

Pass the credential object, not a token, so that the storage SDK can fetch and refresh Storage-audience tokens, the only kind OneLake accepts. Scripts outside Fabric also need the tenant setting **Users can access data stored in OneLake with apps external to Fabric**.

## Step 4: Publish with Python

The script:

1. Requires a new `customers` folder, then creates it and a `_metadata.json` that declares `id` as the key. It refuses an existing folder, even if empty: this lab cannot recover its sequence after a partial run.
2. Publishes file 1, a two-row snapshot without `__rowMarker__`.
3. Publishes file 2: an upsert (marker `4`) that renames Ada and a delete (marker `2`) for Grace, with the marker as the last column.
4. Checks the typed rows, uploads each file under a `_` name, which Fabric ignores, then renames it without overwriting. Any validation, upload or rename error stops the script.

```python
"""Open Mirroring hello world: a snapshot, then an upsert and a delete, for one table.

Set LANDING_ZONE_URL to the mirrored database's Landing zone URL; use a new table.
"""
import io
import json
import os
from urllib.parse import urlparse

import pyarrow as pa
import pyarrow.parquet as pq
from azure.core import MatchConditions
from azure.identity import DefaultAzureCredential
from azure.storage.filedatalake import DataLakeServiceClient

TABLE = "customers"
schema = pa.schema([
    pa.field("id", pa.int64(), nullable=False),
    pa.field("name", pa.string()),
])


def publish(folder, destination, rows, sequence, file_schema):
    if type(sequence) is not int or not 1 <= sequence < 10**20:
        raise ValueError("Sequence must be a positive integer of at most 20 digits")
    if not isinstance(rows, list):
        raise TypeError("Pass a list of complete row dictionaries")
    if any(set(row) != set(file_schema.names) for row in rows):
        raise ValueError("Rows must contain exactly the declared columns")
    data = pa.Table.from_pylist(rows, schema=file_schema)
    data.validate(full=True)
    if any(data.column(field.name).null_count
           for field in file_schema if not field.nullable):
        raise ValueError("Required columns must not contain nulls")
    if "__rowMarker__" in file_schema.names:
        if file_schema.names[-1] != "__rowMarker__":
            raise ValueError("The row marker must be the last column")
        if not pa.types.is_integer(file_schema.field("__rowMarker__").type):
            raise ValueError("The row marker must have an integer type")
        if any(value not in (0, 1, 2, 4)
               for value in data.column("__rowMarker__").to_pylist()):
            raise ValueError("Invalid row marker")
    buffer = io.BytesIO()
    pq.write_table(data, buffer)
    name = f"{sequence:020d}.parquet"
    temp = folder.get_file_client(f"_{name}")  # Fabric ignores names that start with _
    temp.upload_data(buffer.getvalue(), overwrite=False)
    temp.rename_file(f"{destination}/{name}",
                     match_condition=MatchConditions.IfMissing)


def main():
    url = urlparse(os.environ["LANDING_ZONE_URL"])
    parts = url.path.strip("/").split("/")
    if (url.scheme != "https" or not url.hostname
            or not url.hostname.endswith(".dfs.fabric.microsoft.com")
            or url.username or url.password or url.query or url.fragment
            or url.port not in (None, 443)
            or len(parts) != 4 or not all(parts)
            or parts[2:] != ["Files", "LandingZone"]):
        raise ValueError("Use the copied HTTPS OneLake Landing zone URL")
    if (not TABLE or TABLE.startswith("_") or TABLE in (".", "..")
            or "/" in TABLE or "\\" in TABLE):
        raise ValueError("Use one visible table name in the default schema")
    workspace, zone = parts[0], "/".join(parts[1:])
    credential = DefaultAzureCredential()
    service = DataLakeServiceClient(f"https://{url.netloc}", credential=credential)
    folder = service.get_file_system_client(workspace).get_directory_client(
        f"{zone}/{TABLE}"
    )
    if folder.exists():
        raise FileExistsError("This one-shot lab needs a new table; change TABLE")
    folder.create_directory()
    folder.get_file_client("_metadata.json").upload_data(
        json.dumps({"keyColumns": ["id"]}), overwrite=False
    )
    destination = f"{workspace}/{zone}/{TABLE}"
    # File 1: the initial snapshot, with no row marker.
    publish(folder, destination,
            [{"id": 1, "name": "Ada"}, {"id": 2, "name": "Grace"}], 1, schema)
    # File 2: a full-row upsert and a key-based delete, with the marker last.
    changes = schema.append(pa.field("__rowMarker__", pa.int32(), nullable=False))
    publish(folder, destination,
            [{"id": 1, "name": "Ada Lovelace", "__rowMarker__": 4},
             {"id": 2, "name": None, "__rowMarker__": 2}], 2, changes)
    print(f"Published two files for {TABLE}; wait for replication, then query.")


if __name__ == "__main__":
    main()
```

Run it once, with the URL you copied:

```bash
export LANDING_ZONE_URL="https://onelake.dfs.fabric.microsoft.com/<workspace-id>/<mirrored-database-id>/Files/LandingZone/"
python hello_world.py
```

The script is also in the book's repository as [hello_world.py](../../samples/open-mirroring/hello_world.py). It hard-codes file numbers 1 and 2, so run it once per new table; to repeat the exercise, change `TABLE`. After a failed or interrupted run, do not delete or reuse the old folder as an automatic retry. This is a bounded smoke test, with no durable batch journal, source checkpoint or crash recovery.

## Step 5: Verify the result

In the Explorer, select **Replication status** and wait until `customers` shows **Running**. Then run this in the SQL analytics endpoint:

```sql
SELECT id, name FROM [MyOpenMirror].[dbo].[customers];
```

You should see one row, `1` and `Ada Lovelace`; Grace has gone. Tables at the root of the landing zone are in the `dbo` schema.

**Rows replicated** counts operations, not rows, so do not compare it with your query. If the table shows **Failed** or stays empty, read its error and check that both files arrived; [Troubleshooting Open Mirroring](41%20-%20Troubleshooting%20Open%20Mirroring.md) covers both.

## Alternative: the Open Mirroring Python SDK

Microsoft's [Open Mirroring Python SDK](https://github.com/microsoft/fabric-toolbox/tree/main/tools/OpenMirroringPythonSDK) wraps the same steps: `create_table` writes the folder and `_metadata.json`, and `upload_data_file` uploads under a temporary name and renames. There is no PyPI package, so copy `openmirroring_operations.py` into your project, and use the service principal from Step 3. With `schema_name="demo"`, the table lands in a `demo.schema` folder and appears as `[demo].[customers]`. [Tools, SDK and APIs](40%20-%20Tools%2C%20SDK%20and%20APIs.md) covers the SDK and what it leaves to you.

## Next steps

The script has no checkpoint, no retry logic and fixed file numbers. Before you point a publisher at real data, read [The Landing-Zone Contract](38%20-%20The%20Landing-Zone%20Contract.md) and work through the checklist in [Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md).

## Further reading

- [Tutorial: Configure Microsoft Fabric open mirrored databases](https://learn.microsoft.com/fabric/mirroring/open-mirroring-tutorial)
- [Open mirroring landing zone requirements and format](https://learn.microsoft.com/fabric/mirroring/open-mirroring-landing-zone-format)
- [Connecting to Microsoft OneLake](https://learn.microsoft.com/fabric/onelake/onelake-access-api)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 36: Use Cases and Patterns](36%20-%20Use%20Cases%20and%20Patterns.md) | **Next:** [Chapter 38: The Landing-Zone Contract](38%20-%20The%20Landing-Zone%20Contract.md)
