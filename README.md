# Fabric Mirroring: A Practical Guide

![1.00](docs/assets/cover/front-cover.png)

> **Start with the source.** Almost every Fabric Mirroring question begins with the same reply: *What is the source?*

I was one of the Product Managers who helped bring Fabric Mirroring to customers. The idea sounds simple: keep an analytical copy of operational data in OneLake. The details are not. Each source has its own replication mechanism, permissions, network requirements, limitations, and failure modes.

This book explains those differences without making readers assemble the story from dozens of documentation pages.

It started with a couple of sources. The [source matrix](docs/appendix/source-matrix.md) shows the current database, catalog and related application integrations.

The main reason for doing this book is that I get asked the same mirroring questions over and over again. Some of them need a longer explanation than I can give in a conversation. So the aim is this should actually save me time.

**Independent publication.** This is my personal book. It is not produced or endorsed by Microsoft, the views are my own, and it uses only publicly available information. Where Microsoft's documentation is unclear or contradictory, I say so and tell you what to test.

**Start reading:** [Contents](docs/index.md) · [Foreword](docs/foreword.md) · [About the First Edition](docs/whats-new.md)

## Who this book is for

The book is for anyone who designs or wants to set up or run mirrored databases in Microsoft Fabric, and for engineers who build their own publishers with Open Mirroring.

To follow the setup chapters, you need:

* a Fabric capacity (an F SKU) or a Fabric trial;
* the Admin or Member role in a Fabric workspace;
* access to the source, or the help of the person who administers it;
* basic SQL.

## This edition

This is the **first edition** of *Fabric Mirroring: A Practical Guide*. It has 43 chapters and two appendices, with dedicated chapters on securing mirrored data, the SQL Server family and catalog federation. The earlier 49-chapter version was a working draft. [About the First Edition](docs/whats-new.md) explains what changed during drafting and maps draft chapter numbers to this edition.

## How the book is organised

| Part                                              | What it covers                                                                                      | Best for                                              | Start with                                                                                                                                    |
| ------------------------------------------------- | --------------------------------------------------------------------------------------------------- | ----------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| Part 1: Concepts and Architecture (chapters 1–11) | Mirroring types, how data moves, security, monitoring, APIs, CI/CD and cost                         | Anyone designing or operating a mirrored database     | [Introduction to Fabric Mirroring](docs/part-1-concepts/01%20-%20Introduction%20to%20Fabric%20Mirroring.md)                                   |
| Part 2: Source Guides (chapters 12–34)            | Setup, limits and troubleshooting for each source, grouped by family                                | Engineers implementing a particular source            | [Appendix A](docs/appendix/source-matrix.md), to find your source                                                                             |
| Part 3: Open Mirroring (chapters 35–43)           | The landing-zone contract, reliable publishers, tools, open-source projects and choosing a solution | Engineers choosing or building a replication solution | [What Open Mirroring Is and When to Use It](docs/part-3-open-mirroring/35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md) |
| Appendices A and B                                | Source status, a chapter finder, the glossary and the data gateway reference                        | Quick reference                                       | [Appendix B: Data Gateway Reference](docs/appendix/gateway-reference.md) for private networks                                                 |

Part 2 groups the sources into five families:

