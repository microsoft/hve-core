---
title: Data Scientist Guide
description: HVE Core support for data scientists building notebooks, dashboards, data specifications, and analytics workflows
sidebar_position: 9
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - data science
  - notebooks
  - dashboards
  - analytics
estimated_reading_time: 10
---

This guide is for you if you analyze data, build Jupyter notebooks, create dashboards, define data catalogs, design AI evaluations, or develop analytics pipelines. Data scientists use consolidated HVE Core skills spanning data exploration, DataOps pipelines, AI evaluation, and Python `uv` workflows.

## Recommended Installation

> [!TIP]
> Install the [HVE Core plugin](../../getting-started/methods/cli-plugins) (`hve-core` for All, or focused `hve-planning`, `hve-base`, and `hve-delivery`) in VS Code or Copilot CLI.
>
> To copy HVE Core into your repository, invoke `/hve-setup`. It copies the full non-experimental set declared by root `plugin.json`. See the [Installation Guide](../../getting-started/install).

## What HVE Core Does for You

1. Generates Jupyter notebooks and analytical dashboards with `/data-science mode=analysis`
2. Frames ML problem classes, feasibility studies, and Minimum Viable Experiments with `/data-science`
3. Builds and validates `DS_CATALOG_V1` data catalogs, Bronze/Silver/Gold DataOps pipelines, and synthetic datasets with `/data-engineering`
4. Designs and validates AI evaluation datasets and metrics with `/ai-evaluation`
5. Supports research and planning workflows for complex analytics pipelines with `/rpi`
6. Applies modern Python and `uv` virtual environment standards automatically to `.py` and `.ipynb` files

## Your Lifecycle Stages

> [!NOTE]
> Data scientists primarily operate in these lifecycle stages:
>
> [Stage 2: Discovery](../lifecycle/discovery): Research data sources, explore datasets, investigate patterns
> [Stage 3: Product Definition](../lifecycle/product-definition): Define data catalogs, schemas, and transformation requirements
> [Stage 6: Implementation](../lifecycle/implementation): Build notebooks, create dashboards, develop pipelines
> [Stage 7: Review](../lifecycle/review): Validate analysis, review data quality, test dashboards and evaluations
> [Stage 8: Delivery](../lifecycle/delivery): Package notebooks, dashboards, and documentation for stakeholders

## Stage Walkthrough

1. Stage 2: Discovery. Use `/rpi phase=research` to investigate data sources, explore available datasets, and research analytical approaches.
2. Stage 3: Product Definition. Use `/data-engineering mode=catalog` to define entities, relationships, and dataset profiles as a durable `DS_CATALOG_V1` catalog, and `/data-science mode=feasibility` for ML feasibility studies.
3. Stage 6: Implementation. Use `/data-science mode=analysis` for notebooks and dashboards, `/data-science mode=ml` for ML experiments, and `/data-engineering mode=dataops` for transformation and validation code.
4. Stage 7: Validation. Use `/data-engineering mode=testing` (and `mode=observability`) for dashboard, pipeline, and drift validation, and `/ai-evaluation` when an AI system needs an evaluation dataset.
5. Stage 8: Delivery. Commit and share notebooks, dashboards, and documentation with `/git-workflow` and `/documentation`.

## Starter Prompts

```text
/data-science mode=analysis Create a data analysis notebook for the Q4 sales
transactions dataset in data/sales-q4-2025.parquet. Include data quality
assessment, revenue trend analysis by product category and region, and customer
cohort segmentation using RFM scoring.
```

```text
/data-engineering mode=catalog Catalog the customer event ingestion pipeline.
Source is a Kafka topic with Avro encoding, target is a Delta Lake table.
Capture entities, relationships, sensitivity classification, and a dataset
profile covering timestamp normalization and null-check quality rules.
```

```text
/data-science mode=analysis Build a dashboard for API latency and error rate
metrics from the Prometheus endpoint at /metrics. Include P50/P95/P99 latency
percentiles, error rate breakdown by endpoint (5xx vs 4xx), and a 30-day daily
active users trend.
```

```text
/ai-evaluation mode=scope Build an evaluation dataset for our grounded support
assistant. It answers from the product knowledge base, calls a ticket-lookup
tool, and must refuse account changes. We evaluate in batch before each release.
```

```text
/rpi phase=research Research data sources for predicting customer churn in the
SaaS platform. Identify internal sources like usage telemetry and billing
history, external benchmark datasets, data freshness requirements for daily
granularity, and GDPR privacy constraints for EU customer data.
```

## Key Skills and Workflows

| Skill              | How to Invoke                                                                      | Purpose                                                                   | Docs                                                             |
|--------------------|------------------------------------------------------------------------------------|---------------------------------------------------------------------------|------------------------------------------------------------------|
| `data-science`     | `/data-science mode=coach\|feasibility\|analysis\|ml\|problem-framing\|experiment` | Coaching, feasibility studies, EDA notebooks, dashboards, ML, MVE         | [Data Science](../../reference/skills/data/data-science)         |
| `data-engineering` | `/data-engineering mode=catalog\|dataops\|testing\|observability\|synth-data`      | `DS_CATALOG_V1` catalogs, DataOps pipelines, tests, drift, synthetic data | [Data Engineering](../../reference/skills/data/data-engineering) |
| `ai-evaluation`    | `/ai-evaluation mode=scope\|generate\|validate\|review\|metrics`                   | AI-system evaluation dataset design and metric selection                  | [AI Evaluation](../../reference/skills/data/ai-evaluation)       |
| `rpi`              | `/rpi phase=research` or `/rpi phase=plan`                                         | Data source research and analytics pipeline planning                      | [RPI workflow](../../rpi/)                                       |
| `git-workflow`     | `/git-workflow mode=commit\|pr-github\|pr-ado`                                     | Conventional commits and pull requests                                    | [Git Workflow](../../reference/skills/git/git-workflow)          |

Use repository-level instructions under `.github/instructions/` (or `pyproject.toml` and `ruff` configuration) when your team enforces project-specific Python and `uv` conventions.

## Tips

| Do                                                               | Don't                                                       |
|------------------------------------------------------------------|-------------------------------------------------------------|
| Run `/data-engineering mode=catalog` to define entities first    | Jump straight to notebook coding without data understanding |
| Use `/data-science mode=analysis` for structured notebooks       | Create raw notebooks without documentation cells            |
| Run `/data-engineering mode=testing` before shipping a dashboard | Deploy dashboards without functional validation             |
| Research data sources with `/rpi phase=research` first           | Assume data availability without investigation              |
| Use `uv` for reproducible Python environments                    | Install packages globally or skip environment isolation     |

## Related Roles

* Data Scientist + Engineer: Analytics pipelines bridge data exploration with production integration. Engineers implement production-grade versions of prototype analyses. See the [Engineer Guide](engineer).
* Data Scientist + TPM: Data requirements feed into product specifications. Analytics capabilities shape feature definitions. See the [TPM Guide](tpm).

## Next Steps

> [!TIP]
> Browse the complete HVE Core inventory: [HVE Core](../../plugins/hve-core)
> Customize repository-specific Python instructions: [Customizing with Instructions](../../customization/instructions)
> See how analytics fits the project lifecycle: [AI-Assisted Project Lifecycle](../lifecycle/)

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
