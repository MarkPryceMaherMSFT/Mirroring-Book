# Chapter 8: Deploying Mirrored Databases with CI/CD

> **Part 1: Concepts and Architecture**
>
> **Purpose:** Choose a repeatable way to deploy mirrored databases from development to production, and avoid the identity and connection traps that stall a release.

**Part index:** [Chapters in Part 1](readme.md)

Git integration, deployment pipelines, the fabric-cicd library, Terraform and the REST API can all deploy a mirrored database. Each deploys the item's definition: which source to mirror, which tables, and with what settings. None copies mirrored data; each environment takes its own snapshot from its own source.

These routes apply to mirrored database items supported by the Mirroring CI/CD contract. Automatic Fabric database mirrors, catalog integrations and application-managed links must follow their parent-item or source-specific deployment guidance.

The routes deploy the *item*. They do not create what it depends on: Fabric connections, gateway bindings, source permissions, or source-side setup such as a Dataverse link, an SAP Business Data Cloud Connect share or the Business Central extension. Script or document those separately, and check them before you start mirroring.

![A Git repository in Azure DevOps or GitHub syncs both ways with the Dev workspace; deployment pipelines then promote from Dev to Test and from Test to Prod](../assets/diagrams/chapter-07/diagram-01.png)

*Figure 8.1: Git integration and deployment pipelines for mirrored databases.*

## Choose a deployment route