* **SQL Server family** (chapters 12–17): [The SQL Server Family: Shared Setup and Comparison](docs/part-2-sources/12%20-%20The%20SQL%20Server%20Family%20-%20Shared%20Setup%20and%20Comparison.md), [Azure SQL Database](docs/part-2-sources/13%20-%20Azure%20SQL%20Database.md), [Azure SQL Managed Instance](docs/part-2-sources/14%20-%20Azure%20SQL%20Managed%20Instance.md), [SQL Server 2016–2022](docs/part-2-sources/15%20-%20SQL%20Server%202016%E2%80%932022.md), [SQL Server 2025](docs/part-2-sources/16%20-%20SQL%20Server%202025.md) and [SQL Database in Fabric](docs/part-2-sources/17%20-%20SQL%20Database%20in%20Fabric.md).
* **Other relational databases** (chapters 18–21): [Oracle](docs/part-2-sources/18%20-%20Oracle.md), [Azure Database for PostgreSQL](docs/part-2-sources/19%20-%20Azure%20Database%20for%20PostgreSQL.md), [Azure Database for MySQL](docs/part-2-sources/20%20-%20Azure%20Database%20for%20MySQL.md) and [Fabric HorizonDB](docs/part-2-sources/21%20-%20Fabric%20HorizonDB.md).
* **Analytics platforms and NoSQL** (chapters 22–24): [Snowflake](docs/part-2-sources/22%20-%20Snowflake.md), [Google BigQuery](docs/part-2-sources/23%20-%20Google%20BigQuery.md) and [Azure Cosmos DB and Cosmos DB in Fabric](docs/part-2-sources/24%20-%20Azure%20Cosmos%20DB%20and%20Cosmos%20DB%20in%20Fabric.md).
* **Catalog federation** (chapters 25–30): [Catalog Federation: Mirroring Metadata, Not Data](docs/part-2-sources/25%20-%20Catalog%20Federation%20-%20Mirroring%20Metadata%2C%20Not%20Data.md), [Azure Databricks Unity Catalog](docs/part-2-sources/26%20-%20Azure%20Databricks%20Unity%20Catalog.md), [Dremio](docs/part-2-sources/27%20-%20Dremio.md), [AWS Glue](docs/part-2-sources/28%20-%20AWS%20Glue.md), [Google Lakehouse Runtime Catalog](docs/part-2-sources/29%20-%20Google%20Lakehouse%20Runtime%20Catalog.md) and [Azure Monitor](docs/part-2-sources/30%20-%20Azure%20Monitor.md).
* **Business applications** (chapters 31–34): [SAP via SAP Datasphere](docs/part-2-sources/31%20-%20SAP%20via%20SAP%20Datasphere.md), [SharePoint List](docs/part-2-sources/32%20-%20SharePoint%20List.md), [Dataverse Link to Fabric](docs/part-2-sources/33%20-%20Dataverse%20Link%20to%20Fabric.md) and [Dynamics 365 Business Central](docs/part-2-sources/34%20-%20Dynamics%20365%20Business%20Central.md).

The source chapters are intentionally separate. A correct answer for Snowflake may be wrong for Cosmos DB, SQL Server, PostgreSQL, or SAP. Every source chapter follows the same order, from an At a glance table to a Troubleshoot table of error messages, causes and fixes.

## Suggested reading paths

* **New to mirroring:** start with [Introduction to Fabric Mirroring](docs/part-1-concepts/01%20-%20Introduction%20to%20Fabric%20Mirroring.md), then read [Types of Mirroring in Fabric](docs/part-1-concepts/02%20-%20Types%20of%20Mirroring%20in%20Fabric.md), [How Data Moves: Push, Pull and Shortcuts](docs/part-1-concepts/03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md) and [The Anatomy of a Mirrored Database](docs/part-1-concepts/04%20-%20The%20Anatomy%20of%20a%20Mirrored%20Database.md).
* **Planning an implementation:** find your source in [Appendix A](docs/appendix/source-matrix.md) and read its chapter. Then read [Securing Mirrored Data](docs/part-1-concepts/05%20-%20Securing%20Mirrored%20Data.md), [Monitoring a Mirrored Database](docs/part-1-concepts/06%20-%20Monitoring%20a%20Mirrored%20Database.md) and [Cost and Capacity](docs/part-1-concepts/11%20-%20Cost%20and%20Capacity.md).
* **Designing a private network:** plan this early. Gateway support differs by source, and a gateway that works for Power Query or Copy job may not be supported for mirroring. Check [Appendix B: Data Gateway Reference](docs/appendix/gateway-reference.md) before you design the network.
* **Automating:** read [Automating Mirroring with the REST API](docs/part-1-concepts/07%20-%20Automating%20Mirroring%20with%20the%20REST%20API.md) and [Deploying Mirrored Databases with CI/CD](docs/part-1-concepts/08%20-%20Deploying%20Mirrored%20Databases%20with%20CICD.md).
* **Building a custom connector:** read [What Open Mirroring Is and When to Use It](docs/part-3-open-mirroring/35%20-%20What%20Open%20Mirroring%20Is%20and%20When%20to%20Use%20It.md), [Quick Start: Your First Open Mirrored Table](docs/part-3-open-mirroring/37%20-%20Quick%20Start%20-%20Your%20First%20Open%20Mirrored%20Table.md), [The Landing-Zone Contract](docs/part-3-open-mirroring/38%20-%20The%20Landing-Zone%20Contract.md) and [Building a Reliable Publisher](docs/part-3-open-mirroring/39%20-%20Building%20a%20Reliable%20Publisher.md). Also check Microsoft's [Open Mirroring partner ecosystem](https://learn.microsoft.com/fabric/mirroring/open-mirroring-partners-ecosystem).
* **Checking a fast-changing detail:** each source chapter's At a glance table shows its status and the date it was last verified. Follow the Microsoft Learn links in the chapter's Further reading before you go to production, because status, limits and features change.

