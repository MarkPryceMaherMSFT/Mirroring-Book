# Foreword

AI is transforming how every organization works, and data is the fuel that powers it. As organizations move from copilots to AI agents, the question becomes: how do you make your agents as trusted and productive as your employees? You give them the same knowledge and context, and that starts with an AI-ready data estate. We hear it from CIOs again and again: "I am the Chief Information Officer, and I don't want to be the Chief Integration Officer." That is why Microsoft Fabric is built as the unified data platform for AI transformation, starting with unifying the data estate in OneLake.

Shortcuts and mirroring make that unification practical, with zero ETL. Shortcuts connect data in place across clouds and on-premises, in stores such as ADLS and Amazon S3, without copying it. Mirroring keeps a continuously updated replica of an entire operational database in OneLake as Delta tables, with no pipelines to maintain. Together, they let customers bring their estate into OneLake at their own pace, one source at a time.

As Mark explains, the real work is in the details. Each source has its own replication mechanism, permissions, network requirements, limits and failure modes, and the right answer for Snowflake can be the wrong one for Cosmos DB or SAP. That's why so many Mirroring conversations begin with Mark's favourite question: "What is the source?"

I've had the privilege of working with Mark on Fabric Mirroring, and few people are better placed to write this book. Mark was a huge champion for Mirroring as part of the Fabric Customer Advisory Team (CAT), and what has always stood out to me is his passion for it. He doesn't stop at how the feature is meant to work. He wants to know why a customer is stuck, and he advocates for their challenges until they are understood and addressed. This book carries that same spirit. It's the longer answer to the questions he has been asked again and again.

The book is organised the way practitioners work: concepts and architecture, a chapter for each supported source, and Open Mirroring for sources Fabric doesn't yet support natively. Mark is careful with facts, separating documented behaviour from community reports and pointing readers to Microsoft Learn for details that change. And because the book lives online, it can evolve as quickly as Fabric does.

Whether you're evaluating Mirroring, planning a rollout or building your own Open Mirroring publisher, start with your source and read the chapter that matches it.

Thank you, Mark, for writing the guide our customers have been asking for, and for always being their advocate.

**Wee Hyong Tok**\
Partner Director of Product Management\
Data Integration, Microsoft

**Contents:** [Table of Contents](index.md) | **Next:** [Chapter 1: Introduction to Fabric Mirroring](part-1-concepts/01%20-%20Introduction%20to%20Fabric%20Mirroring.md)
