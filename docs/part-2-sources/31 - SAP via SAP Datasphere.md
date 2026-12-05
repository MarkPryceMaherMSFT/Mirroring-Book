# Chapter 31: SAP via SAP Datasphere

> **Part 2: Source Guides**
>
> **Purpose:** Set up and run SAP mirroring through SAP Datasphere and ADLS Gen2, with a clear split of work between the SAP team and the Fabric team.

**Part index:** [Chapters in Part 2](readme.md)

Mirroring for SAP uses SAP Datasphere to extract data from your SAP systems and land it as Parquet files in an Azure Data Lake Storage (ADLS) Gen2 container. Fabric then merges those files into Delta tables in OneLake, ready for the SQL analytics endpoint, Spark and Power BI. Choose this route when you use SAP Datasphere, or plan to, and want a continuously updated copy of SAP data in Fabric.

## At a glance

| Item | Detail |
| --- | --- |
| Status | [GA since March 2026](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/fabcon-and-sqlcon-2026-what%E2%80%99s-new-in-microsoft-onelake/5172235) |
| Mirroring type | Database mirroring |
| How data moves | Two legs: a Datasphere replication flow writes Parquet files to ADLS Gen2; Fabric reads them through a lakehouse shortcut into OneLake |
| Gateway | Not needed: Fabric reads the ADLS Gen2 container, never the SAP system |
| Publishing identity | No Open Mirroring publisher; Datasphere writes with its own ADLS credential and Fabric reads through a separate shortcut connection |
| Key limits | Initial and Delta or Initial Only load types; Parquet with Group Delta set to None; everything under the shortcut path is mirrored |
| Last verified | 5 December 2026 |

## How it works

SAP mirroring runs in two legs, each with its own owner and monitor:

1. **SAP to ADLS Gen2 (SAP team).** A Datasphere replication flow extracts an initial snapshot, then changes, from S/4HANA, ECC, BW/4HANA, BW or Datasphere itself. It writes Parquet files, one folder per source object, into a container you own. The flow's **Run Settings** decide how often changes land.
2. **ADLS Gen2 to OneLake (Fabric team).** A lakehouse shortcut points at the whole container. The Mirrored SAP item reads everything under that path and merges it into Delta tables, with a read-only SQL analytics endpoint on top.

![SAP source, Datasphere replication flow writing Parquet, ADLS Gen2 container, lakehouse shortcut, Fabric replication engine, OneLake Delta tables, then the SQL analytics endpoint, Spark and Power BI](../assets/diagrams/chapter-20/diagram-01.png)

*Figure 31.1: The two legs of SAP mirroring: Datasphere to ADLS Gen2, then Fabric to OneLake.*

Three rules follow:

- **You choose objects in Datasphere.** Fabric mirrors every folder under the path you give it, so give each mirror its own container or root folder.
- **Delay adds up.** End-to-end delay is the Datasphere delta interval plus Fabric pickup plus metadata sync, so a fast mirror cannot beat a slow upstream schedule.
- **Check upstream first.** A missing SAP authorisation or a stopped flow looks like "no new data" in Fabric, and nothing on the Fabric side can fix it.

### Choose the SAP route

