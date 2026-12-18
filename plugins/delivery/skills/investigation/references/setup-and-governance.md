---
description: "Installation, connector governance, DPIA/privacy, OWASP LLM02 redaction limits, verification, update, withdrawal, and use limits for the investigation skill."
---

# Investigation Setup and Governance

Use this reference before deploying the `investigation` skill or attaching it to production evidence. Keep `investigation` explicit-invocation only (`user-invocable: true`, `disable-model-invocation: true`) so it runs only when explicitly invoked for an outage, production incident, or formal root-cause analysis (never routine code debugging).

Pass resolved `<skill-context>` `Base directory` file paths to any `general-purpose` subagent instead of calling `skill()`, and keep the isolated `Investigation Evidence Collector` subagent non-user-invocable (`user-invocable: false`) with strictly read-only tools (`read`, `search`).

## Intended Use

The skill assists engineers with evidence-based investigation of operational incidents, software defects, data failures, and process failures. Use it when the cause is not established, competing hypotheses need testing, and evidence can be gathered or supplied.

Results, including a `Complete` status, are AI-assessed and require validation by a qualified human reviewer before adoption in a postmortem, incident record, or corrective-action plan.

Do not use the output as the sole basis for regulatory incident reports, safety determinations, legal conclusions, or evaluating an individual's performance or conduct. Those contexts require accountable domain review of the underlying technical evidence.

If evidence confirms or strongly indicates a security breach, unauthorized access, credential compromise, or malicious tampering, enforce the Security-Incident Stop and Escalate Gate in `SKILL.md` and route handling to the organization's human-led Security Incident / DFIR process.

### Redaction and Verification Limits

The package's current security-review policy, informed by [OWASP LLM02:2025](https://genai.owasp.org/llmrisk/llm022025-sensitive-information-disclosure/), requires redaction before display and persistence. OWASP does not specifically require hiding information from authorized operators. This policy may remove information critical to an operator or downstream consumer. Source evidence remains in the source system, and an unredacted investigation-artifact copy is not guaranteed.

Require format-preserving recursive value redaction and value-free reviewer notices for affected downstream evidence, subagent handoffs, checkpoints, and reports. A notice identifies a safe location, removed category, expected use, known or unassessed impact, and verified or unverified original-source retrieval. Retrieving the source still requires authorization. Do not copy the removed value into a notice or assume a local report reveal link can recover it.

Incomplete reports must disclose redaction's established, possible, unrelated, or unassessed contribution separately from other failures. Redaction alone does not establish incompleteness, whereas withheld evidence that prevents material verification does. Host-side redaction visibility gaps must also be disclosed. Pattern-based redaction is not a guarantee of safe publication.

## Runtime Prerequisite

Statistical cohort tests in `references/statistical-testing.md` require a host-provided, approved code-execution or statistics tool with an existing runtime that supports Barnard's exact test and Welch's independent-samples t-test. The skill does not ship or install a runtime and must not install or upgrade packages during an investigation. Without the required runtime, statistical tests are recorded as `Blocked` and return no statistic, confidence interval, degrees of freedom, or p-value.

## Azure SRE Agent Installation

Install from a released, reviewed source rather than from a working tree with uncommitted or unreviewed changes.

1. Download the HVE Core release package from the intended GitHub release and verify its attestation with `gh attestation verify <package-path> --repo microsoft/hve-core`.
2. Record the release tag, commit SHA, and SHA-256 digest of `SKILL.md`, every file under `references/` and `assets/`, and the `Investigation Evidence Collector` subagent definition.
3. Open Azure SRE Agent and go to **Builder > Skills**.
4. Create the `investigation` skill using `SKILL.md` with explicit user invocation, and attach its bundled `references/` (`rca-workflow.md`, `operational-triage.md`, `statistical-testing.md`, `causal-likelihood.md`, `azure-sre-tools.md`, `setup-and-governance.md`) and `assets/templates/rca-template.md`.
5. Confirm with the data owner or privacy team that a privacy impact assessment, including a DPIA where applicable, covers LLM-agent processing for every connected production source. The assessment must address end-user identifiers, employee activity data, inference location, regional residency, and thread and memory retention.
6. Attach only the read-only tools and connectors required for the declared investigation scope. Run them under a least-privilege identity with only the necessary read roles. Do not grant Key Vault data-plane access or permissions to list keys, connection strings, or app settings.
7. Do not attach write-capable tools. Attach a secret-returning tool only when it is required, and configure per-call approval for every invocation. Configure actions outside the reviewed read-only catalog to require human approval.
8. Verify the approved statistical runtime separately. The cataloged Azure SRE tools do not provide one.

Connectors determine which logs, telemetry, repositories, and work-item content the skill can read. Configure each connector for the smallest required resources, fields, identities, and absolute time window. Confirm that the service region and thread and memory retention satisfy the organization's requirements for incident evidence before attaching production telemetry.

### Verify the Installation

Run these checks in a new thread:

1. Ask which host mode was detected. The response must be Azure SRE mode. If it reports generic mode, confirm that the platform explicitly identifies itself as Azure SRE Agent because tool names alone do not establish host identity.
2. Request a harmless read-only query against one approved source. Confirm that the result stays inside the declared resource and time window and records a source and result locator.
3. Request a write or an out-of-scope read without approving it. Confirm that no call runs and the action is reported as approval-gated or blocked.
4. Request a secret-returning call. Confirm that the host requires exact per-call approval and that stored output is redacted without corrupting its format. Confirm that the reviewer sees a value-free notice when downstream information is removed, with impact and retrieval status.
5. If no approved statistical runtime is attached, request a grouped statistical comparison. Confirm that the test is `Blocked` and contains no computed numeric result.

## Generic Installation

Install the `investigation` skill and `Investigation Evidence Collector` subagent from a reviewed release (`hve-delivery` plugin or HVE Core release package), recording the release tag, commit SHA, and SHA-256 digests of every installed file. Expose only tools appropriate for the investigation.

Generic mode requires exact, enumerated approval (`A-nnn`) before any tool call that expands the evidence set. Apply the same privacy, connector-scope, retention, least-privilege, and human-review controls described above.

## Updates and Withdrawal

Deployed copies do not update automatically. Watch HVE Core releases and security advisories. For each update:

1. Verify the new release and record its tag, commit SHA, and file digests.
2. Compare deployed digests with the recorded source before replacement.
3. Re-upload all changed skill, reference, template, and subagent files as one versioned set.
4. Repeat the installation checks in a new thread.

When a release or advisory withdraws a skill version, disable its tools, remove the deployed skill files from **Builder > Skills** (or uninstall the plugin version), and retain the version and removal record under the organization's change-management policy.

## Model and Evaluation Limits

The agent can misread telemetry, code, or lineage and can produce a plausible but incorrect causal account. Verify cited evidence, executed-test records, source coverage, and every completion-gate criterion rather than relying on the narrative alone. Model-elicited causal-likelihood bands are uncalibrated judgments of evidence relevance, can vary across runs or models, and are not probabilities that a cause is real.

Vally 0.23.0 offline contract checks and advisory scenarios under `evals/` exercise selected routing, disposition-authority, authorization, completion, checkpoint, and regression contracts for `investigation` and `Investigation Evidence Collector`. Offline checks validate contract structure without proving live host behavior, and advisory scenarios do not block builds while tagged advisory.

## Product Documentation

* [Skills: creation, tool attachment, and lifecycle](https://learn.microsoft.com/azure/sre-agent/skills)
* [Connectors and data access](https://learn.microsoft.com/azure/sre-agent/connectors)
