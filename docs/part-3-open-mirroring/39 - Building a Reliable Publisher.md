# Chapter 39: Building a Reliable Publisher

> **Part 3: Open Mirroring**
>
> **Purpose:** Define the capture, durable state and publication rules a reliable publisher needs, and illustrate atomic publication and verification of one assigned batch.

**Part index:** [Chapters in Part 3](readme.md)

Fabric applies whatever files you publish, in order; everything else is the publisher's job. This chapter lists those duties, then shows a helper for atomic publication and verification. The helper is not a complete crash-safe publisher: it relies on your durable batch journal, source checkpoint and single-writer coordination.

## Publisher responsibilities checklist

| # | Responsibility | What it means |
| --- | --- | --- |
| 1 | Consistent start | Retain changes from the snapshot point onwards; publish the snapshot, then the changes after it |
| 2 | Deletes | Capture hard deletes (log-based CDC, change tracking or a key diff); keep soft-deleted rows until published |
| 3 | One writer per table | One coordinated publisher owns each table's file sequence |
| 4 | Row order | Write rows in commit order |
| 5 | Gap-free numbers | Start at 1 and add one per file; never skip, reuse or go back, even after a restart |
| 6 | Durable assignment | Before uploading, save the batch's source range, its bytes or hash, and its file number; listing the folder never reserves a number |
| 7 | Atomic publication | Upload under a `_` name, then rename to the final name without overwriting |
| 8 | Verify before retry | Check the assigned path and publication history: identical means published, confirmed unpublished means retry, different or unknown means stop |
| 9 | Checkpoint last | Advance only the contiguous source prefix whose assigned files are confirmed published and recorded, across every affected table |
| 10 | Bounded retries | Back off, honour `Retry-After`, cap the attempts and alert at the cap |
| 11 | Idempotency | Upserts do not make replays safe, and marker `0` never deduplicates |
| 12 | Keys and schema | Fix keys before the first change file; classify schema changes and rebuild for breaking ones |
| 13 | Folders once | Create a table folder only after an `exists()` check; re-creating it reloads the table |
| 14 | Monitoring | Track the source position, the last published file and Fabric's table status |

Items 6 to 9 are the publish cycle, and their order matters: save the assignment, publish the file, mark it published, then advance the watermark. If the publisher crashes, resume at the first incomplete step for the *same* batch and file number. Fabric does not track your source position; your publisher must.

[The Landing-Zone Contract](38%20-%20The%20Landing-Zone%20Contract.md) defines the file rules behind items 4, 5, 7, 12 and 13. Before production, run the acceptance exercises in [Choosing a Solution](43%20-%20Choosing%20a%20Solution.md).

## Capturing changes

Publish a full snapshot first, then the changes after the last published position. A full-table query followed by a separate CDC start can miss changes in between, so start retaining changes first. Keep the watermark in durable storage, such as Azure Blob Storage, Azure SQL Database or a lakehouse table:

| Watermark | Example | Watch for |
| --- | --- | --- |
| Timestamp column | `updated_at >= '2024-11-01 10:00:00'` | Needs a tie-breaker, late-commit handling and its own delete capture |
| Increasing ID | `id > 12345` | Append-only sources only; allocation order is not commit order |
| Log sequence number | LSN from SQL Server CDC | Precise, but needs CDC access |
| API delta token | Microsoft Graph delta token | Save the final delta token, not the page links in between |

## Publishing a file exactly once

This helper publishes, or confirms, one batch whose assignment the caller has already saved durably. It assumes one publisher, sequential names, at most one outstanding batch per table, and an existing, unchanged folder and valid `_metadata.json`. Do not publish a later file until this assignment is recorded as published and its source checkpoint is saved; that preserves Fabric's latest-file reference during recovery.

The caller must already have checked the payload's keys, schema and marker semantics against `_metadata.json`. Reading the Parquet in this helper checks readability, not the whole landing-zone contract.