Terms such as landing zone, metadata sync and row marker are defined in the glossary in [Appendix A](docs/appendix/source-matrix.md).

The Open Mirroring quick start is a new-table, one-shot smoke test, not a production or crash-safe publisher. A partial run needs a different table or an explicit rebuild plan; the reliability chapter explains the durable journal and checkpoint work a production implementation needs.

## Reading on GitHub and Kindle

* **On GitHub:** start at the [Contents](docs/index.md), or find your source in [Appendix A](docs/appendix/source-matrix.md). The repository also holds the editable diagrams and the [changelog](CHANGELOG.md).
* **On Kindle:** ebook files are prepared from a dated manuscript snapshot. Check the export date: earlier Word, PDF and Kindle files do not automatically include later manuscript updates. Wide tables use labelled entries for small screens, and wrapped code lines are not new commands. Use the repository for runnable files and editable diagrams.

## Why the book lives online

Fabric changes quickly. A printed edition can be out of date before it reaches a reader, while an online book can be corrected as the product and its documentation evolve.

Keeping the book on GitHub also makes errors visible and fixable. If you find something that no longer matches the public documentation, [open an issue](https://github.com/MarkPryceMaherMSFT/Mirroring-Book/issues). The [changelog](CHANGELOG.md) records the corrections.

## How this book was written (and how to help)

Before you go too far, you might ask: "Did he use AI to help write this book? " - Yes, I did. I am using AI to edit the book. The content and ideas are mine, because AI will make stuff up and it does not always like to be told it is wrong.

The book is built from my experience of working on Fabric Mirroring over the last 3 years and years of helping customers. I use AI to check my edits and look for updates in the public docs. The explanations and practical models, including [How Data Moves: Push, Pull and Shortcuts](docs/part-1-concepts/03%20-%20How%20Data%20Moves%20-%20Push%2C%20Pull%20and%20Shortcuts.md), reflect how I explain mirroring to customers.

If there is an issue or you think I have got something wrong, then raise an issue. If you know a specific mirroring source really well, then feel free to lean in and help out on a chapter.

So join in!

## Contributing

* **Found a mistake?** [Open an issue](https://github.com/MarkPryceMaherMSFT/Mirroring-Book/issues). Name the chapter and section, and link the current documentation.
* **Want to improve a chapter?** Read [CONTRIBUTING.md](CONTRIBUTING.md) for the style rules, the local checks and the sign-off for commits.
* **Permission requests:** email <markpm@hotmail.co.uk>.

## Licence and copyright

© 2026 Mark Pryce-Maher. All rights reserved.

No part of this publication may be reproduced, distributed, transmitted, displayed, published or broadcast in any form or by any means without the prior written permission of the author, except for brief quotations in critical reviews and other non-commercial uses permitted by copyright law.

Images copied from Microsoft documentation are used under the [Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/) licence and are not covered by this copyright notice. Each caption names the source article, and [CREDITS.md](CREDITS.md) lists every image source and licence. Product names and trademarks remain the property of their respective owners; their inclusion does not imply endorsement.
