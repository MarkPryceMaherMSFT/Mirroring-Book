# Chapter 11: Cost and Capacity

> **Part 1: Concepts and Architecture**
>
> **Purpose:** Work out what mirroring costs, what stays free, and how to size and run a capacity so the bill holds no surprises.

**Part index:** [Chapters in Part 1](readme.md)

On provisioned Fabric capacity (F2 or higher), core mirroring compute is free and eligible replica storage is included up to a capacity-based allowance. You still pay for queries, extended capabilities, gateways and monitoring. On zero-provisioned F0 (Preview), [Microsoft bills core mirroring compute and storage](https://learn.microsoft.com/fabric/enterprise/on-demand-billing-meters-multipliers#mirroring-on-f0) even if no extended capabilities are enabled.

![1.00](../assets/diagrams/chapter-10/diagram-01.png)

*Figure 11.1: Included and billed work on provisioned capacity. F0 does not include free replication compute or a replica storage allowance.*

## Capacity and capacity units

Mirroring needs a capacity-backed workspace. F2 and higher provision compute in capacity units (CUs); F0 is on demand. Eligible Power BI Premium P capacities with Fabric enabled and Fabric trials also work for supported scenarios. A trial does not carry the purchased-SKU mirrored-storage allowance. Power BI Pro or Premium Per User licences alone are not enough.

| SKU   | Capacity units | Free mirrored storage |
| ----- | -------------- | --------------------- |
| F2    | 2              | 2 TB                  |
| F4    | 4              | 4 TB                  |
| F8    | 8              | 8 TB                  |
| F16   | 16             | 16 TB                 |
| F32   | 32             | 32 TB                 |
| F64   | 64             | 64 TB                 |
| F128  | 128            | 128 TB                |
| F256  | 256            | 256 TB                |
| F512  | 512            | 512 TB                |
| F1024 | 1,024          | 1,024 TB              |
| F2048 | 2,048          | 2,048 TB              |
| F4096 | 4,096          | 4,096 TB              |
| F8192 | 8,192          | 8,192 TB              |

The [licensing table](https://learn.microsoft.com/fabric/enterprise/licenses#capacity) maps P1–P5 to the compute sizes of F64–F1024; check the commercial entitlement for a legacy P capacity rather than treating that compute comparison as a storage grant. Use a running capacity to set up a mirror. If the capacity is paused or deleted, or a trial expires, replication stops.

## What is free

These are the provisioned-capacity rules, not the F0 rules.

* **Core replication compute.** The Fabric replication engine's work to copy and apply source changes does not consume your provisioned CUs. Source capture and a gateway can have their own costs.
* **Delta housekeeping.** Fabric writes the Delta tables, optimises their layout and runs VACUUM as part of replication. Downstream Spark jobs and direct OneLake requests are not free.
* **Mirrored storage.** You get 1 TB for every purchased CU, for mirroring only. The allowance belongs to the capacity and is shared by every mirror on it, not granted per mirror.

![1.00](../assets/diagrams/chapter-10/walkthrough-shared-replica-allowance.png)

*Figure 11.2: The storage allowance belongs to the capacity, not to each mirror. Editable source:* *[Excalidraw](../assets/diagrams/chapter-10/walkthrough-shared-replica-allowance.excalidraw).*

Integrations that look like mirroring do not inherit the allowance:

* **Dataverse Link to Fabric**: its replica uses Dataverse database capacity, and Fabric queries are extra. See [Dataverse Link to Fabric](../part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md).
* **Catalog federation** (Azure Databricks, Dremio, AWS Glue, Google Lakehouse Runtime Catalog, Azure Monitor): data stays in the source's storage, so you pay the source's storage, request and egress charges plus Fabric queries. See [Catalog Federation: Mirroring Metadata, Not Data](../part-2-sources/25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md).
* **Dynamics 365 Business Central**: Business Central charges no extra fee for mirroring, and its open mirrored database follows the normal rules in this chapter. See [Dynamics 365 Business Central](../part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md).
* **Fabric HorizonDB**: no rates or allowances are published while it is in preview. See [Fabric HorizonDB](../part-2-sources/21%20-%20Fabric%20HorizonDB.md).

## What you pay for

* **Provisioned capacity**, whenever it runs, even though core replication does not use its CUs.
* **Storage above the allowance**, at the OneLake storage rate. F0 storage is billed from the first byte.
* **Replica storage while a provisioned capacity is paused.** The mirrored-storage allowance no longer applies while paused. Replication stops, but the files remain.
* **Queries.** The SQL analytics endpoint, Power BI and Spark use capacity like any other workload. Direct OneLake requests are billed as OneLake transactions.
* **Extended capabilities**: change data feed and Mirroring Views (see [Extended Capabilities](10%20-%20Extended%20Capabilities.md)).
* **VNet data gateway uptime** (below).
* **Monitoring and downstream work**, such as workspace monitoring, alerts, Copy jobs and notebooks.

### Separate storage, transactions and workload compute

An included terabyte covers the **replica at rest**, not every operation against it. Core mirroring writes, compaction and vacuum are part of the managed replication work above. Data preview during setup, direct OneLake reads or writes by your tools, and downstream query or notebook work can still consume capacity. Fabric workloads can also issue OneLake requests during background processing; use the [transaction meters](https://learn.microsoft.com/fabric/onelake/onelake-consumption#transactions) and the Capacity Metrics app to distinguish those requests from replication. When investigating cost, measure setup, steady replication and reader activity separately.

### Worked example: storage above the allowance

For an illustrative calculation, use 1,024 GB per TB. An F8 capacity includes 8 TB of eligible mirrored storage. If its mirrors hold 10 TB, the other 2 TB is 2,048 GB. At an assumed rate of $0.023 per GB per month, that is about $47 a month. This is not a quote: verify units, regional rates and currency on [Microsoft Fabric pricing](https://azure.microsoft.com/pricing/details/microsoft-fabric/).

Pausing changes the sum. Storage is billed while the capacity is paused, so pausing this F8 for a month bills all 10 TB (10,240 GB): about $236.

### VNet data gateway uptime

A VNet data gateway uses 4 CUs for each member while it runs, busy or idle. One member running for an hour uses 4 CU-hours; two members use 8. The gateway starts at the first query or connection test and pauses after an idle timeout, which is 30 minutes by default and at most 24 hours.

If the workload keeps a member running all day, budget 4 × 24 = 96 CU-hours per member, half of an F8's 192 CU-hours a day. A cluster can have up to 11 members. After an auto-pause, allow roughly two to three minutes for the gateway to become available. For provisioned Fabric capacity Microsoft recommends F8 or larger. [Gateway autoscaling](https://learn.microsoft.com/data-integration/vnet/auto-scale-vnet) can change how many members run; budget from active node uptime, not just the configured maximum.

### On-demand billing

On-demand billing lets you move some work off the capacity's shared CUs and pay per use. It is in preview. On an F2 or larger capacity you turn on individual billing categories, which makes it a hybrid capacity. An F0 capacity has no provisioned CUs and bills every supported category on demand.

Four categories matter for mirroring: **Mirroring** (core compute on F0 plus extended-capability compute), **Data Warehouse** (SQL analytics endpoint queries), **VNet data gateway** (uptime) and **OneLake** (OneLake operations). On-demand usage is not smoothed. Each operation maps to a meter with a multiplier against regional pay-as-you-go CU-hour pricing; do not apply the multiplier again to a Retail Prices API rate that already includes it.

Core and extended mirroring on F0 use **Mirror Replication Premium** in the [meter mappings](https://learn.microsoft.com/fabric/enterprise/on-demand-billing-meters-multipliers#mirroring-on-f0). A hybrid F2-or-higher capacity retains the provisioned free-core and eligible-storage rules. If you switch from provisioned capacity to F0, budget for both the core compute and the stored replica.

Category spend limits normally reject new work after a rolling 24-hour threshold, but in-progress work continues and checks are delayed. They are not hard bill caps, and the current [limitations](https://learn.microsoft.com/fabric/enterprise/on-demand-billing#considerations-and-limitations) say these limits are **not enforced for VNet data gateway operations**. Storage is billed separately from those compute limits.

## Source-side and network costs

* **Source load.** CDC, logical replication or a change feed runs on the source and can add CPU, I/O and storage there. Each source chapter covers its own overhead.
* **Egress.** The source's cloud provider may charge for data that leaves its region.
* **On-premises data gateway.** You run, and pay for, its machines. The VNet data gateway uses Fabric capacity instead.

## Plan capacity

* **Add up mirrored storage across the capacity** and compare it with the allowance before you choose a SKU.
* **Check storage before you scale down.** The allowance shrinks with the capacity, so scaling down, for example overnight, can start storage charges.
* **Watch retention and change data feed.** Every day of `retentionInDays` keeps more old files, and change data feed adds change files. Portal-created mirrors default to 1 day and API-created ones to 7, so set it deliberately (see [Automating Mirroring with the REST API](07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md)).
* **Track growth** in the Capacity Metrics app. It reports storage and CU use for the whole capacity, across every workload.
* **Move heavy queries to another capacity** where it helps. A consumer workspace there can read mirrored data through shortcuts: shortcut transactions bill the consumer's capacity, and storage bills the capacity that hosts the mirror.
* **Turn on extended capabilities only where a consumer needs them.**
* **Treat a trial as an evaluation.** When it expires, mirroring stops unless you move the workspace to capacity. Do not size the paid rollout from the trial's storage entitlement.

## Further reading

* [Cost of mirroring](https://learn.microsoft.com/fabric/mirroring/overview#cost-of-mirroring)
* [Microsoft Fabric pricing](https://azure.microsoft.com/pricing/details/microsoft-fabric/)
* [Understand Microsoft Fabric licenses](https://learn.microsoft.com/fabric/enterprise/licenses)
* [On-demand billing in Microsoft Fabric](https://learn.microsoft.com/fabric/enterprise/on-demand-billing)
* [OneLake consumption](https://learn.microsoft.com/fabric/onelake/onelake-consumption)
* [VNet data gateway capacity consumption](https://learn.microsoft.com/data-integration/vnet/data-gateway-business-model)
* [VNet data gateway high availability and load balancing](https://learn.microsoft.com/data-integration/vnet/high-availability-load-balancing)
* [Changes to Fabric capacity (troubleshooting)](https://learn.microsoft.com/fabric/mirroring/troubleshooting#changes-to-fabric-capacity)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 10: Extended Capabilities](10%20-%20Extended%20Capabilities.md) | **Next:** [Chapter 12: The SQL Server Family: Shared Setup and Comparison](../part-2-sources/12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md)
