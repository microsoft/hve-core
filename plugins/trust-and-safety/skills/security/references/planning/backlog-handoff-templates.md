---
title: Backlog Handoff Templates and Sanitization
description: Shared ADO and GitHub work-item skeletons, content sanitization protocol, autonomy tiers, and WI-SEC work-item ID conventions.
---

# Backlog Handoff Templates and Sanitization

## Work-Item ID Convention

* **ADO / canonical prefix:** `WI-SEC-{NNN}` (zero-padded monotonic sequence per plan slug; never reuse IDs).
* **GitHub temporary ID:** `{{SEC-TEMP-N}}` (replaced with real issue numbers on creation; preserve temp ID in `state.noticeLog`).
* **Cross-planner references:** `Security-Ref: WI-SEC-{NNN}`, `RAI-Ref: WI-RAI-{NNN}`, `SSSC-Ref: WI-SSSC-{NNN}`, `Privacy-Ref: WI-PRIV-{NNN}`, `Accessibility-Ref: WI-A11Y-{NNN}`.

## ADO Work-Item Skeleton (HTML Description)

```html
<div>
  <h3>Security Control: {control_name}</h3>
  <!-- security-specific fields: bucket, STRIDE category, standards, risk -->
  <h4>Implementation</h4>
  <p>{implementation_details}</p>
  <h4>Acceptance Criteria</h4>
  <ul>
    <li>{criterion_1}</li>
    <li>{criterion_2}</li>
  </ul>
  <blockquote>
  <p><strong>Note</strong> — The author created this content with assistance from AI. All outputs should be reviewed and validated by a qualified security reviewer before use.</p>
  <ul><li><input type="checkbox" disabled /> Reviewed and validated by a qualified security reviewer</li></ul>
  </blockquote>
</div>
```

Required ADO fields: `Title` (`[Security] ...`), `Description`, `AcceptanceCriteria`, `Tags`, `Priority`, `AreaPath` (optional: `Iteration`, `Parent`).

## GitHub Issue Skeleton

```yaml
---
id: "{{SEC-TEMP-N}}"
planner: security
priority: {Critical|High|Medium|Low}
standards: ["{standard_id_1}", "{standard_id_2}"]
evidence_refs: ["{evidence_id_1}"]
cross_planner_refs: ["{wi_id_1}"]
---
```

```markdown
## Security Control: {control_name}

{security_summary_lines}

### Implementation

{implementation_details}

### Acceptance Criteria

* [ ] {criterion_1}
* [ ] {criterion_2}
```

Include the human-review disclaimer blockquote at the end of the body. Never check human-review checkboxes (`- [ ]`).

## Content Sanitization Protocol (Before External Emission)

1. Replace `.copilot-tracking/` with a descriptive phrase (`security plan artifacts`).
2. Replace absolute file paths with workspace-relative references.
3. Strip embedded `state.json` payloads or pointers to state files while preserving extracted standards identifiers verbatim (`OWASP A05`, `NIST SC-8`, etc.).
4. Emit the verbatim `## Security Planning` CAUTION block from [disclaimers.md](../disclaimers.md) at the end of every emitted handoff file.
5. Append a `state.noticeLog` entry (`noticeType: "sanitization"` and `"handoff-disclaimer"`) recording which rules fired.

## Autonomy Tiers

| Canonical Tier         | Security Label | Behavior                                                                                             |
|------------------------|----------------|------------------------------------------------------------------------------------------------------|
| `manual`               | `Manual`       | Write handoff files under `.copilot-tracking/`; user creates items manually; no MCP calls.           |
| `supervised` (default) | `Partial`      | Draft rendered items, present batches of 5–10 for user review, invoke MCP creation only on approval. |
| `autonomous`           | `Full`         | Invoke MCP creation directly on the sanitized batch after explicit user pre-approval.                |