```python
import io

import pyarrow.parquet as pq
from azure.core import MatchConditions
from azure.core.exceptions import ResourceNotFoundError
from azure.storage.filedatalake import DataLakeServiceClient

def upload_to_landing_zone(
    workspace_id: str,
    database_id: str,
    table_name: str,
    payload: bytes,
    sequence: int,
    credential
):
    """Publish or verify one durably assigned, immutable Parquet batch."""
    if not isinstance(sequence, int) or isinstance(sequence, bool):
        raise ValueError("Sequence must be an integer")
    if not 1 <= sequence < 10**20:
        raise ValueError("Sequence must be positive and at most 20 digits")
    if (not table_name or table_name.startswith("_")
            or table_name in (".", "..")
            or "/" in table_name or "\\" in table_name):
        raise ValueError("Use one table name in the default schema")
    # Reading the complete file detects invalid Parquet before publication.
    data = pq.read_table(io.BytesIO(payload))
    endpoint = "https://onelake.dfs.fabric.microsoft.com"
    service_client = DataLakeServiceClient(
        account_url=endpoint,
        credential=credential
    )

    fs_client = service_client.get_file_system_client(workspace_id)
    base_path = f"{database_id}/Files/LandingZone/{table_name}"
    dir_client = fs_client.get_directory_client(base_path)
    dir_client.get_file_client("_metadata.json").get_file_properties()

    final_name = f"{sequence:020d}.parquet"
    final_client = dir_client.get_file_client(final_name)
    try:
        existing = final_client.download_file().readall()
    except ResourceNotFoundError:
        existing = None
    if existing is not None:
        if existing != payload:
            raise ValueError("Final path contains a different batch; reconcile it")
        return final_name

    temp_name = f"_{final_name}"
    temp_client = dir_client.get_file_client(temp_name)
    temp_client.upload_data(payload, overwrite=True)

    # IfMissing sends If-None-Match: *, so the rename never overwrites a final path.
    temp_client.rename_file(
        f"{workspace_id}/{base_path}/{final_name}",
        match_condition=MatchConditions.IfMissing,
    )

    print(f"Uploaded {data.num_rows} rows as {final_name}")
    return final_name
```