Microsoft lists four SAP routes in [Overview and architecture of the SAP CDC capabilities](https://learn.microsoft.com/azure/data-factory/sap-change-data-capture-introduction-architecture). If you use Azure Data Factory's SAP CDC connector, note that SAP Note 3255746 blocks third-party calls to the ODP RFC API. Microsoft states that these routes are not affected.

| Route | How data moves | Use it when |
| --- | --- | --- |
| Mirrored SAP via Datasphere (this chapter) | Replication flow to ADLS Gen2, then Fabric mirroring | You use Datasphere with Premium Outbound Integration and want a continuously merged replica |
| Copy job with Microsoft's SAP ABAP add-on | Incremental copies without the ODP RFC API | You want scheduled copies without Datasphere |
| SAP-certified partner using Open Mirroring | Partner software writes change files to a landing zone | You prefer a partner such as AecorSoft, ASAPIO, dab, Simplement, SNP or Theobald |
| SAP Business Data Cloud Connect | Announced zero-copy sharing of SAP data products | No public Fabric setup path verified: see [SAP Business Data Cloud Connect for Microsoft Fabric](#sap-business-data-cloud-connect-for-microsoft-fabric) |

For partner options, see Microsoft's [Open mirroring partner ecosystem](https://learn.microsoft.com/fabric/mirroring/open-mirroring-partners-ecosystem) and [Choosing a Solution](../part-3-open-mirroring/43%20-%20Choosing%20a%20Solution.md).

## Before you start

### Agree the owner split

Agree who does what, and what each owner hands over, before anyone opens the Fabric wizard.

| Team | Owner | Prepares | Done when |
| --- | --- | --- | --- |
| SAP | Basis and security administrator | Release and support package, SAP Notes, technical user and authorisations, Cloud Connector for on-premises sources | Datasphere validates the source and lists the approved objects |
| SAP | Datasphere administrator | A space, rights to create connections and flows, capacity units for Premium Outbound Integration | Source and ADLS connections both validate |
| SAP | Application owner | The approved object list and a test process for a disposable business record | Initial files, then a test change, reach ADLS |
| Fabric | Azure storage administrator | ADLS Gen2 account with hierarchical namespace, a dedicated container, a writer identity for SAP and a reader identity for Fabric | The writer creates files; the reader lists and reads them |
| Fabric | Fabric administrator | Workspace and capacity, lakehouse, Mirrored SAP item and consumer access | Tables appear in **Mirroring Status** |

The ADLS container is the handover point: the SAP team owns everything until the files land, and the Fabric team owns everything after. If an Azure platform team owns storage, it joins the Fabric side. Use an F SKU capacity if the landing account is firewall-restricted; a trial capacity suits only a pilot against open storage.

### Check licensing and cost

- **SAP:** [Premium Outbound Integration](https://help.sap.com/docs/sap_datasphere/c8a54ee704e94e15926551293243fd1d/4e9c6acb5d6a43fa9a6471837399e71c.html) pricing applies. Datasphere writes to a non-SAP target such as ADLS Gen2 only after an administrator assigns capacity units to it. SAP meters the gigabytes each space sends out, shown as **Premium Outbound Volume Consumption** in Datasphere's [Capacities Monitoring](https://help.sap.com/docs/sap_datasphere/9f804b8efa8043539289f42f372c4862/ba3d05baac854171914c09d64bed7202.html) app.
- **Azure:** normal ADLS Gen2 storage and transaction charges apply to the landed files.
- **Fabric:** on provisioned capacity, core replication compute and ingress are free, and eligible storage is included up to the capacity's allowance. Queries use capacity at normal rates; see [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md).

Before a proof of concept, ask your SAP account team to price the initial load and a month of changes. Confirm that your licence permits extraction to an external target.

### Check objects, keys and delta support

Check every object with the Basis team:

- **Primary key.** Prefer keyed objects. SAP's [source matrix](https://help.sap.com/docs/SAP_DATASPHERE/c8a54ee704e94e15926551293243fd1d/3f70579c92434f4f88471bba2bd70893.html) allows keyless CDS and ODP with **Initial Only** to a Datasphere file space, and keyless ODP with **Initial and Delta** to a standard space. Those exceptions do not establish ADLS Gen2 support. Get SAP confirmation for the exact source, load type and external target. If using **Configure Schema**, keys must be unique, non-null and stable.
- **Extraction.** CDS views must be extraction-enabled (`@Analytics.dataExtraction.enabled: true`), C1-released and available in the connected system.
- **Deltas.** For ongoing changes, each object must support delta extraction. A successful initial load does not show this.
- **Route.** `CDS_EXTRACTION` is one source container. The [S/4HANA connection](https://help.sap.com/docs/SAP_DATASPHERE/be5967d099974c69b77f4549425ca4c0/a49a1e3cc50f4af89711d8306bdd8f26.html) also offers `SQL_SERVICE` and ODP routes, each with its own prerequisites. Record the route you choose.

## Network

No Fabric data gateway is involved: Fabric reads the landed files, never the SAP system. Plan each hop on its own.

| Hop | What to configure |
| --- | --- |
| SAP source to Datasphere | SAP Cloud Connector for on-premises sources (an SAP component, not a Fabric gateway) |
| Datasphere to ADLS Gen2 | For public routing, allow Datasphere's outbound IP addresses where the firewall requires it. For same-region Datasphere on Azure, see the subnet option in SAP Note 3405081. SAP also documents a dedicated Cloud Connector for storage without a public endpoint |
| ADLS Gen2 to Fabric | Public access, or [trusted workspace access](#firewall-restricted-landing-storage). ADLS shortcuts do not support managed private endpoints |
| Users to Fabric | [Tenant-level](https://learn.microsoft.com/fabric/security/security-private-links-overview#mirrored-database) and [workspace-level](https://learn.microsoft.com/fabric/security/security-workspace-level-private-links-support#mirrored-database-support) Private Link both support Mirrored SAP |
| Fabric outbound | Under [outbound access protection](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-mirrored-databases), add a [data connection rule](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-onelake#allowing-requests-to-external-locations) for the ADLS account |

SAP's [ADLS Gen2 connection prerequisites](https://help.sap.com/docs/SAP_DATASPHERE/be5967d099974c69b77f4549425ca4c0/cd06b3c5ab5147c0905e3fa8abd13eb1.html) explain the address and subnet options. For the Cloud Connector route, use a dedicated instance in your private network, map both the DFS and Blob endpoints (and the Microsoft token endpoint for OAuth 2.0), and enable **Use Cloud Connector** on the ADLS connection. This routes the Datasphere write, not the Fabric read. Fabric Private Link controls inbound access to Fabric; it does not make either storage hop private.

### Firewall-restricted landing storage

Trusted workspace access lets Fabric read a landing account that allows only selected networks or has public access disabled. It needs an F SKU capacity, and it stops working within an hour if the workspace moves to a trial capacity.

1. A workspace admin creates the workspace identity (**Workspace settings** › **Workspace identity**) and adds it as **Contributor** in **Manage access**.
2. A Contributor on the storage account adds a resource instance rule for the workspace, using the script below or an ARM template; the Azure portal cannot create it. The resource ID uses the all-zero subscription ID and the workspace GUID from the workspace URL.
3. Use a Microsoft Entra credential for the shortcut and keep its storage permissions. The workspace identity and resource instance rule let requests through the firewall; the shortcut's credential and data permissions authorise the read. A SAS or account key is not a trusted-workspace authentication option.
4. Prefer this rule to the trusted-service exception, which admits every workspace in your tenant that has a workspace identity.
5. If a Conditional Access policy for workload identities covers all service principals, exclude this workspace identity from it.

```powershell
$rule = @{
    ResourceGroupName = "<storage-resource-group>"
    Name              = "<storage-account>"
    TenantId          = "<tenant-id>"
    ResourceId        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourcegroups/Fabric/providers/Microsoft.Fabric/workspaces/<workspace-id>"
}
Add-AzStorageAccountNetworkRule @rule
```

The cmdlet adds the rule and keeps your existing network rules. Trusted workspace access does not work across tenants: for storage in another Microsoft Entra tenant, ADLS shortcuts support only a service principal or SAS.

## Set up

### Step 1: Prepare the SAP source

Owners: SAP Basis and Datasphere administrators. The source system and extraction route decide the preparation; no single grant script fits ECC, S/4HANA, BW and Datasphere. For S/4HANA on-premises with CDS extraction:

1. Check the release and support package against SAP's [S/4HANA and other ABAP sources for replication flows](https://help.sap.com/docs/SAP_DATASPHERE/c8a54ee704e94e15926551293243fd1d/3f70579c92434f4f88471bba2bd70893.html), and apply release-specific corrections through change control. That page points to SAP Note 3100673 for security requirements; some older releases also have TCI requirements.
2. Run SAP **Note Analyzer**, resolve missing notes, and run it again. Keep the output for support cases.
3. Create the technical user with the authorisations those notes name. Do not grant `SAP_ALL` to clear a validation error. Confirm the user can list and extract the approved objects, not just log on.
4. Set up SAP Cloud Connector, following [Prepare connectivity to SAP S/4HANA on-premise](https://help.sap.com/docs/SAP_DATASPHERE/9f804b8efa8043539289f42f372c4862/8de01dd25c1e443e8e2de7d2fbe1364d.html).
5. In Datasphere **Connections**, in the right space, create an **SAP S/4HANA On-Premise** connection with the server, client and system details. Enable Cloud Connector; the virtual host, port and logon type must match its mapping. Use the technical user's credentials, or the OAuth 2.0 client-credentials option with SAP's technical-user propagation configured. Select **Validate**.

For ECC, BW or another ABAP source, use the matching connection type and check which DMIS and ODP requirements apply in the source matrix. For the on-premises example, the SAP HANA Data Provisioning Agent and ABAP adapter instructions on the same help page are for remote tables, not these replication flows.

**Checkpoint:** stop if the connection fails or the approved objects are not listed, and fix the SAP side before you involve Fabric.

### Step 2: Prepare the landing container and its two identities

Owner: Azure storage administrator. Datasphere writes and Fabric reads, with different identities and different rights.

1. Create a storage account with hierarchical namespace enabled and a dedicated container. Record the DFS endpoint, `https://<storage-account>.dfs.core.windows.net`.
2. **Writer.** SAP's ADLS connection supports Shared Key, shared access signature (SAS) and OAuth 2.0. For OAuth client credentials (secret or X.509 certificate), register an application and scope **Storage Blob Data Contributor** to the dedicated container, because that role can also delete. Shared Key grants access to the whole account, not just the root path.
3. **Reader.** The simplest option is **Storage Blob Data Reader** for the shortcut's identity at storage-account scope. For narrower access, follow the [ADLS shortcut authorisation model](https://learn.microsoft.com/fabric/onelake/create-adls-shortcut#authorization): **Storage Blob Delegator** at account scope plus a container-level role or ACLs. With ACLs, grant read and execute on the landing folder, execute on each folder above it, and matching **default** entries so that folders Datasphere creates later stay readable.
4. Do not confuse Azure **Contributor**, which manages the account, with **Storage Blob Data Contributor**, which reads and writes data. Keep keys and secrets in connection credential fields only, never in scripts or runbooks.
5. In Datasphere **Connections**, create a **Microsoft Azure Data Lake Storage Gen2** connection. Enter the account name, a **Root Path** such as `/datasphere` (a slash and the container name) and the writer credentials, then select **Validate**.
6. For a firewall-restricted account, configure the [Datasphere route](#network) separately from [trusted workspace access](#firewall-restricted-landing-storage) for Fabric.

The [ADLS access control model](https://learn.microsoft.com/azure/storage/blobs/data-lake-storage-access-control-model) explains how roles and ACLs combine. ACLs cannot remove access that a broader data role already grants.

### Step 3: Build and run the replication flow

Owners: Datasphere administrator, with the SAP application owner.

1. In Datasphere **Data Builder**, create a **New Replication Flow**.
2. Select the source connection and container (for example `CDS_EXTRACTION`), then **Add Source Objects**. Start with a few objects the application owner can check.
3. Select the ADLS Gen2 target connection and container. Set **Group Delta by** to **None** and **File Type** to **Parquet** (Figure 31.2), and check any objects that use **Overwrite Target Settings at Object Level**.
4. In **Settings**, set each object's **Load Type** (Figure 31.3): **Initial and Delta** for continuous replication, or **Initial Only** for a one-time load. Mirroring does not support **Delta Only**, although the menu offers it.
5. Set **Run Settings**, which control how often changes land; they set the floor for end-to-end delay.
6. Deploy and run the flow, then check each object's status, not just the flow's.
7. Confirm that each object has a folder of Parquet files in the container. For **Initial and Delta**, ask the application owner for an approved test change and confirm that a new file arrives.

![Datasphere ADL Target Settings dialog with Group Delta by set to None and File Type set to Parquet](../assets/setup/chapter-20/datasphere-target-settings.png)

*Figure 31.2: Replication flow target settings for mirroring. Image: Microsoft, from [Tutorial: Configure Microsoft Fabric mirrored databases from SAP via SAP Datasphere](https://learn.microsoft.com/fabric/mirroring/sap-datasphere-tutorial), CC BY 4.0.*

![Replication flow Settings tab with the Load Type menu open on Initial and Delta; Initial Only and Delta Only are the other options](../assets/setup/chapter-20/datasphere-load-type.png)

*Figure 31.3: Choosing the load type for a source object. Image: Microsoft, from [Tutorial: Configure Microsoft Fabric mirrored databases from SAP via SAP Datasphere](https://learn.microsoft.com/fabric/mirroring/sap-datasphere-tutorial), CC BY 4.0.*

**Checkpoint:** initial files, and a delta where you need one, must reach ADLS before you continue. Never hand-edit generated files or delete the landing root to fix a schema mismatch.

### Step 4: Create the container-level shortcut

Owner: Fabric administrator.

1. Create or open a lakehouse in the workspace.
2. Under **Files**, select **New shortcut** › **Azure Data Lake Storage Gen2**, enter the DFS endpoint and use the reader connection.
3. Select the whole container, not an object folder (Figure 31.4), and create the shortcut.
4. Open a few object folders under the shortcut. This tests the shortcut's credential; browsing in the Azure portal under your own sign-in does not.

![Fabric New shortcut dialog for Azure Data Lake Storage Gen2 with the datasphere container ticked and its SAP object folders listed beneath it](../assets/setup/chapter-20/container-shortcut.png)

*Figure 31.4: Selecting the whole landing container for the shortcut. Image: Microsoft, from [Tutorial: Configure Microsoft Fabric mirrored databases from SAP via SAP Datasphere](https://learn.microsoft.com/fabric/mirroring/sap-datasphere-tutorial), CC BY 4.0.*

### Step 5: Create the Mirrored SAP item

1. Select **New item** › **Mirrored SAP**, then the lakehouse that holds the shortcut.
2. Select **Browse** and choose the root that holds the SAP data (Figure 31.5). If you type the path, leave out `Files/`: for a shortcut named `datasphere`, enter `datasphere`.
3. Select **Next**, name the mirrored database and select **Create mirrored database**.
4. Check each table in **Mirroring Status**. To add or drop objects later, change the flow, not the mirror.

![New mirrored SAP Choose data page with a folder picker open at the datasphere shortcut](../assets/setup/chapter-20/select-sap-path.png)

*Figure 31.5: Choosing the shortcut path in the Mirrored SAP wizard. Image: Microsoft, from [Tutorial: Configure Microsoft Fabric mirrored databases from SAP via SAP Datasphere](https://learn.microsoft.com/fabric/mirroring/sap-datasphere-tutorial), CC BY 4.0.*

## Verify

Prove the legs in order, so you know where a problem sits: object status in Datasphere, files in ADLS, tables in **Mirroring Status**, then data in the SQL analytics endpoint.

In the endpoint, list the names the mirror created, then count rows and spot-check a known business key against the SAP source view or extractor:

```sql
-- 1. Tables and columns created by the mirror
SELECT TABLE_SCHEMA, TABLE_NAME, COLUMN_NAME, DATA_TYPE
FROM INFORMATION_SCHEMA.COLUMNS
ORDER BY TABLE_SCHEMA, TABLE_NAME, ORDINAL_POSITION;

-- 2. Row count for one object (use the names from query 1)
SELECT COUNT_BIG(*) AS row_count
FROM [<schema>].[<table>];

-- 3. Spot-check a known business key
SELECT *
FROM [<schema>].[<table>]
WHERE [<key column>] = '<known key value>';
```

Compare counts at a common cut-off: an active source keeps changing, and replication metrics count operations, not rows.

Then run a change test through the application owner's approved process, never by writing to SAP tables. Create, change and, if the extractor supports deletes, delete a disposable record. Check each change in Datasphere and ADLS, then in Fabric, and note how long each leg took. If OneLake has a change that the SQL analytics endpoint lacks, check metadata sync: use `sys.dm_db_external_tables_log_status` on new metadata sync, or the endpoint's **Refresh** on either version. See [SQL analytics endpoint metadata sync](https://learn.microsoft.com/fabric/data-engineering/sql-analytics-endpoint-metadata-sync).

## Limits and data types

| Topic | What to plan for |
| --- | --- |
| Intermediary | Datasphere is required; Fabric reads only the Parquet files it lands. The extraction technology behind the flow is an SAP choice |
| Load types | Initial and Delta, or Initial Only |
| Target format | Parquet, with Group Delta set to None |
| Object selection | In Datasphere, with validated key definitions and source/target eligibility; Fabric mirrors everything under the shortcut path |
| Size | Up to 1,000 tables per mirrored database; throttling above 1 TB of change data a day |
| Paused capacity | Replication stops but storage is still billed; Datasphere keeps writing to ADLS |
| Data types | No published type mapping; check decimals, dates, units and currencies in your pilot |

## Operate

### Hand over

Record the SAP system and client, space, flow, objects and load types, ADLS root path, shortcut, mirrored item, credential owners and expiry dates, monitoring owners and observed delay. Keep secrets out of the record.

### Monitor both legs

**Mirroring Status** covers ADLS Gen2 to OneLake only; watch the SAP leg in Datasphere's flow monitor. When data is late, check the flow, ADLS, **Mirroring Status**, then capacity. For logs and alerts, see [Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md) and Microsoft's [mirrored database operation logs](https://learn.microsoft.com/fabric/mirroring/monitor-logs).

### Change objects and schemas

Adding or removing objects is a coordinated change to the flow and the storage. Removing a table from a mirror deletes its data from OneLake, so agree removals with the data owner. Do not add lifecycle rules or delete old folders until both teams understand the effect on ingestion and recovery. Try schema changes on a non-production flow first.

### Rotate credentials

The SAP technical user, the Datasphere writer credential and the shortcut's reader credential keep the route running. An expired SAS or secret on either leg stops new data, so record expiry dates and renew early. Update the reader credential on its existing connection in **Manage connections and gateways**.

### Secure and size the replica

SAP authorisations do not travel with the data. Set Fabric item, SQL and OneLake permissions before you share the mirror; see [Securing Mirrored Data](../part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md). Track Premium Outbound Integration volume in Datasphere and container growth in Azure. Scaling a capacity down shrinks the free mirroring storage allowance, and storage is billed while the capacity is paused.

## Troubleshoot

| Symptom or error text | Cause | Fix |
| --- | --- | --- |
| No new files in ADLS | Flow stopped or failing, or the source connection is invalid | Check the flow and each object in Datasphere |
| Datasphere ADLS connection fails to validate | Expired credential, missing storage permissions, or no network path from Datasphere | Check the writer credential and its storage access, then verify the configured [Datasphere route](#network) |
| Shortcut cannot list or read files (403) | Reader lacks a role or ACL, or the firewall blocks Fabric | Grant the reader role or ACLs; add the resource instance rule |
| Older object folders read, new ones do not | ACLs without default entries | Add default ACL entries, or use a container-level role |
| Files in ADLS but no tables in Fabric | Shortcut on an object folder, or a wrong path in the mirror | Shortcut the whole container; select the root without `Files/` |
| Tables fail to load | Files are not Parquet, or Group Delta is not None | Fix the target settings and object-level overrides |
| A table never changes after the first load | Load type is Initial Only | Use Initial and Delta |
| Data late before ADLS | Extraction backlog or a long Run Settings interval | Check the flow monitor and Run Settings |
| Data late after ADLS | Capacity paused or throttled | Check capacity, **Mirroring Status** and workspace monitoring |
| OneLake current, SQL analytics endpoint stale | Metadata sync lag | Check `sys.dm_db_external_tables_log_status` on new metadata sync; refresh the endpoint on either version |
| Trusted workspace access fails | Trial capacity, no resource instance rule, or Conditional Access | Use an F SKU; add the rule; exclude the workspace identity |

## SAP Business Data Cloud Connect for Microsoft Fabric

SAP and Microsoft [announced SAP Business Data Cloud (BDC) Connect for Microsoft Fabric](https://news.sap.com/2025/11/sap-bdc-connect-for-microsoft-fabric-business-insights-ai-innovation/) at Microsoft Ignite 2025. The announced design is bidirectional, zero-copy sharing: SAP BDC data products become accessible in OneLake, and data sets shared from OneLake become available in SAP BDC.

**Treat it as announced, not released.** The joint announcement targeted Q3 2026 and Microsoft's [SAP integration guidance](https://learn.microsoft.com/azure/data-factory/sap-change-data-capture-introduction-architecture) still says “later this year”. A later [SAP Community answer](https://community.sap.com/t5/data-and-ai-professionals-q-a/sap-bdc-connect-for-microsoft-fabric-ga/qaq-p/14469254) gives an end-of-Q1 2027 target, subject to change. Neither is evidence of availability, and there is no verified public Fabric setup guide.

BDC Connect is not a mirroring source, and there is no Mirrored SAP BDC item to create. Compared with this chapter's route:

| Aspect | Mirroring for SAP via Datasphere | BDC Connect for Microsoft Fabric |
| --- | --- | --- |
| What you integrate | SAP objects chosen in a replication flow | Governed SAP BDC data products, and OneLake data sets shared back |
| How data moves | Copied into ADLS Gen2, then merged into Delta tables | Shared without copying, in both directions |
| What you can set up | The released Datasphere-to-ADLS-to-Fabric route | No verified public process for provisioning the Fabric integration |

When you plan for it:

- **Bidirectional is not writeback.** It means two sharing directions, each with its own provider and consumer. It does not update SAP transactions or synchronise rows both ways.
- **Zero-copy is not free.** Preparing data products, querying them and moving data can still cost money on either side.
- **Test the semantics.** Check that calculations, hierarchies, currencies and authorisations arrive as you need; SAP permissions will not become Fabric permissions by themselves.
- **Do not guess the mechanism.** Until a guide ships, do not copy another partner's BDC Connect setup, such as Delta Sharing profiles, shortcuts or app registrations.

What to do now:

1. Use a route that works today; see [Choose the SAP route](#choose-the-sap-route).
2. Ask SAP and Microsoft five questions. Which sharing direction ships first? Which identity does Fabric use? Which regions and tenant pairings are supported? Which network path does the traffic take? What do SAP's terms let you do with shared data downstream?
3. Read SAP's terms on downstream use; Microsoft's [SAP integration guidance](https://learn.microsoft.com/azure/data-factory/sap-change-data-capture-introduction-architecture) asks you to.
4. Watch the [list of new features in Microsoft Fabric](https://learn.microsoft.com/fabric/fundamentals/whats-new) for the release.

## Further reading

- [Mirroring for SAP overview](https://learn.microsoft.com/fabric/mirroring/sap)
- [Tutorial: Configure Microsoft Fabric mirrored databases from SAP via SAP Datasphere](https://learn.microsoft.com/fabric/mirroring/sap-datasphere-tutorial)
- [Limitations in mirrored databases from SAP](https://learn.microsoft.com/fabric/mirroring/sap-limitations)
- [Create an Azure Data Lake Storage Gen2 shortcut](https://learn.microsoft.com/fabric/onelake/create-adls-shortcut)
- [Trusted workspace access](https://learn.microsoft.com/fabric/security/security-trusted-workspace-access)
- [Overview and architecture of the SAP CDC capabilities](https://learn.microsoft.com/azure/data-factory/sap-change-data-capture-introduction-architecture), which lists all of Microsoft's SAP routes
- [SAP: Microsoft Azure Data Lake Store Gen2 connections](https://help.sap.com/docs/SAP_DATASPHERE/be5967d099974c69b77f4549425ca4c0/cd06b3c5ab5147c0905e3fa8abd13eb1.html)
- [SAP: S/4HANA and other ABAP sources for replication flows](https://help.sap.com/docs/SAP_DATASPHERE/c8a54ee704e94e15926551293243fd1d/3f70579c92434f4f88471bba2bd70893.html)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 30: Azure Monitor](30%20-%20Azure%20Monitor.md) | **Next:** [Chapter 32: SharePoint List](32%20-%20SharePoint%20List.md)
