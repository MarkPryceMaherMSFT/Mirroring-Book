# Chapter 35: What Open Mirroring Is and When to Use It

> **Part 3: Open Mirroring**
>
> **Purpose:** Understand the Open Mirroring contract, who does what, and when Open Mirroring is the right way to bring data into Fabric.

**Part index:** [Chapters in Part 3](readme.md)

Open Mirroring is the Fabric interface for custom and partner-built replication. Your application writes change files to a landing zone in OneLake, and Fabric merges them into Delta tables that are ready to query. Open Mirroring is generally available.

Use it when no native connector covers your source, or when you need control over what is replicated, when it arrives and how it is shaped. A product can also be the publisher: [Dynamics 365 Business Central](../part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md) writes to an Open Mirroring destination, so nobody has to write an extractor.

## How the contract works

![Your application extracts changes, formats them as Parquet and metadata files, authenticates with Microsoft Entra ID and writes to OneLake; Fabric detects the files, processes them into Delta tables and serves the SQL analytics endpoint, Spark and Power BI](../assets/diagrams/chapter-32/diagram-01.png)

*Figure 35.1: The Open Mirroring contract: your application publishes files; Fabric turns them into tables.*

Any application can publish if it can:

1. Authenticate with Microsoft Entra ID.
2. Write files to OneLake through the ADLS Gen2 API.
3. Follow [The Landing-Zone Contract](38%20-%20The%20Landing-Zone%20Contract.md).

"Open" describes the interface, not the licence of any publisher. [Choosing a Solution](43%20-%20Choosing%20a%20Solution.md) compares licences, existing projects and partner products.

Fabric applies the changes you deliver; it never reads your source. The "CDC Processing" label in Microsoft's diagram means Fabric merging your files.

![A mirrored database item holds a landing zone; an arrow labelled CDC Processing turns its files into tables](../assets/setup/chapter-02/open-mirroring-file-to-table-flow.png)

*Figure 35.2: Landing-zone files become tables inside the mirrored database. Image: Microsoft, from [Open mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/open-mirroring), CC BY 4.0.*

## Who does what

| Area | Your publisher | Fabric |
| --- | --- | --- |
| Source | Holds the credentials and network route | Never connects to it |
| Capture | Captures every insert, update and delete | Applies the rows it receives |
| Snapshot | Picks a cut-over point so that no change is lost | Nothing |
| Order | Keeps source order, with one writer per table | Applies files in number order, rows top to bottom |
| Delivery | Writes valid files under gap-free names, via a temporary name and a rename | Detects new files |
| Recovery | Durably records each batch's source range, content identity and file number; verifies before retrying | Keeps the latest processed file as a reference, not a publisher checkpoint |
| Checkpoint | Advances only the contiguous source prefix whose files are confirmed published and recorded | Does not track or acknowledge your source position |
| Schema | Rebuilds a table after a breaking change | Adds new columns; stops a table on a type change |
| Processing | Nothing | Merges files into Delta tables; deletes processed files after seven days |
| Monitoring | Watches extraction and publication | Reports status for each table |

The full list of publisher duties is the checklist in [Building a Reliable Publisher](39%20-%20Building%20a%20Reliable%20Publisher.md).

Publication means a complete file is visible to Fabric, not that Fabric has applied it or that SQL can already query it. Keep source capture, publication and query visibility separate when monitoring a publisher.

## When to use it

- Sources with no native connector, such as Db2, Teradata, Sybase or custom application databases.
- Custom change capture: event sourcing, audit tables or soft deletes.
- Databases in other clouds, such as AWS RDS or Google Cloud SQL, and SaaS APIs such as Salesforce or ServiceNow.
- ISV products that deliver data to their customers' Fabric.
- CSV files, or Excel workbooks converted to Parquet.
- Keyed device data, such as the latest state of each device.

[Use Cases and Patterns](36%20-%20Use%20Cases%20and%20Patterns.md) works through five of these.

## When not to use it

- **A native connector covers your source** (see [Appendix A: Supported Sources, Which Chapter, and Glossary](../appendix/source-matrix.md)). Fabric then owns capture and recovery, and you host nothing.
- **The data is append-only telemetry.** Real-Time Intelligence is built for this: an eventstream lands events in an eventhouse. Choose Open Mirroring when rows are keyed and updated, or when consumers need a mirrored database.
- **Nobody can run a publisher.** Someone must host, monitor and recover it for as long as the mirror exists.
- **A partner product already covers the source.** Check the [open mirroring partner ecosystem](https://learn.microsoft.com/fabric/mirroring/open-mirroring-partners-ecosystem) first.

## What you get after ingestion

The tables support the same analytics as any mirrored database: the read-only SQL analytics endpoint (with cross-database queries in the same workspace), Power BI Direct Lake, Spark, and any engine that reads Delta tables from OneLake; see [Using Mirrored Data](../part-1-concepts/09%20-%20Using%20Mirrored%20Data.md). There is no latency guarantee: freshness depends on how often you publish and on Fabric's processing, so measure it.

## Security and permissions

Give the publisher's identity the mirrored database's **Read and write** permission and nothing more; it covers writing to the landing zone and changing the item's settings. Use a workspace role such as Contributor only if the same identity also creates items. Publish only to `Files/LandingZone`, never to the managed `Tables` area.

Who can *read* the tables is a different decision: see [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md).

## Cost

| Cost | What to expect |
| --- | --- |
| Core replication compute | Free on provisioned Fabric capacity; billed on F0 |
| OneLake replica storage | Eligible storage is included up to 1 TB per provisioned capacity unit (an F64 gets 64 TB); billed above that, while paused, and on F0 |
| Publisher compute | Yours, wherever it runs, including notebooks |
| Egress | Can apply when the source is in another cloud or region |
| Queries and OneLake requests | Use capacity at normal rates |

On provisioned capacity, replication stops while the capacity is paused, and scaling down shrinks the storage allowance. See [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md) for the separate F0 billing rules. To keep costs down, batch rows into fewer, larger files, prefer Parquet to CSV, and use watermarks so that you never re-send unchanged data.

## Further reading

- [Open mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/open-mirroring)
- [Open mirroring FAQ](https://learn.microsoft.com/fabric/mirroring/open-mirroring-faq)
- [Best practices for open mirroring in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/open-mirroring-best-practices)
- [Share and manage permissions](https://learn.microsoft.com/fabric/mirroring/share-and-manage-permissions)
- [Cost of mirroring](https://learn.microsoft.com/fabric/mirroring/overview#cost-of-mirroring)
- [What is Real-Time Intelligence?](https://learn.microsoft.com/fabric/real-time-intelligence/overview)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 34: Dynamics 365 Business Central](../part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md) | **Next:** [Chapter 36: Use Cases and Patterns](36%20-%20Use%20Cases%20and%20Patterns.md)
