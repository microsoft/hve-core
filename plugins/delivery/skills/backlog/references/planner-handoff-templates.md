---
description: 'Shared ADO and GitHub work-item handoff templates, field mappings, ID conventions, autonomy vocabulary mapping, and sanitization rules for domain planner handoffs.'
---

# Planner Handoff Templates Reference

Shared template and field conventions used when consuming or authoring backlog handoffs emitted by domain planners (RAI, Security, SSSC, Accessibility, Privacy).

## ADO Work Item Template (HTML)

```html
<div>
  <h3>{Domain} Control: {control_name}</h3>
  <!-- planner-specific field block -->
  <h4>Implementation</h4>
  <p>{implementation_details}</p>
  <h4>Acceptance Criteria</h4>
  <ul>
    <li>{criterion_1}</li>
    <li>{criterion_2}</li>
  </ul>
  <blockquote>
  <p><strong>Note</strong> — The author created this content with assistance from AI. All outputs should be reviewed and validated by a qualified {role} reviewer before use.</p>
  <ul><li><input type="checkbox" disabled /> Reviewed and validated by a qualified {role} reviewer</li></ul>
  </blockquote>
</div>
```

## GitHub Issue Template (YAML + Markdown)

```yaml
---
id: "{{<PREFIX>-TEMP-N}}"
planner: {rai|security|sssc|accessibility|privacy}
priority: {Critical|High|Medium|Low}
standards: ["{standard_id_1}", "{standard_id_2}"]
evidence_refs: ["{evidence_id_1}"]
cross_planner_refs: ["{wi_id_1}"]
---
```

```markdown
## {Domain} Control: {control_name}

{planner_specific_summary_lines}

### Implementation

{implementation_details}

### Acceptance Criteria

* [ ] {criterion_1}
* [ ] {criterion_2}
```

Include the verbatim disclaimer blockquote at the end of the markdown body and at the end of every emitted handoff artifact. Never mark a human-review checkbox on the user's behalf.

## Per-Platform Field Mappings

### Azure DevOps

| Field              | Purpose                                  | Required |
|--------------------|------------------------------------------|----------|
| Title              | Bracket-tag prefix + concise description | Yes      |
| Description        | HTML body per the ADO template skeleton  | Yes      |
| AcceptanceCriteria | Verifiable checks                        | Yes      |
| Tags               | Domain + property tags                   | Yes      |
| Priority           | Derived from risk or severity            | Yes      |
| Iteration          | User-supplied iteration path             | Optional |
| AreaPath           | User-supplied project area               | Yes      |
| Parent             | Epic or Feature parent reference         | Optional |

### GitHub

| Field     | Purpose                                  | Required |
|-----------|------------------------------------------|----------|
| title     | Bracket-tag prefix + concise description | Yes      |
| body      | Markdown body per the GitHub template    | Yes      |
| labels    | Lowercased domain + property labels      | Yes      |
| milestone | Planning milestone if one exists         | Optional |
| assignees | Owner role suggestion                    | Optional |

## Planner Work Item ID & Sanitization Conventions

| Planner       | ADO prefix | GitHub temp ID    | Cross-planner reference            |
|---------------|------------|-------------------|------------------------------------|
| RAI           | `WI-RAI-`  | `{{RAI-TEMP-N}}`  | `RAI-Ref: WI-RAI-{NNN}`            |
| Security      | `WI-SEC-`  | `{{SEC-TEMP-N}}`  | `Security-Ref: WI-SEC-{NNN}`       |
| SSSC          | `WI-SSSC-` | `{{SSSC-TEMP-N}}` | `SSSC-Ref: WI-SSSC-{NNN}`          |
| Accessibility | `WI-A11Y-` | `{{A11Y-TEMP-N}}` | `Accessibility-Ref: WI-A11Y-{NNN}` |
| Privacy       | `WI-PRIV-` | `{{PRIV-TEMP-N}}` | `Privacy-Ref: WI-PRIV-{NNN}`       |

Before emitting planner handoffs to any tracker, apply all six Content Sanitization Guards from `SKILL.md` AND preserve verbatim standards identifiers (OWASP, NIST AI RMF, CIS, WCAG, Scorecard, SLSA, Section 508, EN 301 549), replace `.copilot-tracking/` paths with descriptive phrases (`{domain} plan artifacts`), replace absolute paths with workspace-relative references, and strip embedded state JSON pointers.

## Cross-Planner Autonomy Mapping

| `backlog` (`SKILL.md`) | Accessibility | Security / RAI / Privacy | SSSC      |
|------------------------|---------------|--------------------------|-----------|
| `full`                 | `autonomous`  | `Full`                   | `Full`    |
| `partial` (default)    | `supervised`  | `Partial`                | `Partial` |
| `manual`               | `manual`      | `Manual`                 | `Guided`  |
