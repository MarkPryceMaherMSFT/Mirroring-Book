# Appendix B: Data Gateway Reference

> **Purpose:** Check which gateway, if any, each source needs, and what each gateway needs before you install or create it.

Gateway support belongs to each mirroring connector, not to the database product. A gateway that works for Power Query, pipelines or Copy job does not mean mirroring supports it. Data gateways are also different from Azure VPN Gateway, managed private endpoints and the Azure Data Factory self-hosted integration runtime.

There are two kinds:

- **On-premises data gateway:** Windows software that you install on a machine that can reach the source. The machine can be on-premises or a cloud VM.
- **VNet data gateway:** a Microsoft-managed gateway that runs in a delegated subnet of your Azure virtual network. There is nothing to install.

For a step-by-step gateway setup for SQL sources, see [The SQL Server Family: Shared Setup and Comparison](../part-2-sources/12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md).

## Gateway support by source

What the entries mean:

- **Required:** mirroring needs a gateway. Where both columns say Required, either kind works.
- **Supported:** use it to reach a private source. A source that Fabric can reach over a public route needs no gateway.
- **Not supported:** Microsoft excludes this gateway for this source.
- **No documented option:** Microsoft documents no gateway route. Plan for a public route.
- **Not needed:** Fabric or the source application handles the connection.

| Source | VNet data gateway | On-premises data gateway | Notes |
| --- | --- | --- | --- |
| [Azure SQL Database](../part-2-sources/13%20-%20Azure%20SQL%20Database.md) | Supported | Supported | The gateway carries the connection. The database publishes changes to OneLake with its own managed identity. |
| [Azure SQL Managed Instance](../part-2-sources/14%20-%20Azure%20SQL%20Managed%20Instance.md) (always-up-to-date or SQL Server 2025 update policy) | Supported | Supported | As for Azure SQL Database: the instance publishes with its system-assigned managed identity. |
| Azure SQL Managed Instance (SQL Server 2022 update policy) | Required | Required | A gateway is mandatory, even for a public instance. Follow [SQL Server 2016–2022](../part-2-sources/15%20-%20SQL%20Server%202016%E2%80%932022.md). |
| [SQL Server 2016–2022](../part-2-sources/15%20-%20SQL%20Server%202016%E2%80%932022.md) | Supported | Supported | Plan for a gateway: the setup walkthrough uses one. Snapshot and CDC reads go through it. |
| [SQL Server 2025](../part-2-sources/16%20-%20SQL%20Server%202025.md) | Supported | Supported | Plan for a gateway: the setup walkthrough uses one. Publishing to OneLake uses the Azure Arc managed identity, not the gateway. |
| [SQL database in Fabric](../part-2-sources/17%20-%20SQL%20Database%20in%20Fabric.md) | Not needed | Not needed | Mirroring is built in. |
| [Oracle](../part-2-sources/18%20-%20Oracle.md) | Not supported | Required | Required even for cloud-hosted Oracle. The data-path publisher needs current OCMT on the gateway; verify the chapter's failover limitations. |
| [Azure Database for PostgreSQL](../part-2-sources/19%20-%20Azure%20Database%20for%20PostgreSQL.md) | Supported | No documented option | Use the VNet data gateway for a private or VNet-integrated server. Public connections also work. |
| [Azure Database for MySQL](../part-2-sources/20%20-%20Azure%20Database%20for%20MySQL.md) | Not supported | No documented option | The setup uses no gateway. The server publishes with a user-assigned managed identity. |
| [Fabric HorizonDB](../part-2-sources/21%20-%20Fabric%20HorizonDB.md) | Not needed | Not needed | Eligible tables mirror automatically when Federated Analytics is enabled. |
| [Snowflake](../part-2-sources/22%20-%20Snowflake.md) | Supported | Supported | The unload to OneLake and Iceberg shortcut reads have their own access rules. |
| [Google BigQuery](../part-2-sources/23%20-%20Google%20BigQuery.md) | Supported | Supported (3000.286.6 or later) | Staging in Google Cloud Storage and `CHANGES` polling still apply. |
| [Azure Cosmos DB](../part-2-sources/24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md) | Supported for private accounts | No documented option | The gateway creates and tests the connection to a private account. Plan your network on the basis that replication runs in Fabric. |
| Cosmos DB in Microsoft Fabric | Not needed | Not needed | Mirroring is automatic. |
| [Azure Databricks Unity Catalog](../part-2-sources/26%20-%20Azure%20Databricks%20Unity%20Catalog.md) | Supported | Not supported | Create the gateway in the region of the Databricks workspace. Access to the table storage needs its own setup. |
| [Dremio](../part-2-sources/27%20-%20Dremio.md) | No documented option | No documented option | The Dremio project and all table storage must be reachable over the public internet, with authentication. |
| [AWS Glue](../part-2-sources/28%20-%20AWS%20Glue.md) | No documented option | No documented option | The Glue endpoint and every Amazon S3 location must be reachable over the public internet. |
| [Google Lakehouse Runtime Catalog](../part-2-sources/29%20-%20Google%20Lakehouse%20Runtime%20Catalog.md) | No documented option | No documented option | The catalog and every Google Cloud Storage location must be reachable over the public internet. |
| [Azure Monitor](../part-2-sources/30%20-%20Azure%20Monitor.md) | No documented option | No documented option | Fabric reads existing Log Analytics data through shortcuts. |
| [SAP via SAP Datasphere](../part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md) | No documented option | Not needed | Datasphere writes to ADLS Gen2. SAP Cloud Connector is an SAP component, not a Fabric gateway. |
| [SharePoint List](../part-2-sources/32%20-%20SharePoint%20List.md) | No documented option | No documented option | Mirroring covers SharePoint Online lists. Do not plan on SharePoint Server. |
| [Dataverse Link to Fabric](../part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md) | Not needed | Not needed | Dataverse manages the replica and the shortcuts. The chapter covers its network rules. |
| [Dynamics 365 Business Central](../part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md) | Not needed | Not needed | Business Central publishes to the open mirrored database itself. |
| [Open Mirroring](../part-3-open-mirroring/39%20-%20Building%20a%20Reliable%20Publisher.md) | Not needed | Not needed | No gateway requirement. Your publisher must reach both the source and OneLake. |

