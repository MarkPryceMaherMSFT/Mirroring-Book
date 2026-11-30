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
