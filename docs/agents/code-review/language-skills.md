# Language Skills

The standards perspective of [Code Review](./) checks a change against your project's own conventions. Its criteria come from the repository instructions that apply to changed files and from skills matching the changed languages, frameworks, or file types. Each finding cites the instruction or skill behind it so you can trace every remark back to its rule. To extend coverage, add an instruction file or a Workspace-origin skill while keeping the `/code-review` workflow unchanged.

## How the Standards Perspective Selects Criteria

```mermaid
flowchart LR
  accTitle: Standards criteria selection
  accDescr: The standards perspective reads its assigned changes, gathers applicable repository instructions and matching skills with their origins, resolves duplicate skill names and conflicts, applies the criteria, and writes a result that records each criterion's source.
  A["Assigned files<br/>and hunks"] --> B["Applicable repository<br/>instructions"]
  A --> C["Skills matching language,<br/>framework, or file type"]
  C --> D["Resolve duplicate<br/>names by origin"]
  B --> E["Apply criteria with<br/>instruction precedence"]
  D --> E
  E --> F["Result with findings<br/>and provenance"]
```

1. Code Review assigns the standards perspective a set of areas, files, and hunks from the captured snapshot.
2. The perspective reads repository instructions whose scope covers the changed files.
3. It selects available skills by changed language, framework, or literal file type using each skill's `name` and `description`.
4. It keeps each source's name, location or origin label, applicable scope, and criterion together rather than inferring provenance from prose.
5. It resolves same-named skills by origin, applies instruction precedence, and records any unresolved conflict with both sources.
6. It reviews assigned changes against selected criteria and local patterns, writing findings that cite exact instruction or skill names and listing every criteria source used under observations.

There is no fixed cap on loaded skills. A multi-language change can load matching skills for each language in scope.

### Skill Origins

The perspective tracks each skill's origin through selection:

| Origin    | What it represents                                          |
|-----------|-------------------------------------------------------------|
| Workspace | Skills authored in the repository or workspace under review |
| User      | Skills from the user's profile when exposed by the host     |
| Bundled   | Skills packaged with an installed plugin or extension       |
| Unknown   | A skill with no identifiable source label                   |

Origin comes from each skill's source label or location. Author repository skills so they present as Workspace origin, which takes precedence over User and Bundled copies with the same name.

### Duplicates and Conflicts

| Case                 | Behavior                                                                                                                                                                  |
|----------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Distinct skill names | Every matching skill loads, and findings cite the exact skill name                                                                                                        |
| Same skill name      | Workspace shadows User, which shadows Bundled. When origin is unknown, one copy loads and discloses ambiguity. Same-named bodies are never combined                       |
| Conflicting criteria | Instruction precedence decides. An unresolved conflict is recorded with both sources, and a material conflict stops the perspective as blocked for Code Review to resolve |

### Boundaries

| Situation                                 | How the standards perspective handles it                                                         |
|-------------------------------------------|--------------------------------------------------------------------------------------------------|
| A functional defect                       | Left to the functional perspective                                                               |
| Acceptance-criteria coverage              | Left to the perspective Code Review assigns as owner                                             |
| A departure that reflects preference only | Not reported because findings must explain concrete consequences                                 |
| No applicable instructions or skills      | Recorded as unavailable standards evidence rather than a standards pass                          |
| Production telemetry emitters             | Reviewed against `/architecture` (`mode=telemetry`) semantic conventions without inventing names |

## Built-In Workflow Instructions and Repository Standards