The ADLS Gen2 rename overwrites its destination by default; with `MatchConditions.IfMissing`, it fails if the final name exists. Test that once in your tenant before you rely on it. For a regional or private host, change `endpoint` (see [Networking](#networking)).

On a timeout or conflict, call the helper again with the same assignment: it returns if the identical file is there and stops if the name holds a different batch. Never advance the watermark after a failed or ambiguous upload. For large batches, compare the downloaded content's hash with the trusted hash in your journal instead of retaining both byte arrays.

The helper itself does not save an assignment, mark it published or acknowledge the source. The caller must persist those steps in order. Source acknowledgement is safe only for the contiguous published prefix, not for all extracted or buffered rows.

After a crash, reconcile your assignments with the table folder. Fabric keeps the latest processed file there, but the highest visible number plus one is not a safe next number, and an empty folder never means "start again at 1". If later files were published, the folder was replaced or state was lost, a missing path can mean already processed and cleaned up: do not call this helper blindly. Check the journal and retained processed-file folders, or stop and plan a full reload when history cannot be proved. Repairing a rejected file is the separate procedure in [Troubleshooting Open Mirroring](41%20-%20Troubleshooting%20Open%20Mirroring.md).

## Starting and monitoring

An item created in the portal is already running. An item created through the REST API waits in the `Initialized` state: create its table folders, `_metadata.json` files and initial data files, then call `startMirroring` and poll `getMirroringStatus` until it returns `Running`.

```http
POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/mirroredDatabases/{mirroredDatabaseId}/startMirroring
POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/mirroredDatabases/{mirroredDatabaseId}/getMirroringStatus
POST https://api.fabric.microsoft.com/v1/workspaces/{workspaceId}/mirroredDatabases/{mirroredDatabaseId}/getTablesMirroringStatus
```

These calls need a token for `https://api.fabric.microsoft.com/.default`, and a service principal needs the tenant setting **Service principals can call Fabric public APIs**. A start returns HTTP 200 before any table has loaded. Follow `continuationToken` pages and honour `Retry-After` on HTTP 429. [Tools, SDK and APIs](40%20-%20Tools%2C%20SDK%20and%20APIs.md) has the full reference and a create-start-poll script. Never stop and restart a running mirror as a fix; [Troubleshooting Open Mirroring](41%20-%20Troubleshooting%20Open%20Mirroring.md) explains why.

### Three progress signals

Track all three signals, and alert when the gaps between them grow:

| Signal | Where it lives | What it tells you |
| --- | --- | --- |
| Source position | Your checkpoint store: watermark, LSN, change-stream token or Kafka offset | Where extraction resumes |
| Last published file | Your assignment journal | Which batches Fabric can see |
| Table status | `getTablesMirroringStatus`: `status`, `metrics.lastSyncDateTime` and `error` | Fabric's aggregate processing progress and any table error |

`Running`, a recent sync time and operation counts are not per-file acknowledgements or proof of query visibility. Reconcile expected keys and values after ingestion. `lastSyncLatencyInSeconds` is omitted when the source commit time is unknown, so measure lag from your own publish times. For history and alerts, see [Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md).

## Lessons from public projects

The projects in [Open-Source Project Profiles](42%20-%20Open-Source%20Project%20Profiles.md) repeat two mistakes worth naming:

- **A saved checkpoint can still be wrong.** Saving offsets while rows sit only in memory is not durable delivery. A shared checkpoint, such as a Kafka partition offset, must cover a contiguous published prefix across every affected table.
- **Code can lag the contract.** Some projects put the marker first, publish straight to final names, or re-create tables without waiting for the old one to disappear. Treat [The Landing-Zone Contract](38%20-%20The%20Landing-Zone%20Contract.md) as the reference.

## Networking

Open Mirroring has no source connection, so no on-premises or VNet data gateway is involved. The publisher's host needs its own route to the source, HTTPS to OneLake, and HTTPS to `api.fabric.microsoft.com` if it manages the item. Pick the OneLake host to suit your network:

| Situation | Host to use |
| --- | --- |
| Default | `onelake.dfs.fabric.microsoft.com` |
| Data residency | `<region>-onelake.dfs.fabric.microsoft.com`, for the region of the workspace's capacity |
| Workspace private endpoint | The workspace FQDN, `<workspace-id>.z<xy>.dfs.fabric.microsoft.com` |

With [tenant-level Private Link](https://learn.microsoft.com/fabric/security/security-private-links-overview#mirrored-database) blocking public access, the publisher must reach OneLake through the approved private endpoint; with [workspace-level Private Link](https://learn.microsoft.com/fabric/security/security-workspace-level-private-links-support#mirrored-database-support), it must use the workspace FQDN. A publisher outside Fabric also needs the tenant setting **Users can access data stored in OneLake with apps external to Fabric**. Partner products can bring their own agents and network needs; [Appendix B: Data Gateway Reference](../appendix/gateway-reference.md) compares the native connectors.

## Further reading

- [Best practices for open mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/open-mirroring-best-practices)
- [Connecting to Microsoft OneLake](https://learn.microsoft.com/fabric/onelake/onelake-access-api)
- [Path - Create (ADLS Gen2 create and rename)](https://learn.microsoft.com/rest/api/storageservices/datalakestoragegen2/path/create)
- [Mirroring - Get Tables Mirroring Status](https://learn.microsoft.com/rest/api/fabric/mirroreddatabase/mirroring/get-tables-mirroring-status)
- [OneLake tenant settings](https://learn.microsoft.com/fabric/admin/service-admin-portal-onelake)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 38: The Landing-Zone Contract](38%20-%20The%20Landing-Zone%20Contract.md) | **Next:** [Chapter 40: Tools, SDK and APIs](40%20-%20Tools%2C%20SDK%20and%20APIs.md)
