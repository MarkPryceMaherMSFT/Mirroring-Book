# Changelog

This page records documentation reviews, product-status changes, and material corrections. The chapters focus on how Fabric Mirroring works and how to use it. For the current source matrix, see [Appendix A](docs/appendix/source-matrix.md).

Microsoft Learn remains the authoritative source for current product availability, limits, and licensing.

Entries from the drafting period use the chapter numbers of their time; their links lead to the current chapter files. [About the First Edition](docs/whats-new.md) maps draft chapter numbers to the first edition.

## 5 December 2026 (Technical Corrections)

- Clarified [mirroring costs](docs/part-1-concepts/11%20-%20Cost%20and%20Capacity.md#on-demand-billing): F0 bills core replication compute and replica storage; the included storage allowance applies to eligible replicas on provisioned capacity.
- Distinguished [tenant- and workspace-level Private Link support](docs/appendix/gateway-reference.md) and clarified how Azure SQL Database publishes to a workspace with restricted inbound access.
- Updated [monitoring](docs/part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md) and [REST API](docs/part-1-concepts/07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md) guidance. The health example checks reported errors and table status rather than treating a running mirror as proof that the data is current.
- Refreshed selected source guides and retained caveats where public docs disagree. These corrections are based on public documentation, not live tenant testing.

## 4 December 2026 (Practical Mirroring Guidance)

- Added [endpoint and workspace MD Sync assessment](docs/part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md#assess-one-endpoint-or-a-workspace), targeted refresh with per-table results, and a trace from the source commit to the SQL or Power BI consumer.
- Expanded [view-only sharing](docs/part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md#share-a-view-without-sharing-the-base-table), Delta history and time travel, and the distinction between change feeds and comparisons of two retained snapshots.
- Added the [rowstore copy pattern for columnstore tables](docs/part-2-sources/17%20-%20SQL%20Database%20in%20Fabric.md#publish-results-from-a-columnstore-table) and expanded the Snowflake, SharePoint, workbook, Synapse and landing-zone examples.

## 30 November 2026 (Foreword and Manuscript Cleanup)

Added [Wee Hyong Tok's foreword](docs/foreword.md) to the first edition. Removed forwarding pages for draft chapter paths and unused draft artwork; the [chapter map](docs/whats-new.md#old-to-new-chapter-map) shows where each topic moved.

## 27 November 2026 (First Edition Preparation)

Reworked the 49-chapter working draft into the first edition's 43 chapters and two appendices, with documentation corrections, source-family chapters and consolidated Open Mirroring guidance. Removed research notes and repeated caveats from the reading text. [About the First Edition](docs/whats-new.md) lists the corrections and maps draft chapters to the first edition.

### Structure

- Part 1 gains [Securing Mirrored Data](docs/part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md), built from the security sections of the old anatomy and usage chapters.
- Part 2 is grouped by source family, with two new shared chapters: [The SQL Server Family: Shared Setup and Comparison](docs/part-2-sources/12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md) and [Catalog Federation: Mirroring Metadata, Not Data](docs/part-2-sources/25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md). Every source chapter follows one template with an At a glance table.
- SAP Business Data Cloud Connect is now a section of [SAP via SAP Datasphere](docs/part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md), and Cosmos DB in Microsoft Fabric joins [Azure Cosmos DB and Cosmos DB in Fabric](docs/part-2-sources/24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md).
- Part 3 has nine chapters instead of 17, including a new [Quick Start](docs/part-3-open-mirroring/37%20-%20Quick%20Start%20-%20Your%20First%20Open%20Mirrored%20Table.md) and a single chapter of [Open-Source Project Profiles](docs/part-3-open-mirroring/42%20-%20Open-Source%20Project%20Profiles.md).
- Chapter files retain numbered, descriptive titles in the new part folders.

### Technical corrections

The full list is under [Corrections](docs/whats-new.md#corrections). The main ones:

- SQL database in Fabric: choose tables with **Configure Replication**; mirroring can be paused but not turned off.
- Dataverse Link to Fabric: move existing links with **Migrate now** and fix connections with **Update connection**; never unlink and relink.
- Dynamics 365 Business Central: online version 29.1 or later, no extra fee, five-minute default export interval.
- Snowflake: service-user key pairs or documented Microsoft Entra ID user SSO; service users cannot use passwords, and broader enforcement is account-specific.
- Oracle: the ARCHIVELOG steps in the right order, and a pre-check for unsupported types.
- PostgreSQL and MySQL: unsupported types and the plain `numeric` scale problem, with pre-check queries.
- Azure SQL Database: Microsoft Entra server logins are generally available.
- SQL analytics endpoint: the new metadata sync is no longer in preview.
- Tenant settings: **Service principals can call Fabric public APIs** replaces the retired name.
- Oracle and SAP Datasphere mirroring became generally available in March 2026.

### Editorial changes

- Product status appears once per chapter, in the At a glance table, and once for every source in [Appendix A](docs/appendix/source-matrix.md).
- New practical material: pre-check queries, probe tables, error-to-fix tables, KQL monitoring queries, a worked storage cost example, REST, CI/CD and Terraform examples, and an Open Mirroring quick start.
- Shared scripts are in the repository under `samples/`.
- Original high-quality illustrations, editable sources and the exact author-provided retention screenshot are preserved; reconstructed image paths were reconciled to their proper sources.
- Five original diagrams were revised for current Dataverse migration, Business Central version/field eligibility, and Snowflake staging/recovery guidance. The source register records their origins.
- Author-confirmation prompts and the placeholder foreword were left out. The signed foreword was added on 30 November.

## 25 November 2026 (Delta Retention Screenshot)

Added the author-provided Fabric settings screenshot to [Delta Table Retention and VACUUM in Section 4.1](docs/part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) as **Figure 4.1a**. The surrounding instructions identify **Retention threshold > Apply** and distinguish the separate CDF checkbox. The image is stored locally, unchanged, with author attribution and a [source record](CREDITS.md).

## 18 November 2026 (Public Documentation Contract Review)

Reviewed the [Mirroring documentation](https://learn.microsoft.com/fabric/mirroring/) after the Ignite announcement sweep, comparing implementation guidance with the **then-current 49-chapter draft**. This review distinguishes an actual changed requirement from a previously documented behaviour, an editorial update timestamp, and a release announcement. It does not imply a live source/Fabric deployment.

### Shared Implementation and Operational Findings

| Documentation checked | Result and book treatment |
| --- | --- |
| [Landing page](https://learn.microsoft.com/fabric/mirroring/), [overview](https://learn.microsoft.com/fabric/mirroring/overview), and get-started guidance | The landing/source tables still omit some newer documented integrations and retain older lifecycle labels. Absence from that table is not proof of unavailability; generic Power Query/Get data navigation is not a native Mirroring connector or transformation contract. Source-specific guides and the dated release-status distinctions remain authoritative for their scope. |
| [Mirrored-catalog/Snowflake database OAP](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-mirrored-catalogs-snowflake-database) and [connection-rule setup](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-allow-list-connector), updated 11 November | Added the **Preview** catalog-provider type-level allow/block rules, lack of endpoint exceptions, catalog-only rule requirement, and the separate Snowflake database-item exception semantics to Section 4.5 and the network appendix. Public source/storage requirements remain; the rule does not create private connectivity. |
| [Create Mirrored Database API](https://learn.microsoft.com/rest/api/fabric/mirroreddatabase/items/create-mirrored-database), updated 17 November | Chapter 6 now describes optional top-level `folderId` and `sensitivityLabelSettings`, separate from `mirroring.json`. Kept 201 creation, identity/permission checks, and endpoint readiness separate; a label failure is not a reason to silently retry unlabelled. |
| [REST definition](https://learn.microsoft.com/rest/api/fabric/articles/item-management/definitions/mirrored-database-definition), [update API](https://learn.microsoft.com/rest/api/fabric/mirroreddatabase/items/update-mirrored-database-definition), and [Mirroring REST guide](https://learn.microsoft.com/fabric/mirroring/mirrored-database-rest-api) | Existing payload, `mountedTables`, retention, source identity, replacement semantics, and LRO guidance remain valid. Clarified the discrepancy between state-gated REST source/connection changes and the portal troubleshooting statement that source switching requires a new mirror. No unrestricted source-switch or parent-HorizonDB API is inferred. |
| [Troubleshooting](https://learn.microsoft.com/fabric/mirroring/troubleshooting), [monitoring](https://learn.microsoft.com/fabric/mirroring/monitor), and [operation-log schema](https://learn.microsoft.com/fabric/mirroring/monitor-logs) | Chapter 5 distinguishes capacity **Resume replication** from a stop/start reseed, explicit-selection versus Mirror all source-drop behaviour, empty SQL schemas, and scoped limit messages. Item ownership replacement is not the same operation as changing connection ownership. Portal counters/API states and `ReplicatorBatchLatency` seconds were rechecked without changing their meaning. |
| [Sharing](https://learn.microsoft.com/fabric/mirroring/share-and-manage-permissions) and [Mirroring CI/CD](https://learn.microsoft.com/fabric/mirroring/mirrored-database-cicd) | Preserved publisher Read/Write grants, separate reader/security modes, definition-only Git representation, explicit start after deployment, and lack of child SQL-object transport in this contract. The newer Warehouse CI/CD announcement does not silently remove these restrictions. |
| [Extended capabilities](https://learn.microsoft.com/fabric/mirroring/extended-capabilities), [CDF](https://learn.microsoft.com/fabric/mirroring/extended-capabilities-delta-change-data-feed), [views](https://learn.microsoft.com/fabric/mirroring/extended-capabilities-views), and [billing](https://learn.microsoft.com/fabric/mirroring/extended-capabilities-billing) | Reconfirmed GA/leftover-Preview wording, Snowflake-only 12-hour view materialisation, Lakehouse-shortcut CDF reading, and workload-based unified metering. Chapter 9 now explicitly reconciles broad “free storage/SQL endpoint” wording with capacity-limited replica storage, query charges, and the documented full-mirror CDF billing scope. |
| [Open Mirroring](https://learn.microsoft.com/fabric/mirroring/open-mirroring), [tutorial](https://learn.microsoft.com/fabric/mirroring/open-mirroring-tutorial), [landing format](https://learn.microsoft.com/fabric/mirroring/open-mirroring-landing-zone-format), [FAQ](https://learn.microsoft.com/fabric/mirroring/open-mirroring-faq), and [best practices](https://learn.microsoft.com/fabric/mirroring/open-mirroring-best-practices) | No incompatible file-protocol change was found: atomic immutable publication, file/row ordering, keys/markers, targeted rebuilds, and Parquet versus delimited-text boundaries remain. Chapter 38 adds the documented typed-key verification/candidate-hash/deletion-vector performance explanation without presenting a new latency SLA. |
| [Fabric HorizonDB overview](https://learn.microsoft.com/fabric/database/horizondb/overview) | Reconfirmed Public Preview, creator-only PostgreSQL connections, and separate asynchronous mirroring/federation/Copy job paths. The preceding Ignite review's narrower implementation contract remains; no Azure GA, capacity entitlement, or continuous-sync setup is imported by analogy. |

### Source and Application Findings

| Chapters | Material correction or retained boundary |
| --- | --- |
| 11-12: Azure SQL Database / SQL MI | Added the [6 November Azure SQL NSP Preview procedure](https://learn.microsoft.com/fabric/mirroring/azure-sql-database-how-to-data-security#network-security-perimeter-preview), including source-side ingress/egress, actual OneLake destination FQDN, scoped transition mode, and errors 22651/22652. SQL MI is explicitly outside this recipe. The new security guide's `destination_fqdn` claim still exceeds the linked stored-procedure reference. |
| 23-25: SQL Server / Fabric SQL database | The current CDC versus SQL2025 Arc/change-feed and automatic Fabric SQL contracts did not require a further chapter rewrite in this pass. Existing gateway, full-text, source-start/stop, and announced event-streaming discrepancies remain visible. |
| 18: Azure PostgreSQL | The [tutorial](https://learn.microsoft.com/fabric/mirroring/azure-database-postgresql-tutorial) and [limitations](https://learn.microsoft.com/fabric/mirroring/azure-database-postgresql-limitations) updated **5 November** no longer require server-wide `CREATEDB`/`CREATEROLE` on the mirror login. Removed those two privileges from the sample, retaining `LOGIN`, `REPLICATION`, `azure_cdc_admin`, database `CREATE`, and table ownership. The Azure source-preparation sample still requests the broader roles; that discrepancy is explicit rather than resolved by granting unnecessary privilege. |
| 20: SAP via Datasphere | Corrected the upstream [ABAP source-object matrix](https://help.sap.com/docs/SAP_DATASPHERE/c8a54ee704e94e15926551293243fd1d/3f70579c92434f4f88471bba2bd70893.html) interpretation: keyless Initial Only/file-space and Initial-and-Delta/standard-space allowances do not establish keyless support for the external ADLS Gen2 target. Retained the Fabric Parquet/Group Delta/load-type requirements and source-owner validation. |
| 13, 16-17, 19, 21: Cosmos DB, BigQuery, Oracle, MySQL, SharePoint | Rechecked current limitation and setup branches without a further substantive chapter rewrite: Cosmos NoSQL/backup/write-region and unresolved TTL/network guidance; BigQuery change history, unenforced keys and backoff; Oracle LogMiner/OPDG/client/key constraints; MySQL 8.0/primary-key/UAMI/HA/gateway exclusions; and SharePoint's row-replica/document-shortcut distinction. Generic summaries do not replace these source-specific contracts. |
| 14-15, 22, 26-27, 30: Catalogs and Snowflake | Updated the four-provider Preview OAP rules, native Snowflake database-item versus replicated/shortcut routes, Databricks runtime/external-metadata/storage-role/file-event requirements, catalog-commit/Spark and FILE-column restrictions, and Iceberg reader compatibility. The 17 November federation GA announcement still conflicts with Preview source guides. Current Databricks pipeline/partner guides still exclude Fabric/MV/streaming reads despite the Fabric announcement/tutorial support; this is a current support conflict, not a resolved historical footnote. |
| 28: Dataverse Link | The [setup guide updated 16 November](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-to-data-platform) requires the **setup user** to have Capacity Contributor or capacity administrator access even for an existing capacity-backed workspace; Workspace Admin alone is insufficient. Separated its stale new-link SQL metadata Preview wording from the general engine/migration contract, and added the `ModifiedOn`/`SinkModifiedOn` cascading-change and initial-load latency caveats. Source-profile low-latency upgrade remains a separate operation. |
| 29: SAP BDC Connect | Current [SAP provisioning](https://help.sap.com/docs/business-data-cloud/administering-sap-business-data-cloud/provisioning-sap-bdc-connect), consumer-access and Microsoft integration guidance still do not establish a released Fabric setup. SAP's Enforce Private Link table is specifically for Snowflake on AWS, not Fabric. Retained readiness-only classification and historical attributed planning; the older SAP Community answer returned 403 during recheck. |
| 31: Business Central | The five core administration pages updated **6 November** now consistently describe production-ready **Preview**. Replaced the custom app/secret/SPA flow with Microsoft's **Dynamics 365 Business Central Fabric Export** application and tenant-local service principal; corrected compatible-extension requirements, async setup versus Start, read-only status fields, eligible-table/package counting, documented **Reset table**, and monitoring errors hidden among zero-change rows. |
| 31: Business Central APIs and cost wording | The [monitoring page](https://learn.microsoft.com/dynamics365/business-central/admin-monitor-fabric-export) publishes read-only `microsoft` / `fabric` / `v1.0` entity sets `fabricExportRuns` and `fabricExportDetails`; details do not expose run ID, so no API join/full route/writable action is invented. The separate developer link still returns 404, but that no longer justifies omitting the verified monitoring contract. The FAQ states that Business Central does not charge an extra fee for mirroring. Updated shared status, version, setup and cost summaries accordingly. |

## 18 November 2026 (Ignite and 30-Day Announcement Review)

**Snapshot: 18 November 2026. Announcement window: 19 October-18 November 2026.** This review concerns changes relevant to Mirroring, its source integrations, and the Fabric services needed to secure, operate, and consume mirrored data. It does not turn unrelated report-visual or application-development announcements into Mirroring features. The supplied starting points are the [November feature summary](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/fabric-november-2026-feature-summary/5414311) and the [Fabric Updates Blog](https://community.fabric.microsoft.com/category/fabricupdatesblogs/blog/fbc_fabricupdatesblogs).

**Coverage:** screened **55 posts dated 19 October-17 November**, reading relevant article bodies or scoped sections in **44 posts**. Category pages 1-5 were inspected in Recent posts order, crossing the lower boundary from 19 October to 15 October. No 18 November post was listed at inspection. Eleven event-promotion, recognition, visual-design, or unrelated agent-tooling posts were excluded after screening. Direct HTTP fetches often returned 403, but the ordinary signed-out public browser rendered the category, pagination, and relevant bodies; material findings below are not search-snippet-only claims.

### Source, Sharing, and Interoperability Coverage

| Published | Announcement and verified scope | Included in this edition |
| --- | --- | --- |
| 3 November | [Databricks materialized views/streaming tables](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/announcing-support-for-materialized-views-and-streaming-tables-in-mirrored-azure/5377928): newly supported objects in the existing catalog item, with external-metadata/pipeline prerequisites. | [Chapter 14](docs/part-2-sources/26%20-%20Azure%20Databricks%20Unity%20Catalog.md); dated older source-guide contradiction remains a compatibility check, not the sole support classification. |
| 5 November; reiterated 17 November | [Databricks native OneLake storage](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/use-onelake-as-native-storage-for-azure-databricks/5377939): **Fabric GA / Databricks Public Preview**, special storage-item roles, and catalog-commit/Spark restrictions. | Chapter 14 and Section 4.5. Workspace roles alone do not grant this storage item's data access. |
| 17 November | [OneLake catalog federation GA](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/onelake-the-unified-foundation-for-data-context-governance-and-ai/5423035) names Azure Monitor, Dremio, AWS Glue, Google runtime catalog, and CONNECT by AVEVA. | Chapters **15, 26, 27, 30**, Chapter 2, and the appendix now record **GA-announced / source guides still Preview**. AVEVA remains a named integration without a verified source-specific setup contract, not an invented database connector. |
| 4 November | [Salesforce Data 360 shortcuts](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/salesforce-data-360-integration-with-onelake-preview/5384626), **Preview**: supported shared DLOs only; source DLO filters are not honoured. | Chapter 2 and Section 4.6; no new native database-replication chapter inferred. |
| 4 November; expanded 17 November | [IQ Share](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/share-data-and-context-across-organizations-with-iq-share-preview/5378764), **Preview**: whole-item cross-tenant shares produce read-only OneLake Mirrored Items. | Section 4.6 and Chapter 8. Source OneLake policies do not carry through this preview; current docs require expiry and an intermediate consumer Lakehouse. |
| 4 November; GA claim 17 November | [OneLake table APIs](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/onelake-table-apis-now-with-iceberg-writes-plus-richer-table-metadata-preview/5391262): native Iceberg read/write with credential vending is **GA-announced**; additional descriptions/tags API is separately **Preview**. | Chapter 8. No commits through shortcuts/virtual Iceberg over Delta; additional-metadata POST replaces existing metadata and can affect a shortcut target. Not mirrored-table writeback. |
| 29 October | [lakeFS shortcuts](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/access-versioned-lakefs-data-from-microsoft-fabric-with-microsoft-onelake-shortc/5377386) and [Sail/LakeSail](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/bringing-rust-native-spark-compatibility-to-microsoft-onelake-with-sail-and-lake/5377595): external versioned-storage/engine patterns, not native replication releases. | [Chapter 35](docs/part-3-open-mirroring/40%20-%20Tools%2C%20SDK%20and%20APIs.md). The reviewed lakeFS configuration is read-only; a branch reference and an immutable commit have different freshness semantics. |
| 21 October | [Incremental object migration](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/incrementally-migrate-and-re-migrate-database-objects-with-migration-assistant-f/5376060) and [Teradata Migration Assistant](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/simplify-teradata-migrations-with-fabric-migration-assistant-preview/5376058), **Preview schema/code migration**; data loading remains separate. | Chapter 35 method-selection comparison, not continuous row synchronisation or new Mirroring sources. |
| 3 and 5 November | [Snowflake/Databricks integration strategy](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/modernize-data-integration-strategy-with-microsoft-fabric-when-using-snowflake-a/5377581) and [medallion security](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/securing-and-governing-your-medallion-layers-in-fabric-data-warehouse/5377539). | Architectural guidance checked against the existing source/storage/SQL security distinctions; no separate new lifecycle claim inferred. |
| 17 November | Fabric HorizonDB **Public Preview** versus Azure HorizonDB **GA**; mirroring, federation, and reverse ETL are different paths. | New **Chapter 32**, detailed below. |

### Operations, Governance, and Consumer Coverage

| Published | Announcement and lifecycle | Included boundary or action |
| --- | --- | --- |
| 17 November | [New SQL endpoint metadata sync GA; existing-endpoint migration Preview](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/fabric-data-warehouse-at-ignite-built-for-ai-era-analytics/5414274). | [Section 4.4](docs/part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md): status, preflight, upgrade, LRO results, partial success/retry, and final table/security validation. Ordinary `refreshMetadata` still requires no architecture upgrade. |
| 27 October | [On-premises gateway October release](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/on-premises-data-gateway-october-2026-release/5376557): **3000.338**, Power Query engine **2.159.229**, connection-test setting preservation, and service-start diagnostics. | The appendix's existing 4 November baseline is retained and body-verified. This does not grant every source gateway support or change the publisher network path. |
| 4 November | [Admin connection APIs and connection policies](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/govern-fabric-connections-with-admin-apis-and-data-connection-policies-preview/5383656), explicitly **Preview** in this post. | Section 4.5 retains the earlier GA/Preview discrepancy, cloud-only policy scope, pagination/throttling, and the fact that ownership transfer does not renew OAuth credentials. |
| 28-29 October | [Govern/Skills GA](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/govern-your-microsoft-fabric-data-estate-from-one-place-with-the-onelake-catalog/5377369) is FabCon follow-up; [workspace-settings editing policy](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/using-allow-workspace-settings-editing-policy-in-fabric-preview/5377845) is **Preview**. | Chapters 1/4. Advanced editing-policy mode blocks unmatched governed edits; it restricts existing administrators rather than granting admin rights or configuring network values. Policies Center remains Preview. |
| 17 November | OneLake governance direction and announced **Purview Data Governance retirement**. | Chapter 1 distinguishes the announcement from a dated migration plan. Purview security/compliance products are not retired by this statement. |
| 17 November | Preview **Create/Get/List/Update Domains API versions removed**; GA is the default when the old preview switch is omitted. | Chapter 6 preserves valid filters and GA payload differences. Neither Domains nor all domain APIs are retired; a universal HTTP error code is not invented. |
| 26 October and 4 November | [Warehouse workspace monitoring Preview](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/announcing-workspace-monitoring-integration-for-fabric-data-warehouse-preview/5376599); [Capacity Metrics drill-through GA](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/find-expensive-queries-from-capacity-metrics-generally-available/5393588). | Chapters 5/10 distinguish completed distributed-query telemetry, `OperationId` correlation, 30-day default retention, and Eventhouse/KQL charges from replication metrics and exact billed CUs. |
| 9 and 17 November | [SQL pool unification notice](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/unifying-sql-pools-upcoming-changes-to-ui-and-apis/5397390); custom pools GA, Warehouse on-demand billing **Preview-announced**. | Section 10.7 keeps mid-December/January 2027 configuration/default changes **forward-looking**. No verified Warehouse pricing guide or changed free-Mirroring entitlement is inferred from Spark billing docs. |
| 11 November | [Warehouse CI/CD evolution, Preview](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/the-next-chapter-for-cicd-in-fabric-warehouse-preview/5401222). | Chapter 7: Warehouse DacFx/SQL projects are not mirror-data deployment. SQL endpoint Git/deployment parity remains roadmap/unverified in the current contract; script round-trip documentation differs. |
| 17 November | Additional Warehouse/SQL endpoint announcements: LOB/time travel/checkpoints, private client-to-compute connectivity, permission/user-mapping/auditing improvements, plus limited/future diagnostics. | Chapters 4/5/10 preserve feature-specific scope. Clones/live troubleshooting have limited/private-preview labels; graphical plans/diagnostics and some aliases/cache settings are not silently classified GA or already enabled. |
| 20/28 October and 5 November | [T-SQL clauses](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/t-sql-language-enhancements-in-microsoft-fabric-data-warehouse-preview/5375433), [analytical functions](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/new-analytical-functions-in-microsoft-fabric-data-warehouse-preview/5375432), [scalar UDFs](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/more-ways-to-use-scalar-udfs-in-microsoft-fabric-data-warehouse-preview/5376708), and [regex](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/regular-expression-functions-in-microsoft-fabric-data-warehouse-preview/5382375), **Preview**. | Chapter 8: SQL consumer capabilities, not source-capture/write features. Regex TVFs are not supported. The separate [19 October Python User Data Functions integration](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/fabric-data-warehouse-integration-with-fabric-user-data-functions-preview/5375137) is Warehouse-only, not proof of SQL endpoint external-function support. |
| 20/22 October and 3 November | [Eventstreams Q3 recap](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/from-mixed-events-to-real-time-action-fabric-eventstreams-q3-2026/5375736), [schema-aware streams](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/explore-and-process-multiple-event-types-with-schema-aware-fabric-eventstreams-p/5376384), and [Delta reference joins](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/adding-the-context-streaming-events-need-reference-data-joins-with-onelake-delta/5382230). | Chapter 9 records **GA/DeltaFlow announcement versus Preview/raw/no-DeltaFlow implementation**. Schema-aware Preview is new-stream opt-in; reference data refresh is not instantaneous CDC enrichment. |
| 29 October | [Eventstream private custom-source endpoints](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/strengthening-data-security-with-workspace-level-private-connectivity-for-custom/5377347) and [variable libraries](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/manage-once-reuse-everywhere-introducing-variable-library-support-for-eventstrea/5377349), **Preview**. | Chapters 7/9: parameterise supported mirrored-feed references; do not extend custom-source networking to unsupported destinations or unlisted feed/private-link combinations. |
| 4 and 17 November | [Eventhouse OneLake security GA](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/eventhouse-support-for-onelake-security-generally-available/5377875) and [RTI Ignite updates](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/run-proactive-operations-with-real-time-intelligence-in-microsoft-fabric/5414256). | Chapter 8: effective-user OLS/CLS/RLS and Eventhouse CMK/outbound protection; shortcut smart caching/update policies and proactive monitoring logs have Preview scope. Older acceleration docs still exclude update policies. |
| 17 November | **Semantic views Preview**, with [Fabric IQ integrations](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/bringing-trusted-fabric-iq-context-to-wherever-people-and-agents-work/5423049). | Chapter 8: Lakehouse-only, read-only Direct Lake model, DAX metrics, metadata exposure, republishing, and current CI/CD/private-link limitations. Not a new general SQL engine. |
| 2/4/17 November | [Apps in Org apps](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/bring-insights-and-action-together-with-fabric-apps-in-org-apps/5377690), [Fabric connectors](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/bring-your-fabric-data-into-your-next-app-with-connectors/5377609), and [Fabric Apps/Rayfin GA](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/build-governed-data-apps-with-microsoft-fabric-apps-generally-available/5423011). | Chapter 8: connector identity/read-only boundaries and separate HorizonDB lifecycle. Current app blocking remains Preview and is not a full session/background/backend shutdown. This is not Business Central mirroring. |
| 19 October; rollout 2-10 November | [Advanced NL2SQL/DAX GA announcement](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/advanced-nl2sql-and-advanced-dax-generation-in-fabric-data-agents-generally-avai/5374654). | Chapter 8 retains older runtime-guide Preview wording. November topics/templates and up-to-1,000-row **Fabric-UI standard-runtime** previews do not establish parity across all integrations. |
| 19 October; effective 6 November | [Foundry custom-tool retirement](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/retiring-the-fabric-data-agent-custom-tool-in-microsoft-foundry-move-to-fabric-i/5374418). | Chapter 8 directs existing users to the Preview Fabric IQ/catalog path with delegated identity and geographic/compliance review. |
| 17 November | IQ/Copilot and permission-aware OneLake/Azure AI Search announcements. | Chapter 8 preserves **GA-now versus coming-soon** data-agent wording and future ChatGPT/Claude Preview scope. The documented Files indexer is not Tables/Delta indexing, and permission preservation excludes shortcuts. |
| 17 November summary | Materialized Lake view delete/update refresh **Preview**, broader query constructs, and failure notifications. | Chapter 9: supported source CDF and a trusted, unenforced output uniqueness hint must be validated. No direct mutation of mirror properties or unsupported source is prescribed. |
| 17 November summary | Warehouse query alerts GA, Private Link extension, and stopping unused ingestion. | Chapter 5 distinguishes the dated network announcement from the implementation procedure and from a source-replication SLA. |
| 3 and 5 November | [OneLake agent-first tooling](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/onelake-the-file-system-for-agent-first-data-engineering/5383035) and [Fabric/Business Actions expansion](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/build-more-connected-workflows-with-fabric-actions-and-business-actions-in-fabri/5377911), **Preview**. | Chapters 6/35: correct `/endpoints` discovery suffix and Storage token audience; data-plane versus management MCP; supported REST orchestration is not CDC or 25 new Mirroring sources. |
| 17 November summary | Notebook Power Query reads, environment publish logs/JFrog libraries **Preview**; Dataflow destinations and Gen1-to-Gen2 ALM updates. | Chapter 41 and this comparison record: notebook operations are separate from publisher delivery. BigQuery/S3 destinations are not native Mirroring sources; PostgreSQL destination and Gen1-to-Gen2 upgrade GA do not change Chapter 18's native-source/gateway contract. |

**Evidence boundaries:** release announcements and their linked implementation/API references were compared, not collapsed into a single universal lifecycle. In particular, catalog GA versus Preview guides, new-sync GA versus migration Preview/older conceptual limits, IQ/source-filter propagation, app identity/blocking, and Eventhouse update-policy support remain explicit discrepancies. Future SQL-pool defaults, aliases, cache cooldown, and limited/private-preview capabilities are dated plans, not present contractual guarantees. The current review did not verify a new native database-Mirroring source beyond HorizonDB.

### HorizonDB and Native PostgreSQL

Added [Chapter 32: Microsoft Fabric HorizonDB Mirroring](docs/part-2-sources/21%20-%20Fabric%20HorizonDB.md). The [17 November HorizonDB announcement](https://techcommunity.microsoft.com/blog/adforpostgresql/horizondb-postgresql-for-enterprises-developers-and-agents-on-azure-and-fabric/4573498) and [database Ignite roundup](https://techcommunity.microsoft.com/blog/AzureSQLBlog/whats-new-in-databases-at-microsoft-ignite-2026-ai-ready-data-for-apps-and-agent/4570764) were readable, alongside the current [Fabric overview](https://learn.microsoft.com/fabric/database/horizondb/overview), [mirroring](https://learn.microsoft.com/fabric/database/horizondb/mirroring-overview), [limitations](https://learn.microsoft.com/fabric/database/horizondb/limitations), [federation](https://learn.microsoft.com/fabric/database/horizondb/query-fabric-data), [data delivery](https://learn.microsoft.com/fabric/database/horizondb/load-fabric-data-copy-job), and [consumption](https://learn.microsoft.com/fabric/database/horizondb/usage-reporting) documentation.

The chapter distinguishes **Azure HorizonDB GA** from **Fabric HorizonDB Public Preview**, automatic eligible-table mirroring from read-only federation, and reverse-ETL delivery from bidirectional replication. It records the current creator-only PostgreSQL connection restriction and the documentation gap between announced snapshot/continuous Synced Tables and the narrower Full copy/staging/publish procedure. Announced five-minute pause and provisioning/performance claims are not promoted into universal preview guarantees.

### Chapter Numbering and Illustrations

The book now has **49 consecutive chapters**: Part 1 is 1-10, Part 2 is 11-32, and Part 3 is 33-49. Renumbered the 17 existing Open Mirroring chapters, their descriptive filenames, current cross-references, indexes, previous/next navigation, and figure labels. Existing image/editable-asset paths and bytes are stable; the earlier illustration register retains original-review numbers alongside updated current references. Historical publication counts/ranges in older history entries remain historical, while their chapter links lead to the current edition.

Added an unchanged Microsoft HorizonDB onboarding screenshot with adjacent article/image/licence credit and a [new source register](CREDITS.md). Source, method, gateway, and billing references distinguish Fabric HorizonDB from Azure Flexible Server and from Azure HorizonDB's separate Azure service. No live database, permissions, capacity, or replication deployment is implied by this documentation review.

## 17 November 2026 (OneLake and SQL Security)

Expanded [Section 4.5](docs/part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md) and its sharing matrix with a practical control-plane/data-plane explanation, mirrored-item Read roles, DefaultReader membership, grant combinations, same-role RLS/CLS setup, and least-privilege reader tests. Added a comparison of **user identity** and **delegated identity** SQL endpoint modes, the portal procedure, and explicit warnings about workspace-wide query disruption and deleted SQL role/function definitions during mode changes.

Separated OneLake filtering from SQL RLS/CLS/masking, semantic-model identity, source credentials, and publishing permissions. Covered shortcut-side/target-side checks and exact producer/consumer principal mapping, supported-engine filtering versus blocked raw-file access, security-sync `OLS_` roles, propagation/caching, schema-change risks, audit coverage, and the distinction from MD Sync v1/v2. Corrected unconditional ReadAll and privileged-user bypass wording in the related consumption, Fabric SQL database, Dataverse, and Open Mirroring chapters without changing those sources' replication procedures. Added a locally copied Microsoft endpoint-mode screenshot with full source/licence credit; its [source register](CREDITS.md) records the unchanged image and hash.

The review uses the requested [SQL endpoint/OneLake security reference](https://learn.microsoft.com/fabric/onelake/security/sql-analytics-endpoint-onelake-security), [OneLake data-access model](https://learn.microsoft.com/fabric/onelake/security/data-access-control-model), [Warehouse security guide](https://learn.microsoft.com/fabric/data-warehouse/security), and [Fabric security overview](https://learn.microsoft.com/fabric/security/security-overview), together with their detailed role/reader/SQL references. The supplied [mirrored-item Preview announcement](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/manage-onelake-security-for-mirrored-databases-preview/5172384) and alternate public routes returned **HTTP 403**; its body was not reverified. Historical Preview terminology is not promoted into a blanket current lifecycle claim: current reader/integration statuses and engine-specific limitations remain explicit. This is a book/documentation update, not a claim that live Fabric permissions or workloads were changed or tested.

## 10 November 2026 (Descriptive Chapter Filenames)

Renamed all **48 chapter files** to `xx - Chapter title.md`, retaining zero-padded numbers and the existing three part folders. For example, Chapter 1 is now `01 - Introduction to Fabric Mirroring.md`. Chapter headings and titles inside the book are unchanged. Windows-forbidden punctuation is replaced only in filenames: colons become a spaced hyphen, and Chapter 7's `CI/CD` becomes `CI-CD`.

Updated the root README, full and part indexes, previous/next navigation, cross-chapter references, and history links. Link targets encode spaces and characters such as `#` in `C#`, parentheses, apostrophes, and the en dash in `2016–2022`; section anchors are preserved. Diagram and screenshot directories keep their existing names, so image paths and source credits remain stable. External links to the old chapter paths will need the new URLs when this edition is published.

## 10 November 2026 (Chapter 1: What Is Microsoft Fabric?)

Expanded [Section 1.1](docs/part-1-concepts/01%20-%20Introduction%20to%20Fabric%20Mirroring.md) using Microsoft's [Fabric overview](https://learn.microsoft.com/fabric/fundamentals/microsoft-fabric-overview). The introduction now explains the SaaS model, workload groups, OneLake and workspace organisation, Copilot, OneLake Catalog/Purview governance, and Mirroring's role within the wider platform. It distinguishes shared data access from a claim that no replicas exist and preserves the separate responsibilities for security, capacity, and query freshness.

Moved the requested [Microsoft architecture image](https://learn.microsoft.com/fabric/fundamentals/media/microsoft-fabric-overview/fabric-architecture.png#lightbox) beside the platform explanation. The locally saved PNG was verified byte-for-byte against the public original and retains its Microsoft, article, image, and CC BY 4.0/repository-licence credits. The platform image is now **Figure 1.1**, followed by the existing database-mirroring diagram as **Figure 1.2**, in reading order. Both assets are preserved.

## 10 November 2026 (Additional Illustrations in Chapters 1-42)

Added **44 illustrations across Chapters 1-42**, with at least one new figure in every chapter. The additions include **19 unchanged images copied from public Microsoft documentation** and **25 original explanatory diagrams**, each supplied as PNG, SVG, and editable Excalidraw source. Existing figures and image files are retained; lettered figure suffixes keep inserted material in reading order without renumbering earlier captions, apart from the Chapter 1 reordering described above.

The new visuals explain platform context, connection versus publishing paths, SQL metadata freshness, monitoring, API completion, source identity/network preparation, catalog and storage authorisation, application-managed publishing, and Open Mirroring delivery/recovery boundaries. The previously unillustrated SAP BDC readiness chapter and SDK/project chapters now have diagrams that distinguish announced contracts or inspected implementation behaviour from released product architecture and production guarantees.

Every Microsoft image has a local copy and an adjacent caption identifying Microsoft, the source article, original media URL, originating repository licence, CC BY 4.0, and unchanged status. Fabric, SQL, and Power Apps documentation licences were checked separately; no licence was inferred for another repository or a vendor news image. The [illustration source-credit register](CREDITS.md) records the new figures' local paths, hashes, source links, and editable assets. Source material was reviewed on 9-10 November 2026; screenshots retain their original labels, with relevant limitations explained in their captions.

## 5 November 2026 (MD Sync v1, v2, and On-Demand SQL Refresh)

Expanded [Section 4.4](docs/part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) into separate **MD Sync v1** and **MD Sync v2** explanations, distinguishing source-to-OneLake replication from SQL query visibility. Added the **Workspace settings > Warehouse settings > New metadata sync** steps: mirrored databases created afterwards receive v2 SQL analytics endpoints, while existing endpoints retain v1. Preserved the current Public Preview, workspace Private Link, and Delta-checkpoint limitations.

Added a professional, explicit explanation that **SQL metadata lag does not require an upgrade to v2**. The [manual-refresh walkthrough](docs/part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md) documents the SQL endpoint `refreshMetadata` REST route, correct item ID, permissions/token audience, non-recreation default, asynchronous completion, and per-table failure checks. It does not prescribe a mirror restart/reseed. Cross-linked Chapter 8 and retained the v2-only boundary for the T-SQL table-refresh procedure. Sources reviewed 5 November: [metadata sync](https://learn.microsoft.com/fabric/data-engineering/sql-analytics-endpoint-metadata-sync), [performance](https://learn.microsoft.com/fabric/data-engineering/sql-analytics-endpoint-performance), [REST API](https://learn.microsoft.com/rest/api/fabric/sqlendpoint/items/refresh-sql-endpoint-metadata), and [Mirroring troubleshooting](https://learn.microsoft.com/fabric/mirroring/troubleshooting#data-doesnt-appear-to-be-replicating).

## 4 November 2026 (Source-by-Source Gateway Review)

Reviewed the **21 Part 2 source guides** against their current public setup, security/network, and limitation pages, together with the shared VNet/on-premises gateway architecture, installation, roles, networking, proxy/certificate, update, billing, HA, and diagnostic references. Added a dated [gateway support matrix](docs/appendix/gateway-reference.md) and [operational/release baseline](docs/appendix/gateway-reference.md); each source records the two gateway types separately rather than inheriting support from Power Query, Copy Job, pipelines, or unrelated shortcut connectors.

Distinguished gateway connection/setup/metadata operations from ongoing snapshot/change delivery, including direct source-to-OneLake publishing and source-managed application integrations. Kept source private endpoints, Fabric tenant/workspace Private Link, and workspace outbound data connection rules separate. Updated shared architecture, connection administration, monitoring, costs, and the custom Open Mirroring publisher's network boundary.

Source corrections include the **mandatory gateway for SQL MI's 2022-policy CDC branch**, Oracle Mirror Publisher's **standard-mode on-premises-only** runtime, PostgreSQL's documented VNet path, MySQL's **Gateway: None/VNet unsupported** boundary, Databricks private catalog access through **VNet rather than on-premises gateways**, and explicit optional gateways for BigQuery/Snowflake. SQL Server's generic public-endpoint prerequisites and gateway-based walkthroughs remain inconsistent; the book records that difference instead of asserting an unverified gatewayless setup.

The [supported on-premises release index](https://learn.microsoft.com/data-integration/gateway/service-gateway-monthly-updates) lists **October 2026, 3000.338**, as the latest family at the review cutoff, with **May-October** comprising its six supported releases. Historical source minimum builds are compatibility floors, not current recommended versions. Added the [August 2026 identity sign-in enforcement](https://learn.microsoft.com/data-integration/gateway/service-gateway-update-signin), current/consistent cluster-member update guidance, standard-mode versus personal-mode distinction, VNet capacity and inactivity costs, certificate/proxy configuration, and diagnostic-surface limitations. The modern evaluation engine remains a separately scoped Preview, not a native replication-performance guarantee.

**Cosmos DB release conflict:** the [30 September announcement](https://devblogs.microsoft.com/cosmosdb/cosmos-db-mirroring-in-fabric-now-supports-virtual-network-data-gateways/) describes replication through the VNet gateway/private endpoint, whereas the [6 October restricted-network procedure](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-private-network) and October overview/limitations explicitly place the connector in Fabric Replicator and exclude both from ongoing data traffic. Chapter 13 follows the later implementation guidance and retains the stale FAQ's unsupported-private-endpoint contradiction.

**Evidence limits:** the May, August, and September gateway announcement bodies returned HTTP 403. October's body was retrieved once before subsequent requests returned 403; its accessibility, connection-test, service-start diagnostic, and Power BI compatibility changes do not announce a native Mirroring feature or fix. All six release families were verified from Microsoft Learn; June/July release bodies and the relevant VNet feature documentation were also readable. Search-index summaries were not promoted into unverified native Mirroring capabilities or defect-fix claims. This is a public-documentation review, not a claim that gateways, source failover, or live replication were deployed and tested.

## 3 November 2026 (Azure SQL Database Key and Index Eligibility)

Expanded [Chapter 11](docs/part-2-sources/13%20-%20Azure%20SQL%20Database.md) with explicit primary-key, clustered-index, and heap guidance, using the current [table-level limitations](https://learn.microsoft.com/fabric/mirroring/azure-sql-database-limitations#table-level). A primary key is not mandatory; the applicable primary-key or clustered-index columns must not use the documented unsupported types or computed columns. Added the complete blocker list and distinguished whole-table ineligibility from ordinary-column omission or temporal precision loss.

Clarified that a unique clustered index can exist without a primary-key constraint, but a table with a clustered index is no longer a heap. The documentation does not impose a universal unique-clustered-index requirement for tables without primary keys. Recorded the **April 2025** start of no-primary-key support rather than presenting it as a new November release, and expanded preflight, troubleshooting, and older-table discovery/reseed cautions. Other source connectors retain their own key requirements.

## 3 November 2026 (Business Central and Merged Source Chapters)

Added a dedicated [Chapter 31: Dynamics 365 Business Central Mirroring](docs/part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md), separate from [Chapter 29: SAP Business Data Cloud Connect](docs/part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md). The practical walkthrough follows the requested [Microsoft setup guide](https://learn.microsoft.com/dynamics365/business-central/admin-set-up-fabric-mirroring): Business Central online/version and extension prerequisites, encryption and permission sets, dedicated Entra registration with SPA redirect URI and API consent, service-principal identifiers, the Open Mirroring destination, assisted setup, company/table selection, first-data checks, source monitoring, and safe stop/reset boundaries.

Reviewed the Business Central overview, setup, management, monitoring, and FAQ on **3 November 2026**. The setup still describes prerelease documentation and a production-ready preview planned for October; the FAQ still says private preview. The chapter records that discrepancy rather than inferring GA or universal availability. The linked developer API reference returned 404, so no unverified API paths are supplied. Business Central's internal replication service does not consume business-data API limits; Fabric analytical security is administered separately.

Merged the November source updates into the expanded GitHub edition without dropping its practical source runbooks, September FabCon coverage, Dataverse/SAP BDC chapters, part indexes, or source-backed Open Mirroring implementation chapters. Promoted Google Lakehouse Runtime Catalog from the AWS Glue supplement to a dedicated [Chapter 30](docs/part-2-sources/29%20-%20Google%20Lakehouse%20Runtime%20Catalog.md), preserving its own federation, storage authorization, limitations, and source-cost guidance.

Refreshed [Chapter 28: Dataverse](docs/part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md) with the previously reviewed low-latency announcement, cross-region/geography guidance, explicit migration and compatibility checks, and customer-managed Parquet export deprecation.

The book now contains **48 consecutive chapters**: Part 1 covers **1-10**, Part 2 covers **11-31**, and Part 3 covers **32-48**. Dataverse remains Chapter 28 and SAP BDC remains Chapter 29. Updated full and part indexes, previous/next navigation, chapter and figure references, source comparisons, billing boundaries, and diagram asset paths. Earlier history entries retain the publication counts and chapter ranges that applied at the time; their links lead to the current files.

## 8 October 2026 (Sequential chapter numbering)

Made Dataverse Link to Microsoft Fabric **Chapter 28** and SAP Business Data Cloud Connect for Microsoft Fabric **Chapter 29**, as full chapters in Part 2 rather than lettered additions. Part 3 now runs from **Chapter 30 to Chapter 46**. The book has 46 consecutively numbered chapters: Part 1 covers 1-10, Part 2 covers 11-29, and Part 3 covers 30-46.

Renamed the chapter files and associated figure folders, updated chapter titles, figure captions, chapter references, full and part indexes, and previous/next navigation. Dataverse and SAP BDC appear in the main Part 2 chapter list. Diagram artwork and documentation screenshots are unchanged. Historical publication counts below describe the edition published at that time; links point to the current chapter files.

## 8 October 2026 (Dataverse Link and SAP BDC Connect)

Added two dedicated Part 2 chapters for related source-managed integrations, now numbered **28** and **29**. Updated the section README, full contents, source-to-method guidance, appendix, and previous/next chain through Chapters 27, 28, 29 and 30.

| Chapter | Added coverage and evidence |
| --- | --- |
| [28: Dataverse Link to Microsoft Fabric](docs/part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md) | Explains Dataverse's source-managed Delta analytical replica and Fabric Lakehouse shortcuts, not a native Mirrored Database. Covers source change tracking, workspace identity/application-user permissions, table selection, delegated security, network requirements, validation, Dataverse Database storage, schema/lifecycle operations, and low-latency rollout/CDF limits. Sources: [requested overview](https://learn.microsoft.com/power-apps/maker/data-platform/azure-synapse-link-view-in-fabric), [current setup](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-to-data-platform), and [FAQ](https://learn.microsoft.com/power-apps/maker/data-platform/fabric-link-faq). |
| [29: SAP Business Data Cloud Connect for Microsoft Fabric](docs/part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md) | Distinguishes announced bidirectional data-product sharing from Chapter 20's Datasphere/ADLS replication and from transactional write-back. Documents provider/consumer ownership, commercial/security questions, readiness gates, and future acceptance/revocation checks without inventing a released Fabric wizard, API, or transport. |

**Dataverse documentation changes:** the July overview's all-tables description is qualified by the newer setup/FAQ's Select Tables step. Source-managed replication consumes Dataverse database capacity; zero-copy shortcut access does not mean no physical analytical replica. Dataverse shortcut credentials do not automatically reproduce each Fabric viewer's Dataverse row/business-unit security. Added two unchanged Microsoft setup screenshots, with direct article/image attribution and the **Power Apps documentation repository's own CC BY 4.0 licence**; updated the book's third-party image notice accordingly.

**SAP availability caution:** the [18 November 2025 announcement](https://news.sap.com/2025/11/sap-bdc-connect-for-microsoft-fabric-business-insights-ai-innovation/) planned GA for Q3 2026. A [31 August 2026 SAP Community answer](https://community.sap.com/t5/data-and-ai-professionals-q-a/sap-bdc-connect-for-microsoft-fabric-ga/qaq-p/14469254) gives an end-Q1 2027 target, expressly subject to change. The reviewed [SAP provisioning documentation](https://help.sap.com/docs/business-data-cloud/administering-sap-business-data-cloud/provisioning-sap-bdc-connect) lists other partners, not Fabric. No Fabric-specific GA or public setup confirmation was verified; the chapter is explicitly an announcement/readiness guide, not a production deployment recipe. No unlicensed SAP News image or unrelated wizard is presented as a setup screenshot.

Clarified the scope of the three official Mirroring types and the shared API, monitoring, deployment, CDF and cost guidance. Neither a Lakehouse shortcut nor an announced zero-copy sharing path automatically inherits native Mirrored Database operations, permissions, free-storage allowances or source-security semantics. The SAP and Databricks chapters now cross-reference the relevant alternative integration.

## 8 October 2026 (FabCon announcement coverage)

Reviewed the complete [Fabric September 2026 Feature Summary](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/fabric-september-2026-feature-summary/5325825), including its Coming Soon section, and the linked implementation guidance. Added the relevant announcements to the source chapters and shared security, API, CI/CD, consumption, monitoring, and billing chapters. This entry records a documentation update; it does not change the September announcement dates or imply a later deployment to every tenant.

### Direct Mirroring announcements

| Announcement in the summary | Announced status | Coverage and practical boundary |
| --- | --- | --- |
| [**Cosmos DB virtual-network data gateways**](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/fabric-september-2026-feature-summary/5325825#community-5325825-mcetoc_1k3kj91s5_117) | Support announced; no separate GA/Preview suffix | [Chapter 13](docs/part-2-sources/24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md). Retained the full restricted-account runbook: OAuth, same-region workspace, trusted-workspace ACL bypass, and REST creation. The gateway handles connection setup/testing, not ongoing replication. |
| [**Google BigQuery mirroring**](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/fabric-september-2026-feature-summary/5325825#community-5325825-mcetoc_1k3kj91s5_128) | GA | [Chapter 16](docs/part-2-sources/23%20-%20Google%20BigQuery.md). Added the announcement citation; existing change-history, key, staging, network, and source-cost guidance remains applicable. |
| [**SharePoint List mirroring**](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/fabric-september-2026-feature-summary/5325825#community-5325825-mcetoc_1k3kj91s5_129) | GA | [Chapter 21](docs/part-2-sources/32%20-%20SharePoint%20List.md). Explicit announcement reference; replicated list rows remain distinct from shortcut-backed document content. |
| [**Extended Mirroring capabilities**](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/fabric-september-2026-feature-summary/5325825#community-5325825-mcetoc_1k3kj91s5_130) | GA for CDF/views | [Chapter 9](docs/part-1-concepts/10%20-%20Extended%20Capabilities.md). Retained conflicting Preview labels in implementation pages, Snowflake-only view support, 12-hour refresh, and paid usage rules. |
| [**Snowflake security-role replication**](https://community.fabric.microsoft.com/blog/fbc_fabricupdatesblogs/fabric-september-2026-feature-summary/5325825#community-5325825-mcetoc_1k3kj91s5_131) | Preview; summary says shortly after FabCon EU | [Chapter 9](docs/part-1-concepts/10%20-%20Extended%20Capabilities.md) and [Chapter 22](docs/part-2-sources/22%20-%20Snowflake.md). Added role hierarchy/assignment/grant scope and the timing conflict with the OneLake companion. No invented setup, identity mapping, policy parity, or billing promise. |

### Related announcements for mirroring solutions

| Area | Included coverage |
| --- | --- |
| Security and connections | [Chapter 4](docs/part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md): OneLake Members/Data tabs, shortcut outbound protection, Fabric Policies, DLP Restrict Access, connection authentication/tenant allowlists, and connection-admin APIs. Preserved scope and GA/Preview documentation conflicts. |
| Discovery and application reads | [Chapter 6](docs/part-1-concepts/07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md) and [Chapter 8](docs/part-1-concepts/09%20-%20Using%20Mirrored%20Data.md): catalog/table search and browsing, Core MCP Server GA, Fabric Actions Preview, and OneLake Table Read API Preview. Discovery permission is distinct from row access; Arrow stream downloads are not replication parallelism. |
| Git and deployment | [Chapter 7](docs/part-1-concepts/08%20-%20Deploying%20Mirrored%20Databases%20with%20CICD.md): compare/commit, selective branching, branch workspaces/admin profiles, deployment plans, and bulk APIs. File-level commit's supported list does not include MirroredDatabase; deployment still needs explicit start and readiness checks. |
| CDF consumers | [Chapter 9](docs/part-1-concepts/10%20-%20Extended%20Capabilities.md): Eventstream mirrored-CDF GA announcement, Copy Job CDC/SCD2 GA announcements, Eventstream/Copy Job Preview integration, and the separate Eventstream Private Link boundary. Retained All tables/no DeltaFlow restrictions and the Lakehouse-shortcut path to Copy Job. |
| Consumer and capacity monitoring | [Chapter 5](docs/part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md): Copy Job monitoring, Eventstream diagnostics, capacity events/templates, and file/folder rules. These are not new replication-lag metrics or row-level change notifications. |
| SQL query and capacity features | [Chapter 8](docs/part-1-concepts/09%20-%20Using%20Mirrored%20Data.md) and [Chapter 10](docs/part-1-concepts/11%20-%20Cost%20and%20Capacity.md): analytical SQL previews, custom SQL pools/classifier GA announcements with remaining documentation conflicts, and on-demand billing clearly kept **Coming Soon**. |
| Fabric SQL Change Event Streaming | [Chapter 25](docs/part-2-sources/17%20-%20SQL%20Database%20in%20Fabric.md): Preview source-log CloudEvents distinguished from automatic OneLake mirroring and mirrored Delta CDF; the linked setup tutorial does not yet establish the Fabric SQL procedure. |
| Linked OneLake companion | [Appendix](docs/appendix/source-matrix.md): existing AWS Glue/Google catalog walkthroughs and announcement-only Business Central/AVEVA references, without inventing lifecycle status or setup steps. |

Kept unrelated product announcements out of the mirroring setup instructions. In particular, Oracle initial-load improvements and read-only Snowflake CDC in **Copy Job** are not native Mirroring enhancements. The summary does not announce a new Open Mirroring SDK or dedicated mirroring-replication parallelism feature.

## 8 October 2026 (All three parts published)

Published all 44 chapters to the [public edition](https://github.com/MarkPryceMaherMSFT/Mirroring-Book), extending the previously published Part 1 with Part 2: Source-Specific Mirroring Guides and Part 3: Open Mirroring. Included the practical setup walkthroughs, attributed Microsoft documentation images, public troubleshooting references, dedicated SDK and open-source solution chapters, and source-to-project comparisons.

Published the separate `readme.md` chapter indexes for all three parts, the complete table of contents, appendix, diagrams, and update history. Updated the README to show that all three parts are published and direct issue reports to the public repository. The source repository and public edition contain the same published book content; the public repository retains its own Git history.

## 8 October 2026 (Practical source setup and part navigation)

Expanded the existing Part 2 setup walkthroughs for all 17 source chapters, including the separate Google Lakehouse Runtime Catalog walkthrough in Chapter 27. The guides cover source-administrator prerequisites, source changes and permissions, identity and networking, Fabric configuration, initial-data and supported-change checks, and operational handoff. Added a [setup and troubleshooting directory](docs/index.md) with direct links for each source.

Filled source-specific gaps rather than applying one generic recipe: examples include SQL deployment and CDC prerequisites, Oracle client configuration, BigQuery change-history checks, PostgreSQL ownership and WAL considerations, MySQL session/global settings, SAP extraction-route distinctions, SharePoint field-name pitfalls, and catalog-versus-storage authorization. Conflicting public guidance remains explicitly identified, including Cosmos DB TTL behavior and Fabric SQL full-text support.

Retained the attributed Microsoft documentation screenshots and added the Databricks private-connection selection screenshot. Captions identify the source article, original image, Microsoft credit, CC BY 4.0 licence, and alteration status. Shared monitoring images remain identified as shared examples rather than source-specific wizard screens.

Refreshed public issue research starting with Reddit and using readable Microsoft Fabric Community reports. Direct Reddit access was blocked during this review; inaccessible threads are labelled as unverified or search-index leads, without claiming their replies or resolutions were confirmed. Community incidents are dated and distinguished from supported product requirements.

Added a separate `readme.md` chapter index in each of the three part folders, listing only that part's chapters. Replaced the initial inline collapsible indexes with a link to the relevant part index in all 44 chapters. The root README and full table of contents also link to these part indexes; existing full-book contents and previous/next links remain available.

## 8 October 2026 (Open-source Open Mirroring solutions)

Expanded Part 3 with Chapters 36-46: a dedicated Microsoft Python SDK walkthrough; public GitHub implementations covering SQL Server Change Tracking, files, SharePoint, MySQL, Snowflake, MariaDB, BigQuery, MongoDB, PostgreSQL and Synapse dedicated SQL pool; practical test tools; and a source-to-project comparison.

Preserved Chapters 30-35 as the shared configuration, protocol and recovery guidance. Added cross-links and continuous chapter navigation rather than duplicating that material in every project chapter.

The new chapters distinguish publisher licensing from dependency/runtime licensing and operating costs, educational samples from production support, and source capture from landing-zone delivery. The Synapse project is included with the author's confirmation of open-source/customer use; no specific licence name is invented. Implementation observations come from public source review, not a claim that deployments or failure scenarios were executed.

Added a separate source-to-blog table for articles where matching public producer code was not found in the research. Source-backed articles remain with their relevant projects. See [Chapter 49](docs/part-3-open-mirroring/43%20-%20Choosing%20a%20Solution.md).

## 6 October 2026 (Whole-book public documentation review)

Reviewed Chapters 1-33, the contents, appendix, and README against public Microsoft Learn documentation. The entries below record corrections to the book, not a claim that every referenced feature was released on this date.

### Source coverage and availability

- Updated Google BigQuery to GA following the August announcement and SharePoint List to GA following the September announcement. Corrected SharePoint and Snowflake to distinguish replicated tables from shortcut-backed content. The generic mirroring overview still contains some older preview labels. Sources: [Fabric release updates](https://learn.microsoft.com/fabric/fundamentals/whats-new#generally-available-features), [BigQuery](https://learn.microsoft.com/fabric/mirroring/google-bigquery), [SharePoint List](https://learn.microsoft.com/fabric/mirroring/sharepoint-list), and [Snowflake](https://learn.microsoft.com/fabric/mirroring/snowflake).
- Added Google Lakehouse Runtime Catalog mirroring to the metadata-mirroring overview, source reference tables, and source-group diagram. It is a separate Preview integration from BigQuery database replication: Iceberg V2 tables remain in Google Cloud Storage, and Microsoft Entra identities authenticate through Google Cloud Workload Identity Federation. Recorded the 500-table limit and public-network requirement. Sources: [overview](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/google-lakehouse-runtime), [tutorial](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/google-lakehouse-runtime-tutorial), and [limitations](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/google-lakehouse-runtime-limitations).
- Preserved Azure Monitor and AWS Glue as metadata mirroring. Clarified Azure Monitor's Eventhouse/KQL and shortcut access paths rather than promising an automatically created SQL analytics endpoint for every metadata connector.

### Architecture, operations, and costs

- Corrected PostgreSQL and MySQL from generic Fabric-side WAL/binlog consumers to source-side capture and publication. PostgreSQL uses its Azure integration and system-assigned identity; MySQL's documented setup uses a user-assigned identity. Corrected Oracle's gateway component to the Oracle Mirror Publisher. Sources: [PostgreSQL architecture](https://learn.microsoft.com/azure/postgresql/integration/concepts-fabric-mirroring), [MySQL architecture](https://learn.microsoft.com/azure/mysql/integration/fabric-mirroring-mysql), and [Oracle limitations](https://learn.microsoft.com/fabric/mirroring/oracle-limitations).
- Removed blanket claims that push-based mirroring never needs a gateway, polling always needs one, shortcuts have zero latency, or splitting tables between mirrors doubles throughput. Kept push/pull/shortcuts explicitly identified as this book's explanatory model, not a Microsoft product taxonomy.
- Distinguished source firewall and gateway connectivity, Fabric private link, and workspace outbound access protection. Documented source-specific data connection rules rather than inferring outbound-protection support from gateway support. Source: [Outbound access protection for mirrored databases](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-mirrored-databases).
- Corrected OneLake security role scope, default membership, and SQL analytics endpoint identity modes. A user's OneLake roles are not automatically enforced through a delegated-owner query path. Added item-sharing permission guidance and separated source publishing identities from API callers. Sources: [OneLake security model](https://learn.microsoft.com/fabric/onelake/security/data-access-control-model), [SQL endpoint access modes](https://learn.microsoft.com/fabric/onelake/security/sql-analytics-endpoint-onelake-security), and [mirrored-item sharing](https://learn.microsoft.com/fabric/mirroring/share-and-manage-permissions).
- Clarified managed V-Ordered layout, automatic VACUUM, and configurable Delta retention. The retention threshold is not a published maintenance schedule. Open Mirroring's seven-day processed landing-file cleanup is a separate mechanism; this corrects the conflation in the August retention edit. Fabric does not maintain source files behind metadata shortcuts. Sources: [Optimise mirrored data](https://learn.microsoft.com/fabric/fundamentals/table-maintenance-optimization#optimize-mirrored-data), [Delta retention](https://learn.microsoft.com/fabric/mirroring/overview#retention-for-mirrored-data), and [landing-zone format](https://learn.microsoft.com/fabric/mirroring/open-mirroring-landing-zone-format).
- Corrected REST definitions, permissions, asynchronous responses, pagination, deployment behaviour, Git file names, and Terraform examples. Deployment does not replace an explicit start and status check. Sources: [Mirroring REST API](https://learn.microsoft.com/fabric/mirroring/mirrored-database-rest-api), [CI/CD](https://learn.microsoft.com/fabric/mirroring/mirrored-database-cicd), and [Terraform resource](https://github.com/microsoft/terraform-provider-fabric/blob/main/docs/resources/mirrored_database.md).
- Distinguished the Replication Status experience from the documentation's "Monitor replication" section rather than claiming an unverified tab rename. Corrected monitoring schema and metric interpretations, including processed operations versus destination row counts. Sources: [monitoring](https://learn.microsoft.com/fabric/mirroring/monitor) and [operation logs](https://learn.microsoft.com/fabric/mirroring/monitor-logs).
- Corrected Direct Lake variants, SQL metadata-sync dependencies, same-workspace SQL joins, and source-specific string limits. Replaced Azure Data Studio recommendations with supported SQL tools. Sources: [Direct Lake](https://learn.microsoft.com/fabric/fundamentals/direct-lake-overview), [metadata sync](https://learn.microsoft.com/fabric/data-engineering/sql-analytics-endpoint-metadata-sync), and [Azure Data Studio retirement](https://learn.microsoft.com/sql/tools/whats-happening-azure-data-studio).
- Corrected VNet gateway costs: they are billed against the linked Fabric or Premium capacity, separately from free core mirroring replication. Qualified replica-storage allowances and removed an unverified separate setup-charge claim. Sources: [VNet gateway business model](https://learn.microsoft.com/data-integration/vnet/data-gateway-business-model) and [Fabric pricing](https://azure.microsoft.com/pricing/details/microsoft-fabric/).

### Open Mirroring correctness

- Updated Part 3 against the September publication and recovery guidance: immutable final paths, durable source-range-to-file assignments, conditional publication, timestamp-detection ordering limits, and targeted table rebuilds with waits for removal and recreation. Stopping and restarting an entire Open Mirrored Database is not a single-table recovery operation. Source: [Open Mirroring best practices](https://learn.microsoft.com/fabric/mirroring/open-mirroring-best-practices).
- Corrected row-marker and delete semantics, metadata versus item definitions, delimited-text requirements, supported schema changes, and the difference between source checkpoints and file sequences. Hardened illustrative upload, database-polling, and Excel-conversion examples without presenting them as complete production connectors. Source: [Landing-zone format](https://learn.microsoft.com/fabric/mirroring/open-mirroring-landing-zone-format).
- Distinguished Microsoft-published SDK and Toolbox examples from product support or production-reliability guarantees. Source: [Fabric Toolbox support statement](https://github.com/microsoft/fabric-toolbox#support).

### Documentation conflicts and unresolved limits

The book records these differences rather than inventing a common answer. Use the source-specific implementation guide and confirm ambiguous requirements before deployment.

| Topic | Public documentation discrepancy and treatment |
| --- | --- |
| Extended capabilities | September release notes announce change feeds and source-view mirroring as GA, while the [extended-capabilities overview](https://learn.microsoft.com/fabric/mirroring/extended-capabilities) and [Views page](https://learn.microsoft.com/fabric/mirroring/extended-capabilities-views) retain Preview labels. The book reports the conflict; paid scope and Snowflake-only view support remain separately stated. |
| Eventstreams mirrored change feed | Release summaries contain both Preview and GA references; the [connector guide](https://learn.microsoft.com/fabric/real-time-intelligence/event-streams/add-source-mirrored-database-change-feed) still documents Preview, All tables only, and no DeltaFlow. Those restrictions were not removed based on a summary announcement. |
| Snowflake security-role mirroring | A Preview announcement exists, but linked guidance does not establish configuration or complete policy coverage. No automatic replication of all source security policies is promised. |
| Cosmos DB private networking | The newer [private-network guide](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-private-network) describes VNet gateway, OAuth, and REST creation; older overview and limitations text describes gatewayless ACL bypass. Chapter 13 distinguishes these paths and the conflict. |
| Azure SQL Managed Instance permissions | Tutorial granular grants and limitations-page CONTROL/db_owner requirements are not fully aligned. Chapter 12 calls out the difference rather than silently lowering required privileges. |
| BigQuery staging | Tutorial and security guidance require a staging bucket; FAQ wording denies intermediate staging. Chapter 16 follows the concrete setup requirements and notes the discrepancy. |
| PostgreSQL support boundaries | Source-service and Fabric pages differ on replica topology, types, DDL, column names, and database-count scope. Chapter 18 identifies these differences and avoids universal claims. |
| MySQL setup | Tier names, identity type, and table-selection mutability differ between FAQ and setup guidance. Chapter 19 uses the concrete UAMI setup and records the conflicting claims. |
| SQL Server gateways | General prerequisites use conditional wording, while version-specific walkthroughs prescribe a gateway. The separate SQL MI 2022-policy requirement is explicit and is not inferred from SQL Server guidance. |
| Fabric SQL start/stop | Older overview text says mirroring cannot stop, while newer [start/stop REST guidance](https://learn.microsoft.com/fabric/database/sql/start-stop-mirroring-api) supports it. Chapter 25 follows the specific API guidance. |
| Dremio authentication | The tutorial includes Organizational account authentication beyond the overview's narrower list. Catalog authentication and storage credential vending are described separately. |
| API source changes | General troubleshooting says changing the source database is unsupported; the REST guide permits specific definition changes in `Initialized` or `Stopped`. The API chapter states those conditions. |
| Capacity SKU table | Live pricing and licensing list F4096/F8192, but the book retains the author's earlier explicit F2048 ceiling. This discrepancy is not silently treated as resolved. |
| Open Mirroring specification | Marker placement, metadata omission, CSV schema evolution, and some example JSON are inconsistent within public guidance. The book uses valid JSON and conservative, explicitly documented contracts, and distinguishes examples from guarantees. |

## 8 August 2026 (Delta table retention and VACUUM accuracy in Chapters 4 and 10)

### Technical corrections

- Chapter 4's Landing Zone section previously stated that processed files are removed after a flat 7 days, with no mention of VACUUM or configurability. Replaced this with a new "Delta Table Retention and VACUUM" subsection: mirroring automatically runs Delta VACUUM to remove old, unreferenced files once they fall outside the retention window; the window is configurable from 1 to 30 days; and the default differs by creation path, 1 day for mirrored databases created through the Fabric portal after mid-June 2025, 7 days for older mirrored databases or any mirror created through the REST API without an explicit value. Added the two configuration paths: the Settings > Delta table management tab in the portal, or the `retentionInDays` property on the REST API. Sources: [Retention for mirrored data](https://learn.microsoft.com/fabric/mirroring/overview#retention-for-mirrored-data) and [mirrored database REST API](https://learn.microsoft.com/fabric/mirroring/mirrored-database-rest-api#configure-data-retention).
- Updated Chapter 10's "Delta table writes and housekeeping" bullet to mention that the retention window is configurable, and pointed it at Chapter 4, Section 4.1 for the full detail instead of duplicating it.

## 8 August 2026 (Spelling, grammar, and factual review of Chapters 1-10)

### Editorial changes

- Full spelling and grammar pass across Chapters 1-10, mostly correcting artefacts left by direct file edits between sessions. Fixed contraction errors ("its" for "it's") in Chapters 1, 2, and 3; a subject-verb agreement error ("Microsoft do not support" and "the problems just gets worse"); missing articles ("a Mirroring solution", "an F4 capacity"); typos ("replies on" for "relies on", "unnessaray", "over looked", "in in UTC", "executes again Snowflake"); a doubled/garbled sentence in Chapter 4's mirrored-database-item description; and inconsistent product-name capitalisation ("Onelake", "mySQL", "Sharepoint", "Vnet").
- Chapter 3 needed the heaviest cleanup: rewrote a garbled sentence in the Push-Based Mirroring section, fixed a heading mistakenly set to H1 instead of H3 ("Backoff and Polling Cadence"), removed several stray escaped-asterisk artefacts (`\*\*\*`, `\*\*\*\*\*\*`) left over from a broken footnote reference, cleaned up two raw Microsoft Learn page titles used as link text, and removed a trailing stray backslash after the chapter's final navigation line.
- Restored the substance of two footnotes in Chapter 3 that had been reduced to bare, dangling asterisk markers with an orphaned explanation block after the chapter's navigation footer: folded "backoff is significantly more important than normal" and "shortcuts have no mirroring latency, but SQL analytics endpoint or MD Sync latency can still apply" directly into the sentences they annotate, then removed the now-empty footnote block.
- Chapter 5: corrected "The Replication Monitor tab" to "The Replication Status tab" for consistency with the tab's actual name, used correctly everywhere else in the chapter and book.
- Chapter 3: removed a promise that backoff scripts would appear "in the SQL Server 2016-2022 chapter" (Chapter 23), since that chapter does not currently contain them; Chapter 3's own backoff coverage already stands on its own.
- Verified Chapter 6's REST API status enumerations (`Initializing/Initialized/Starting/Running/Paused/Stopping/Stopped` for database-level status, `Initialized/Snapshotting/Replicating/Reseeding/Stopped/Failed` for table-level status) directly against the current Microsoft Learn REST API reference; both are accurate and are intentionally a different, more granular set of values than the Fabric portal's simplified Replication Status tab described in Chapter 5.

## 8 August 2026 (Removed redundant Backoff Algorithm section from Chapter 4)

### Editorial changes

- Removed Section 4.6, "The Backoff Algorithm," from Chapter 4, since the backoff mechanism is already fully covered in Chapter 3's "Backoff and Polling Cadence" section. Removed the section's Figure 4.4 diagram and its now-orphaned asset files.
- Preserved the section's one piece of content not duplicated elsewhere: moved the "Backoff is not a separate status value" clarification into Chapter 5's Replication Status Tab discussion, next to the status meanings it clarifies, with a pointer back to Chapter 3 for the backoff mechanism itself.
- Fixed Chapter 4's Section 4.2 cross-reference, which pointed to the now-removed "Section 4.6 and Chapter 5"; it now points to Chapter 5 only.

## 8 August 2026 (Simplified "change feed" terminology)

### Editorial changes

- Replaced "Fabric mirroring change feed" with the shorter "change feed" throughout the book's discussion of push-based mirroring: Chapter 3's Push-Based Mirroring section (bullets and both source tables), Chapter 11 (Azure SQL Database), Chapter 12 (Azure SQL Managed Instance), Chapter 24 (SQL Server 2025), Chapter 31's Open Mirroring use-case example, and the appendix's replication mechanism table and glossary entry (now "Change feed"). Left the distinct Azure Cosmos DB "Change Feed" reference in the appendix glossary untouched, since that is a different, unrelated Cosmos DB feature that Fabric mirroring explicitly does not use.
- Corrected a malformed Chapter 3 bullet for SQL Server 2025 (introduced by a direct file edit between sessions) that was missing the word "requires," the data gateway detail, and a closing period. It now reads: "SQL Server 2025 uses the change feed and requires Azure Arc plus a data gateway."
- Updated the two affected diagrams (Figure 11.1 and Figure 24.1) to use the shortened "Change feed" label, regenerated through the Excalidraw render pipeline and re-validated as native/editable.

## 8 August 2026 (New Chapter 15: Azure Monitor and Chapter 27: AWS Glue Catalog Mirroring)

### Editorial changes

- Added a new Chapter 15, "Azure Monitor," covering the Mirror Azure Monitor Public Preview feature: its connection-based architecture (no replication pipeline, no data copied), the three access paths (Eventhouse endpoint, OneLake shortcuts from Eventhouse, and Lakehouse shortcuts), authentication modes (workspace identity, service principal, organizational account), and Public Preview constraints including the approximately 500-table limit, new-data-only visibility, read-only access, and the two-step data purge process. Added a new native Excalidraw diagram (Figure 15.1). Sources: [Mirror Azure Monitor data in Microsoft Fabric](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/azure-monitor), [tutorial](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/azure-monitor-tutorial), and [troubleshooting guide](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/azure-monitor-troubleshoot).
- Added a new Chapter 27, "AWS Glue Catalog Mirroring," covering the AWS Glue Data Catalog Public Preview connector: its Iceberg REST Catalog architecture, IAM access-key authentication and required permissions, the public-internet-only network requirement, and limitations including the Iceberg-only table format requirement and the 500-table limit. Added a new native Excalidraw diagram (Figure 27.1). Sources: [AWS Glue catalog mirroring overview](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/aws-glue), [tutorial](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/aws-glue-tutorial), and [limitations](https://learn.microsoft.com/fabric/mirroring/catalog-mirroring/aws-glue-limitations).
- Updated Chapter 2's "Metadata Mirroring" section and comparison matrix to include Azure Monitor and AWS Glue alongside Azure Databricks and Dremio, noting that Azure Monitor uses a different, connection-based mechanism (Log Analytics Delta Parquet storage plus Eventhouse) rather than an Iceberg REST Catalog like Dremio and AWS Glue.
- Updated Chapter 3's shortcut-based source tables and the complete source-to-method reference table to include Azure Monitor and AWS Glue as shortcut-based (metadata mirroring) sources.
- To make room for the two new chapters, renumbered every chapter from the former Chapter 15 (Google BigQuery) through the former Chapter 25 (Dremio Catalog Mirroring) up by one, and every chapter from the former Chapter 26 (open mirroring introduction) through the former Chapter 31 (Common Issues and Troubleshooting) up by two. The book now runs Chapter 1 through Chapter 33: Part 2 (Source-Specific Mirroring Guides) now spans Chapters 11-27, and Part 3 (Open Mirroring) now spans Chapters 28-33. Renamed every affected chapter file and diagram asset folder to match, and updated every cross-reference, figure number, and navigation link throughout the book, including `docs/index.md`, `docs/appendix.md`, and the bare chapter-number tables in Chapter 3's method-comparison tables. Entries in this history log dated before today were not rewritten, since they are a record of the chapter numbers that were correct at the time each entry was written.
- Full validation after the renumbering: 0 broken links, 0 em dashes, chapter sequence 1-33 has no gaps or duplicates, every diagram folder and figure number matches its chapter, and all 53 diagrams (51 existing plus the 2 new) validate as native/editable Excalidraw files.

## 4 August 2026 (Part 2 documentation links and Network and Connectivity sections)

### Editorial changes

- Added Microsoft Learn citations throughout Chapters 11-25 (every source-specific chapter in Part 2). Chapters 14, 16, 17, 18, 21, and 24 had no Microsoft Learn links before this pass; the rest gained additional overview, tutorial, security, and FAQ references alongside their existing limitations links.
- Added a dedicated "Network and Connectivity" section to every chapter in Part 2, answering three questions consistently for each source: whether a data gateway is required (none, on-premises, VNet, or both), whether private endpoints are supported, and whether outbound-restricted or firewalled networks are supported.

### Technical corrections

- Corrected Chapter 16 (Oracle): the chapter previously stated that Oracle Cloud Infrastructure (OCI) hosted databases could use direct connectivity without a gateway. The official Oracle mirroring prerequisites list an on-premises data gateway as required for every supported environment, including OCI, Oracle Database@Azure, and Oracle Exadata, not only on-premises hosts. Updated the Nuances table, Setup Walkthrough, and new Network and Connectivity section accordingly.
- Added previously undocumented gateway support to Chapter 15 (Google BigQuery) and Chapter 18 (MySQL). Both connectors support an on-premises data gateway (BigQuery requires gateway version 3000.286.6 or later) and a VNet data gateway for network-isolated sources; the chapters had only described public/firewall-allow-list connectivity.
- Added the current Private Link caveat to Chapter 21 (Snowflake): native Private Link connectivity between a Fabric workspace and Snowflake is not yet available. A VNet data gateway or on-premises data gateway is the current path for private connectivity.
- Chapter 11 (Azure SQL Database): noted that the `sys.sp_help_change_feed` system stored procedure can be used to inspect the current change feed configuration.

## 4 August 2026 (Chapter 10 SKU correction, FAQ rewrite, and proofreading pass)

### Technical corrections

- Removed the F4096 and F8192 rows from Chapter 10's Fabric capacity SKU table, per direct correction. The current [Understand Microsoft Fabric licenses](https://learn.microsoft.com/fabric/enterprise/licenses) page still lists these two SKUs; this book follows the correction that they are not available capacities, so the table now stops at F2048.

### Editorial changes

- Rewrote Chapter 10's "Frequently Asked Questions" section (formerly Section 10.5). Removed the standalone Q&A format and folded its unique details into the sections they belong to: the trial-capacity caveat moved into Section 10.2's mirrored-storage bullet, and the pause/resume troubleshooting link moved into Section 10.3's storage bullet. The remaining FAQ items duplicated points already made elsewhere in the chapter and were dropped rather than repeated. "Planning Capacity for Mirroring" is now Section 10.5.
- Added a new bullet on on-premises and VNet data gateway hosting costs to Section 10.4, and cleaned up two duplicate, ungrammatical blockquotes about capacity throttling that had been introduced by direct edits to the chapter file; folded the single correct point into Section 10.1's capacity requirement sentence instead.
- Ran a full spelling and grammar pass across every page edited this session. Fixes included: two grammar errors in README.md ("one of Product Manager" and "its supports"), a truncated sentence in Chapter 3 missing "+ data gateway", a run-on sentence and two "its/it's" contraction errors in Chapter 3, an inconsistent table row in Chapter 3, a capitalisation slip ("Onelake"), a mangled sentence and inconsistent product name ("Fabric SQL Warehouse" corrected to "Fabric Data Warehouse") in Chapter 4, restored a "Backoff is not a separate status value" clarification in Chapter 4 that had been dropped by a direct file edit, removed two stray `<br />` tags and a broken heading fragment ("### v") in Chapter 4, and an "its/it's" and missing-article fix in Chapter 5.

## 3 August 2026 (New Chapter 10: Billing and Capacity Management)

### Editorial changes

- Added a new Chapter 10, "Billing and Capacity Management," covering Fabric capacity and Capacity Units, what mirroring includes for free (core replication compute, mirrored storage up to 1 TB per purchased CU, Delta table writes and housekeeping), what is billed separately (storage beyond the free allowance or while paused, querying mirrored data, extended capabilities, initial setup), source-side and network costs that sit outside Fabric billing, a short FAQ, and capacity-planning guidance. Sources: [Cost of mirroring](https://learn.microsoft.com/fabric/mirroring/overview#cost-of-mirroring), [Billing for extended capabilities in Mirroring](https://learn.microsoft.com/fabric/mirroring/extended-capabilities-billing), and [Understand Microsoft Fabric licenses](https://learn.microsoft.com/fabric/enterprise/licenses). Cross-references the existing Chapter 9, Section 9.4 extended-capabilities billing table rather than duplicating it. Added a new native Excalidraw diagram (Figure 10.1) illustrating what is free compared with what is billed.
- To make room for the new chapter directly after Chapter 9, renumbered every chapter from the former Chapter 10 (Azure SQL Database) through the former Chapter 30 (Common Issues and Troubleshooting) up by one, so the book now runs Chapter 1 through Chapter 31. Part 2 (Source-Specific Mirroring Guides) now spans Chapters 11-25, and Part 3 (Open Mirroring) now spans Chapters 26-31. Renamed every affected chapter file and diagram asset folder to match, and updated every cross-reference, figure number, and navigation link throughout the book, including `docs/index.md`, `docs/appendix.md`, and the bare chapter-number tables in Chapter 3's method-comparison tables. Entries in this history log dated before today were not rewritten, since they are a record of the chapter numbers that were correct at the time each entry was written.

## 3 August 2026 (Chapter 8 metadata sync note)

### Product status

- Added a note to Chapter 8's "SQL Analytics Endpoint" section explaining that query freshness through the endpoint depends on a separate background **metadata sync** process, not only on mirroring replication speed, and that this can add a short additional delay beyond mirroring lag. Mentioned the newer low-latency metadata sync option in preview and the available manual refresh paths (portal, REST API, T-SQL stored procedure). Source: [SQL analytics endpoint metadata sync](https://learn.microsoft.com/fabric/data-engineering/sql-analytics-endpoint-metadata-sync).

## 3 August 2026 (Chapter 5 corrections: tab name, schema, metrics)

### Technical corrections

- Corrected Chapter 5 and Chapter 30's references from "Monitor replication" to the actual **Replication Status** tab name on the mirrored database item. Updated Figures 5.1 and 5.2 (`diagram-01.excalidraw`, `diagram-02.excalidraw`) to match.
- Corrected and completed the `MirroredDatabaseTableExecution` schema table in Chapter 5 against the [Mirrored database operation logs reference](https://learn.microsoft.com/fabric/mirroring/monitor-logs). Added the missing `CustomerTenantId` column and removed the "Columns not used for mirroring" section: every column in the reference table is part of the schema, so singling some out as "not used for mirroring" was misleading. Columns marked "Not applicable" in the official reference are now noted as such inline in the main table instead of in a separate section.
- Removed the "Backoff or retry behaviour" row from Chapter 5's Key Metrics table. It is not a status or field visible in the Replication Status tab or in the Workspace Monitoring logging schema, so it did not belong in a table of observable metrics.

## 3 August 2026 (Chapter 5 Alerting section)

### Technical corrections

- Removed Chapter 5's "Azure Monitor Note" section. Fabric Mirroring has no Azure Monitor support to caveat; Workspace Monitoring and the Fabric REST API are the only documented monitoring paths, so the note no longer applies.

### Product status

- Added a new "Alerting with Fabric Activator" section to Chapter 5, describing how to build a Real-Time Dashboard tile over the Workspace Monitoring `MirroredDatabaseTableExecution` table, attach a Fabric Activator rule to it (for example, on `ErrorType` or `ReplicatorBatchLatency`), and trigger an email or Microsoft Teams notification. Sources: [What is Fabric Activator?](https://learn.microsoft.com/fabric/real-time-intelligence/data-activator/activator-introduction) and [Create Activator alerts from a Real-Time Dashboard](https://learn.microsoft.com/fabric/real-time-intelligence/data-activator/activator-get-data-real-time-dashboard).

### Editorial changes

- Updated Figure 5.1 (Monitoring options overview) and Figure 5.2 (Monitoring decision flow) to reference Fabric Activator instead of a generic "scheduled checks and alerts" box and a stale "REST API polling plus Logic Apps or Power Automate" branch.
- Updated the "Monitoring Best Practices" and "Summary" sections to reference Fabric Activator as the recommended alerting mechanism.

## 3 August 2026 (Chapter 5 monitoring correction)

### Technical corrections

- Corrected Chapter 5's claim that mirrored databases are monitored from a "Monitoring tab" in the Fabric portal. There is no such tab. The correct feature is the **Monitor replication** view inside the mirrored database item itself. Added a note distinguishing this from the Fabric-wide **Monitoring hub** (opened via **Monitor** in the navigation pane), which does not cover mirrored databases as an item type. Sources: [Monitor mirrored database replication](https://learn.microsoft.com/fabric/mirroring/monitor) and [Monitoring hub](https://learn.microsoft.com/fabric/admin/monitoring-hub).
- Updated Figures 5.1 and 5.2 (`diagram-01.excalidraw`, `diagram-02.excalidraw`) to relabel "Monitoring tab" as "Monitor replication".
- Chapter 30: updated two references from "monitoring dashboard/UI" to the mirrored database item's "Monitor replication" view for consistency.

### Editorial changes

- Added direct links to the Fabric mirroring REST API reference and the Workspace Monitoring setup section in Chapter 5, per general guidance that citing public Microsoft documentation inline helps confirm accuracy.

## 3 August 2026 (OneLake security addition)

### Product status

- Added a new "OneLake Security for Mirrored Databases (Preview)" subsection to Chapter 4, Section 4.5. OneLake data access roles now support all mirrored item types (table/folder-level roles, Viewer/Read-permission scope, Admin/Member/Contributor bypass, DefaultReader role, shortcut inheritance). Sources: [Manage OneLake security for Mirrored Databases (Preview)](https://community.fabric.microsoft.com/t5/Fabric-Updates-Blog/Manage-OneLake-security-for-Mirrored-Databases-Preview/ba-p/5172384) and [Get started with OneLake security](https://learn.microsoft.com/fabric/onelake/security/get-started-security).

### Editorial changes

- Updated Figure 4.3 (Section 4.5 security diagram) to add a new "OneLake security roles" box in the access-control-layers chain, between "Item permissions" and "SQL permissions on endpoint".

## 3 August 2026 (Backoff correction)

### Technical corrections

- Corrected "Backoff" being presented as a formal replication status. Per the [Monitor mirrored database replication](https://learn.microsoft.com/fabric/mirroring/monitor) documentation, the real database-level statuses are Running, Running with warning, Stopping/Stopped, Failed, and Paused. Backoff is retry behaviour that happens during Running or Running with warning, not a distinct status value.
- Chapter 4: fixed the "Replication States" table (Section 4.6) to list the five real statuses instead of including "Backoff" as one. Relabelled the "Replicator Lifecycle" diagram and bullet list (Section 4.2) from "Backoff" to "Retrying (backoff)" and added a note that this lifecycle model is conceptual, not the literal portal/API status list.
- Chapter 5: corrected the monitoring status list, which used "Error" instead of the documented "Failed" and omitted "Paused".
- Chapter 30: rewrote the "Backoff State Handling" troubleshooting section (now "Diagnosing Backoff and Retry Behaviour"), which incorrectly told readers to look for a literal "Backoff" status in the monitoring dashboard. Updated the troubleshooting decision tree diagram's "Backoff State" node to "Backoff / Retrying" for the same reason.
- Chapter 16 and the appendix glossary: reworded remaining "backoff state" references for consistency.

## 3 August 2026 (replication model rename and Cosmos DB correction)

### Technical corrections

- Reclassified Azure Cosmos DB back to push-based in Chapter 3 and Chapter 12. Continuous Backup captures every insert, update, and delete asynchronously on the source side without Fabric polling for changes, which fits this book's push definition. This corrects the 1 August 2026 change below, which had reclassified it as pull or polling-based.

### Editorial changes

- Renamed Chapter 3's "planning model" terminology to "replication model" throughout (the book-defined push/pull-or-polling/shortcuts framework, not an official Microsoft taxonomy). Updated the model description, both comparison tables' concern-column headers, and the chapter summary to match.

## 1 August 2026

### Technical corrections

- Corrected Chapter 3's Snowflake polling-sequence diagram (Figure 3.3a): the change batch now flows directly from Snowflake to the OneLake landing zone, instead of an incorrect round trip through the Fabric replicator. Updated the surrounding text to match.
- Reclassified Azure Cosmos DB in Chapter 3 as pull or polling-based rather than push-based. Fabric reads Continuous Backup on its own schedule; the source does not push changes to Fabric. This matches Chapter 12 and removes an inconsistency between Chapter 3's own tables.
- Corrected two inconsistent method labels in Chapter 3's source-to-method reference table (Azure SQL Managed Instance with the SQL Server 2022 update policy, and SQL Server 2016-2022) to read "Pull or polling-based" instead of "Push" and "Poll".
- Fixed placeholder chapter cross-references in Chapter 3's source tables that showed a raw " " instead of the chapter number.

### Editorial changes

- Added a missing "## Overview" section to Chapter 2, matching the pattern used in every other chapter.
- Fixed a mislabeled "## Mirroring" heading in Chapter 2 (now "## Open Mirroring") and cleaned up grammar in that chapter.
- Removed stray " " spacer tags from Chapter 3.

## 30 July 2026

### Product status

- Dremio catalog mirroring now has a published Microsoft Learn tutorial and limitations page. Added a dedicated Chapter 24 covering setup, the 500-table limit, the public-internet-only requirement, and Iceberg-to-Delta conversion. Still Public Preview.
- SharePoint List mirroring is now a native, first-party Public Preview connector (Microsoft's official classification is database mirroring), configured through **+ New → Mirrored SharePoint Online List (preview)** in the Fabric portal. It is no longer a do-it-yourself Open Mirroring pattern built on the Microsoft Graph API. Chapter 19 was rewritten to match.
- SharePoint List mirroring uses a hybrid mechanism: list row data replicates into Delta tables, while Document Library data is exposed through OneLake shortcuts.
- Confirmed Google BigQuery and Azure Database for MySQL mirroring remain Public Preview; production workloads are not supported for BigQuery during preview.
- Confirmed the SQL Server mirroring documentation remains a single article covering both the SQL Server 2016-2022 and SQL Server 2025 paths, consistent with this book's Chapter 21/22 split.

### Technical corrections

- Renumbered the Open Mirroring chapters from 24-29 to 25-30 to make room for the new Dremio chapter (Chapter 24), which now sits at the end of Part 2 alongside the other source-specific guides.
- Removed the Microsoft Graph API delta-query code sample from the SharePoint chapter because the native connector does not require custom extraction code.
- Corrected the Chapter 2 mirroring-type comparison so SharePoint List is listed under database mirroring (with a note on its hybrid shortcut behaviour) rather than as an Open Mirroring example.
- Corrected Chapter 3's method classification so SharePoint List is described as a hybrid case (pull-based for list rows, shortcuts for Document Library files) rather than being omitted from the planning tables.

### Editorial changes

- Updated the appendix source matrix, table of contents, and cross-references throughout the book for the new chapter numbering and the SharePoint List correction.

## 15 July 2026

### Product status

- Google BigQuery and Azure Database for MySQL mirroring are Public Preview.
- Dremio catalog mirroring is Public Preview. A source chapter is planned.
- Azure Databricks catalog mirroring is Generally Available.
- Delta change data feed and Mirroring Views are Preview extended capabilities.
- Mirroring Views supports Snowflake only and refreshes on an approximately 12-hour cycle.
- Billing for extended capabilities resumed during the week of 25 May 2026.
- String values up to 16 MB apply to tables created after 18 November 2025. Earlier tables may need recreation.

### Technical corrections

- Standardised the book on the three Fabric mirroring types: database mirroring, metadata mirroring, and open mirroring.
- Separated SQL Server 2016-2022 from SQL Server 2025 because they use different mirroring paths.
- Corrected Azure Cosmos DB replication to use Continuous Backup.
- Corrected Azure SQL Database replication to use external mirroring rather than user-enabled CDC.
- Corrected Google BigQuery replication to use change history through the `CHANGES` table-valued function.
- Corrected SAP replication to use SAP Datasphere replication flow through ADLS Gen2.
- Replaced the obsolete SQL Server 2016-2022 mirroring-agent model with the supported data-gateway and CDC path.
- Added the Azure Arc, managed identity, and data-gateway requirements for SQL Server 2025.
- Clarified that Azure Databricks and Dremio use metadata synchronisation and OneLake shortcuts rather than copying source data into OneLake.
- Clarified that stopping and restarting database mirroring triggers a full reseed.
- Clarified that the SQL analytics endpoint is read-only for mirrored data.
- Added the warning that source security settings do not propagate automatically to Fabric.
- Updated monitoring guidance to use the mirrored database monitoring view, Workspace Monitoring with Eventhouse and KQL, and the Fabric REST API.
- Removed unsupported ARM and Bicep deployment guidance.

### Editorial changes

- Reworked the contents and appendix around source, mirroring type, replication method, and availability.
- Replaced unsupported or ambiguous claims with public documentation references.
- Began a full style refresh based on the concise, reader-focused format used in the repository README.

## Earlier Product Milestones

- **May 2023**: Microsoft Fabric was announced at Build.
- **November 2023**: Mirroring was previewed at Ignite for Azure SQL Database, Azure Cosmos DB, and Snowflake.
- **March 2024**: Azure SQL Database, Azure Cosmos DB, and Snowflake mirroring entered Public Preview.
- **November 2024**: Azure SQL Database and the Mirrored Database REST API reached General Availability. Azure SQL Managed Instance and Open Mirroring entered Preview.
- **2025**: Azure SQL Managed Instance, Azure Cosmos DB, Snowflake, Azure Database for PostgreSQL, SQL Server, and Azure Databricks metadata mirroring reached General Availability.
- **2026**: Oracle and SAP Datasphere mirroring reached General Availability at FabCon in March. Dremio catalog mirroring entered Public Preview, and Fabric SQL Database mirroring reached General Availability.