HVE Core retired generic language coding-standard instructions (Bash, Bicep, C#, PowerShell, Python, Rust, Terraform, and TypeScript) because current models handle general idioms directly.

HVE Core ships focused workflow and governance instructions (`copilot-tracking`, `copilot-tracking-location`, `hve-builder`, `backlog-guardrails`, `markdown`, `writing-style`, `telemetry-overlay`, and `vex-standards`), while each repository supplies project-specific conventions through `.github/instructions/` or Workspace-origin skills under `.github/skills/coding-standards/`.

Instructions apply passively to matching files, whereas skills load on demand when the standards perspective selects them. When both cover the same language or framework in your repository, keep their rules aligned.

> [!TIP]
> When authoring a repository language skill, check matching `.github/instructions/` files for contradictions so Copilot does not generate code that the standards perspective immediately flags.

## Authoring a Custom Skill

Extend the standards perspective by creating a `SKILL.md` file under `.github/skills/coding-standards/` in your repository. The perspective treats it as Workspace origin and selects it when its `name` or `description` matches changed languages, frameworks, or file types.

### Skill Stacking

Skills stack. Reviewing a Python change can combine your repository's language skill (`python-enterprise`) with a framework skill (`api-standards`). Findings from every loaded skill appear together in `review.md`, each citing the skill and criterion behind it.

```mermaid
flowchart TD
  accTitle: Skill stacking
  accDescr: The standards perspective combines applicable repository instructions with workspace-specific language and framework skills and reports findings that cite the source behind each one.
  subgraph "Your repository"
    A["Repository instructions<br/>.github/instructions/"]
    B["python-enterprise<br/>SKILL.md"]
    C["react-standards<br/>SKILL.md"]
  end

  D["Standards perspective"]
  D -->|".py files"| A & B
  D -->|".tsx files"| C
  D -->|"findings with skill provenance"| E["Review report"]
```

### Directory Structure

Place custom skills under `.github/skills/coding-standards/{your-package}/{skill-name}/`:

```text
.github/skills/coding-standards/
└── contoso/
    └── python-enterprise/
        ├── SKILL.md
        └── references/
            └── api-conventions.md
```

### SKILL.md Template

```yaml
---
name: python-enterprise
description: >-
  Contoso Python enterprise standards covering internal API conventions,
  approved libraries, and production deployment requirements.
---
```

The `name` and `description` fields are required. Because `description` drives selection, name the languages, frameworks, or file extensions your skill targets.

### Checklist Structure

Organize checks into numbered sections with concrete, verifiable bullet items. The following fenced block shows literal Markdown source:

```markdown
## Core Checklist

### 1. API Conventions

* Use `@api_version("v2")` decorator on all public endpoint functions.
* Return `ApiResponse` wrapper for all HTTP handlers.
* Include `correlation_id` in every log statement within request handlers.

### 2. Approved Libraries

* Use `httpx` for HTTP clients (not `requests`).
* Use `pydantic` for data validation (not manual dict parsing).
* Pin all production dependencies with exact versions in `pyproject.toml`.
```

### What Makes a Good Skill

| Quality         | Guidance                                                                               |
|-----------------|----------------------------------------------------------------------------------------|
| Specificity     | Make each check verifiable from changed code without running the application           |
| Traceability    | Group checks into named, numbered sections so findings cite a specific criterion       |
| Scope alignment | Write `description` to match only the languages and frameworks you intend to cover     |
| Consequence     | State why each check matters because findings must explain consequences                |
| Concise scope   | Keep checklists focused so every check stays actionable without diluting review signal |
| No duplication  | Avoid repeating checks already covered by repository instructions or stacked skills    |

### Testing Your Skill

1. Place `SKILL.md` under `.github/skills/coding-standards/` in your repository.
2. Modify a file matching the skill's target language or framework.
3. Run `/code-review` on that change (the default functional suite runs the standards perspective).
4. Open `review.md` and inspect Context and limitations to verify your skill appears among loaded criteria sources and that findings cite it in `criterion` inside `review-state.json`.
5. If the skill was not selected, confirm its path gives it Workspace origin and its `description` names the language, framework, or file extension in the diff.

## Enterprise Scenarios

### Overlay Company Standards Across Repositories

A financial services team adds `.github/skills/coding-standards/woodgrove/python-finserv/SKILL.md` covering audit logging, PII handling, and approved cryptographic libraries alongside shared `.github/instructions/` files. The standards perspective loads both for every Python change and cites exact provenance on each finding.

### Add Coverage for an Additional Language

A team working in Go creates `.github/skills/coding-standards/tailspin/go-standards/SKILL.md` covering error wrapping, context propagation, and struct tag formatting. The standards perspective selects it whenever `.go` files appear in a change.

### Scope a Skill to a Specific Framework

A frontend team authors `.github/skills/coding-standards/northwind/react-standards/SKILL.md` whose description mentions React components, hooks, and JSX patterns. It activates only when `.tsx` or `.jsx` files appear in a diff, leaving backend changes unaffected.

## Reference

| Resource                        | Path                                                                                                |
|---------------------------------|-----------------------------------------------------------------------------------------------------|
| Standards perspective reference | `plugins/base/skills/code-review/references/standards.md`                                           |
| Review contract                 | `plugins/base/skills/code-review/references/review-contract.md`                                     |
| Code Review skill reference     | [Code Review skill reference](../../reference/skills/code-review)                                   |
| Standards output guidance       | [Code Review Standards Output Format](../../templates/full-review-output-format#standards-findings) |
| Code Review output guidance     | [Code Review Output Format](../../templates/full-review-output-format)                              |
| Engineering fundamentals        | [Engineering Fundamentals](../../templates/engineering-fundamentals)                                |
| Skill authoring guide           | [Authoring Custom Skills](../../customization/skills)                                               |
| Contributing skills             | [Contributing: Skills](../../contributing/skills)                                                   |
| HVE Core plugin manifest        | `plugin.json`                                                                                       |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