## Fabric network controls that also apply

A gateway solves only the route to the source. These Fabric controls apply on top of it:

- **Inbound protection (Private Link).** The lists for blocking public access differ. [Tenant-level Private Link](https://learn.microsoft.com/fabric/security/security-private-links-overview#mirrored-database) lists Open Mirroring, Azure Cosmos DB, Azure SQL Managed Instance, SAP, SharePoint List and SQL Server 2025. [Workspace-level Private Link](https://learn.microsoft.com/fabric/security/security-workspace-level-private-links-support#mirrored-database-support) additionally lists Azure SQL Database. Check the source's documented publishing route; a gateway alone does not grant inbound access to OneLake. For Open Mirroring into a workspace that denies public inbound access, use the workspace FQDN over Private Link.
- **On-premises gateways and Private Link.** Microsoft does not support the on-premises data gateway with tenant-level Azure Private Link turned on, and registering a new gateway fails. Use the VNet data gateway for Private Link designs ([Install an on-premises data gateway](https://learn.microsoft.com/data-integration/gateway/service-gateway-install)).
- **Outbound access protection (Preview).** For mirrored catalogs (AWS Glue, Azure Monitor, Dremio and Google), you allow or block each catalog provider as a whole, not individual endpoints. No extra storage rule is needed. This does not add private connectivity, so the catalog and its storage must still be publicly reachable. See [outbound access protection for mirrored catalogs](https://learn.microsoft.com/fabric/security/workspace-outbound-access-protection-mirrored-catalogs-snowflake-database).
- **Network security perimeter (Preview).** Azure SQL Database mirroring can run inside an Azure network security perimeter; [Azure SQL Database](../part-2-sources/13%20-%20Azure%20SQL%20Database.md) has the rules. Do not apply its bootstrap procedure to SQL MI or Arc-enabled SQL Server.
- **Diagnostics.** Gateway logs and connection tests do not show replication health. Use [Monitoring a Mirrored Database](../part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md) for that.

Keep four things separate when you plan access: gateway administration, connection ownership, workspace and item permissions, and source credentials. Do not open a firewall or disable a tenant policy just to make a connection test pass.

## On-premises data gateway

### Machine requirements

- Use **standard mode**. Personal mode works only with Power BI.
- Minimum: .NET Framework 4.8; Windows 10, Windows 11, or Windows Server 2019, 2022 or 2025; and 4 GB of disk space for performance logs.
- Recommended: an 8-core CPU, 8 GB of memory, 64-bit Windows Server, and SSD storage for spooling.
- Install on an always-on machine that you administer, preferably on a wired network. Do not use a laptop, a domain controller, Windows Server Core or a Windows container.
- Store the recovery key safely and name an owner for the gateway. Microsoft cannot recover the key for you.
- For high availability, add cluster members on separate machines and keep them on the same version. Check the source chapter first: a cluster does not make every publisher fail over safely.

### Network path

- The gateway makes outbound connections to Azure Relay and needs no inbound port. It also needs a route to the source. Test both with the network ports test in [Adjust communication settings for the on-premises data gateway](https://learn.microsoft.com/data-integration/gateway/service-gateway-communication).
- HTTPS mode affects only the Azure Relay connection. Source traffic, and any publishing the source does to OneLake, use their own routes and ports.
- If you use a proxy, configure it for the gateway service and its worker processes, not only for your browser. See [Configure proxy settings for the on-premises data gateway](https://learn.microsoft.com/data-integration/gateway/service-gateway-proxy).
- Do not turn off certificate checks or copy allowlists from other workloads as a fix.

### Versions and updates

- Microsoft supports the last six monthly releases; the November 2026 release is 3000.342. Install the latest release listed in [Currently supported monthly updates to the on-premises data gateway](https://learn.microsoft.com/data-integration/gateway/service-gateway-monthly-updates).
- A minimum build named in a source chapter, such as 3000.286.6 for BigQuery or 3000.282.5 for Oracle, is a floor, not a recommendation.
- Builds released before May 2026 lack the [gateway sign-in update](https://learn.microsoft.com/data-integration/gateway/service-gateway-update-signin). They can fail when you install, recover, update or administer the gateway.
- Update one cluster member at a time: drain it, update it, and return it to service. Finish with all members on the same version. The built-in and PowerShell updates need a November 2025 or later build already installed. See [Update an on-premises data gateway](https://learn.microsoft.com/data-integration/gateway/service-gateway-update).

## VNet data gateway

### Subnet and permissions

- The VNet data gateway supports Fabric Mirroring as a workload, but only for the sources marked Supported or Required in the table above.
- The [gateway creation guide](https://learn.microsoft.com/data-integration/vnet/create-data-gateways) lists Fabric capacities, P SKUs and A4 or larger for the gateway itself. The mirroring workspace still needs a capacity that supports Fabric items; an A SKU alone does not provide that. Microsoft recommends F8 or higher for provisioned Fabric use.
- Register the `Microsoft.PowerPlatform` resource provider in the subscription.
- You need the `Microsoft.Network/virtualNetworks/subnets/join/action` permission on the virtual network.
- Use a dedicated IPv4 subnet delegated to `Microsoft.PowerPlatform/vnetaccesslinks`. Do not share it with other services, add IPv6 addresses or use a reserved name such as `GatewaySubnet`.
- Size the subnet with room to grow. Azure reserves five addresses in every subnet, and each gateway member needs one more. Some sources set a minimum, such as `/27` for Azure Cosmos DB.
- The gateway runs in the virtual network's region, and its metadata is stored in your tenant's home region. Check region availability and each source's region rule.
- DNS, routes, peering, network security groups, Microsoft Entra sign-in and certificate validation must all work from the subnet. A private endpoint does not provide outbound access for authentication; add NAT or another outbound route where the source chapter requires one.

### Running the gateway

- A cluster can have up to 11 members.
- [Autoscaling](https://learn.microsoft.com/data-integration/vnet/auto-scale-vnet), listed in Preview, adjusts active nodes within a configured range. The gateway initially starts at the configured maximum; allow subnet space for that maximum and verify scaling with your workload.
- The gateway pauses after a period of inactivity: 30 minutes by default, up to 24 hours. There is no always-on setting. After a pause, the first request waits two to three minutes while the gateway starts.
- Each running member uses 4 CUs of the linked capacity, including idle time before the timeout. See [Cost and Capacity](../part-1-concepts/11%20-%20Cost%20and%20Capacity.md).
- Enterprise certificates and proxies are supported. Upload individual certificate files, not a multi-certificate bundle.
- Gateway roles (Admin, Connection creator) are separate from connection roles (Owner, User). Grant each one on purpose.
- Removing a gateway is not a repair step. After you remove one, the final subnet and virtual network cleanup can take 48–72 hours.

## Further reading

- [Currently supported monthly updates to the on-premises data gateway](https://learn.microsoft.com/data-integration/gateway/service-gateway-monthly-updates)
- [Install an on-premises data gateway](https://learn.microsoft.com/data-integration/gateway/service-gateway-install)
- [Update an on-premises data gateway](https://learn.microsoft.com/data-integration/gateway/service-gateway-update)
- [What is a virtual network (VNet) data gateway?](https://learn.microsoft.com/data-integration/vnet/overview)
- [Create virtual network data gateways](https://learn.microsoft.com/data-integration/vnet/create-data-gateways)
- [Manage virtual network data gateways](https://learn.microsoft.com/data-integration/vnet/manage-data-gateways)
- [High availability and load balancing for VNet data gateways](https://learn.microsoft.com/data-integration/vnet/high-availability-load-balancing)
- [VNet data gateway pricing (business model)](https://learn.microsoft.com/data-integration/vnet/data-gateway-business-model)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Appendix A: Supported Sources, Which Chapter, and Glossary](source-matrix.md)
