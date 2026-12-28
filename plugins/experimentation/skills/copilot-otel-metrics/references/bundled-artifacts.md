---
description: 'Inventory of bundled seed templates, dashboard seeds, local helper scripts, and operator README pointers for the copilot-otel-metrics skill.'
---

# Bundled Seeds, Helpers, and Operator Guides

Read this reference when looking up exact paths to bundled seed templates, local verification helpers, or user-facing READMEs. For mode procedures, read only the active mode reference ([local-setup.md](local-setup.md), [local-stack.md](local-stack.md), [org-distribution.md](org-distribution.md), or [azure-capture.md](azure-capture.md)) plus [verification.md](verification.md).

## Copy-and-Adapt Seed Templates

| Path                                          | Mode               | Purpose                                                                                                |
|-----------------------------------------------|--------------------|--------------------------------------------------------------------------------------------------------|
| `examples/compose.yaml`                       | `local-stack`      | Seed for a generated local filtered Grafana LGTM capture stack                                         |
| `examples/otel-collector-local.yaml`          | `local-stack`      | Companion local Collector config with fail-closed attribute allow-list and content scrubbing           |
| `examples/dashboards/copilot-otel.json`       | `local-stack`      | Seed for a generated local PromQL and TraceQL Grafana dashboard                                        |
| `examples/dashboards/copilot-otel-azure.json` | `azure-capture`    | Seed for a generated Azure Monitor KQL Grafana dashboard                                               |
| `examples/azure/`                             | `azure-capture`    | Seed templates for the fleet Collector config, Bicep, Terraform, and Azure CLI deployment              |
| `examples/azure/agent-host-relay/`            | `org-distribution` | Per-workstation loopback relay required before managed settings point workstations at `127.0.0.1:4318` |

## Local Helper Scripts (User-Executed)

Offer these helpers to the user with the exact command resolved to an absolute path so it works from any working directory. Under the execution boundary in [SKILL.md](../SKILL.md), the user executes helper scripts rather than the agent.

| Path                             | Mode           | Purpose                                                                                                                |
|----------------------------------|----------------|------------------------------------------------------------------------------------------------------------------------|
| `examples/settings_upsert.py`    | `local-setup`  | Assisted global `settings.json` per-key upsert with schema validation, timestamped backup, and atomic file replacement |
| `examples/verify.py`             | Shared (local) | Read-only stored-signal verification against local Grafana, Prometheus, and Tempo                                      |
| `examples/inspect_metrics.py`    | Shared (local) | Enumerates every `copilot_chat` and `gen_ai` metric series emitted by the installed extension build                    |
| `examples/baseline.py`           | Shared (local) | Captures and diffs local telemetry baselines to separate real extension output from test residue                       |
| `examples/validate_dashboard.py` | `local-stack`  | Imports a local PromQL or TraceQL dashboard (overwriting by uid) and queries each panel (no Azure Monitor support)     |

## User-Facing Operator READMEs

`examples/README.md` and `examples/azure/README.md` are written for human operators rather than the agent's reading path. Point the user directly to those files for operator procedures (including Grafana password rotation and manual stack teardown) rather than summarizing them.

## Currency Reminder

Every setting name, metric name, and API version in this skill reflects one verified build snapshot. For example, extension `copilot-chat` `0.52.0` declared 7 `github.copilot.chat.otel.*` settings with no explicit scope, whereas `0.59.2026072702` declared 11 settings with `scope: application`. Always verify settings against the installed extension manifest, metric names against the live store, and filter behavior against runtime tests in `tests/test_collector_carriers.py` (see [verification.md](verification.md)).