| Route | Best for | Watch out for |
| --- | --- | --- |
| Git integration with deployment pipelines | Teams that want no code | Deployment pipelines [can't connect to workspaces that deny inbound public access](https://learn.microsoft.com/fabric/security/security-workspace-level-private-links-support). |
| [fabric-cicd](https://microsoft.github.io/fabric-cicd/latest/) (Python) | Code-first teams deploying from a repository | Set the item scope and environment values in `parameter.yml` as applicable. Pin the version and verify item support. |
| Terraform (Fabric provider) | Estates already managed with Terraform | Terraform does not start the mirror. |
| REST API, including bulk export and import of definitions | Full control of ordering and substitution | You write the waits and retries yourself ([Automating Mirroring with the REST API](07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md)). |

Built-in CI/CD is not available for Azure Cosmos DB mirrors; see the [Azure Cosmos DB mirroring FAQ](https://learn.microsoft.com/fabric/mirroring/azure-cosmos-db-faq).

## Git integration

Connect the workspace to a cloud-hosted Git repository in Azure DevOps, GitHub or GitHub Enterprise, then commit changes or update the workspace under **Source control**. The tenant setting **Users can synchronize workspace items with their Git repositories** (and its GitHub equivalent) must be on. Azure DevOps connections can authenticate with a service principal.

Each mirror becomes a folder named `<display name>.MirroredDatabase` with two files:

- `mirroring.json`: the definition, described in [Automating Mirroring with the REST API](07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md).
- `.platform`: item metadata that Fabric generates.

![Repository tree with two folders, DemoAzureSQLDB-AWLT.MirroredDatabase and SnowflakeSample.MirroredDatabase, each containing a .platform file and a mirroring.json file, plus a README.md](../assets/setup/chapter-07/mirrored-item-git-representation.png)

*Figure 8.2: How mirrored databases appear in a Git repository. Image: Microsoft, from [CI/CD for mirrored databases in Fabric](https://learn.microsoft.com/fabric/mirroring/mirrored-database-cicd), CC BY 4.0.*

Git holds the connection ID, never the credentials, which stay in the Fabric connection. Swap the ID when you promote (see [Promote between environments](#promote-between-environments)).

Only the mirrored database item is tracked. Its SQL analytics endpoint, views and other child objects are not, and deployment pipelines do not deploy them, so keep scripts for them in the repository and run them after each deployment (see [Using Mirrored Data](09%20-%20Using%20Mirrored%20Data.md)).

If someone changes the table selection in the portal of a Git-connected workspace, `mirroring.json` shows as an uncommitted change to `mountedTables`. Commit it or undo it before the next update from Git, or the two versions will conflict.

## Deployment pipelines

1. Create a deployment pipeline and assign a workspace to each stage, such as development, test and production.
1. Compare the stages, select the mirrored database and select **Deploy**. A warning that its generated SQL analytics endpoint is unsupported is expected in this contract; confirm the mirrored item deploys successfully. Do not ignore other warnings or failures.
1. To mirror a different source in the target stage, open **Deployment rules** on that stage, select the mirrored database, then **Data source rules** > **+ Add rule**. Enter the target connection ID, and the database name if your source type needs one. The connection ID is under **Manage connections and gateways** > your connection > **Settings**.
1. Deploy again. Rules take effect only on the next deployment.
1. Grant the source's managed identity access if the source needs it, then start mirroring. Deployment never starts a mirror.

## Terraform

The `fabric_mirrored_database` resource takes the definition from a template file and fills in tokens:

```hcl
resource "fabric_mirrored_database" "sales_mirror" {
  workspace_id = var.workspace_id
  display_name = "Sales Database Mirror"
  format       = "Default"

  definition = {
    "mirroring.json" = {
      source = "${path.module}/mirroring.json.tmpl"
      tokens = {
        CONNECTION_ID = var.sql_connection_id
      }
    }
  }
}
```

The template is an ordinary `mirroring.json` with a placeholder where the connection ID goes. This one mirrors every table in an Azure SQL database:

```json
{
  "properties": {
    "source": {
      "type": "AzureSqlDatabase",
      "typeProperties": {
        "connection": "{{ .CONNECTION_ID }}"
      }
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

- Start from a definition exported from a working mirror (`getDefinition`) and replace only the values that change between environments.
- Table selection belongs in the template's `mountedTables` array, not in Terraform attributes.
- `definition_update_enabled` defaults to `true`, so a change to the template or a token is sent through `updateDefinition`. A new connection ID or database name is accepted only while the mirror is `Initialized` or `Stopped`.
- Terraform has no start action. After `terraform apply`, grant the source identity and call `startMirroring`, for example with the script in [Automating Mirroring with the REST API](07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md).
- Pin the provider version and check the [resource schema](https://registry.terraform.io/providers/microsoft/fabric/latest/docs/resources/mirrored_database) for the version you use.

## Identity and permissions

**Prefer an automation identity where the connector and deployment route support it.** Mirrored database ownership cannot be transferred through the mirrored database's documented controls. If the owner becomes invalid and the mirror stops, plan recreation and a new snapshot. The owner, source connection and publishing identity are separate; an automation owner does not make every source authentication method unattended.

To set up a service principal:

1. **Register an application** in Microsoft Entra ID with a certificate or a federated credential (GitHub OIDC or Azure DevOps workload identity) rather than a client secret.
1. **Allow it in Fabric.** Turn on **Service principals can call Fabric public APIs** and, if the release creates connections, workspaces or deployment pipelines, **Service principals can create workspaces, connections, and deployment pipelines**. Restrict both to a security group.
1. **Give it a workspace role.** Contributor can create and manage items. Use Member if the release also grants workspace roles, and Admin only for workspace administration.
1. **Share the connection** with it, as owner or user, in **Manage connections and gateways**.
1. **Grant the source publisher access** before starting, where the source needs it. Add Workspace Role Assignment is an automation route for an approved dedicated workspace, not a least-privilege item-only grant. [Automating Mirroring with the REST API](07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md) shows the call and its separate scope requirement.

## Promote between environments

Promotion mostly means swapping environment-specific values:

| Value | Dev | Test | Prod |
| --- | --- | --- | --- |
| Connection ID | `11111111-1111-1111-1111-111111111111` | `22222222-2222-2222-2222-222222222222` | `33333333-3333-3333-3333-333333333333` |
| Database name (sources that need `database`, such as Snowflake) | `SALES_DEV` | `SALES_TEST` | `SALES` |
| `retentionInDays` | `1` | `1` | `7` |

Map these to the definition with data source rules (deployment pipelines), a parameter file (fabric-cicd), tokens (Terraform) or environment variables (REST). The workspace comes from the pipeline stage or your script, not from a rule. Change the connection ID, database name or `defaultSchema` only while the target mirror is `Initialized` or `Stopped`.

Always set `retentionInDays` in the definition. A definition without it gets 7 days, while mirrors created in the portal get 1 day, so environments drift apart and storage costs differ.

![Vertical flow: a developer pushes configuration to a feature branch, a pull request merges it, Git sync updates the Dev workspace, access is granted and Dev is started and tested; a deployment pipeline promotes to Test, where access is granted and QA checks run; it then promotes to Production, where access is granted, mirroring starts and monitoring confirms replication](../assets/diagrams/chapter-07/diagram-02.png)

*Figure 8.3: End-to-end promotion workflow for a mirrored database.*

### After each deployment

1. Check that the connection points to the right server, database and credentials.
1. Grant the source's managed identity access, if the source needs it.
1. On a new mirror, wait for `Initialized` before starting. On a previously stopped mirror, follow its source-specific restart procedure. Do not stop a healthy mirror just to run the post-deployment checks.
1. Wait until every table finishes its snapshot and reaches `Replicating`. A newly deployed mirror never resumes the previous stage's position.
1. Compare row counts or sample rows with the source.
1. Turn on monitoring and alerts (see [Monitoring a Mirrored Database](06%20-%20Monitoring%20a%20Mirrored%20Database.md)).

If you order releases with a [deployment plan (Preview)](https://learn.microsoft.com/fabric/cicd/deployment-plan/deployment-plan-overview), a failed step stops later steps without rolling back completed ones. A start action finishing does not mean data is queryable. Add a readiness check before deploying dependent reports or notebooks. The `fabric-cicd` library does not support deployment plans.

## Further reading

- [CI/CD for mirrored databases in Fabric](https://learn.microsoft.com/fabric/mirroring/mirrored-database-cicd)
- [Introduction to Git integration](https://learn.microsoft.com/fabric/cicd/git-integration/intro-to-git-integration)
- [Introduction to deployment pipelines](https://learn.microsoft.com/fabric/cicd/deployment-pipelines/intro-to-deployment-pipelines)
- [fabric-cicd documentation](https://microsoft.github.io/fabric-cicd/latest/)
- [fabric_mirrored_database resource (Terraform provider)](https://registry.terraform.io/providers/microsoft/fabric/latest/docs/resources/mirrored_database)
- [Mirrored database item definition](https://learn.microsoft.com/rest/api/fabric/articles/item-management/definitions/mirrored-database-definition)
- [Troubleshoot Fabric mirrored databases](https://learn.microsoft.com/fabric/mirroring/troubleshooting)

**Contents:** [Table of Contents](../index.md) | **Previous:** [Chapter 7: Automating Mirroring with the REST API](07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md) | **Next:** [Chapter 9: Using Mirrored Data](09%20-%20Using%20Mirrored%20Data.md)
