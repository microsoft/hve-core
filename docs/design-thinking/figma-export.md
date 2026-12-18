# Export DT Artifacts to Figma

Export copies project artifacts from `.copilot-tracking/dt/` to FigJam or Figma Design using `/design-thinking mode=export`. The originals stay in `.copilot-tracking/dt/`. In VS Code with a plugin installed, invoke `/hve-core:design-thinking mode=export` (for All) or `/hve-planning:design-thinking mode=export` (for `hve-planning`).

For optional Mural board facilitation instead of Figma, install the opt-in `hve-experimentation` plugin and invoke `/mural`.

## When to Use

Use Figma export when your team wants to review or facilitate around artifacts such as:

* Method 1 stakeholder maps and constraints
* Method 3 synthesis themes and evidence clusters
* Method 4 idea clusters and convergence candidates
* Method 5 concepts and evaluation notes
* Method 6 prototype plans and testing hypotheses

## Output Types

Choose FigJam for a workshop or Figma Design for a structured summary.

| Type                 | Tool              | Best For                                                                |
|----------------------|-------------------|-------------------------------------------------------------------------|
| **FigJam** (default) | FigJam board      | Workshop facilitation with sticky notes, text, connectors, and diagrams |
| **Design**           | Figma Design file | Structured summary with auto-layout frames for stakeholder reviews      |
| **Both**             | One of each       | Both a workshop board and a structured summary                          |

## Prerequisites

* A completed or in-progress DT project under `.copilot-tracking/dt/{project-slug}/`
* A Figma account with edit access to your target workspace or file
* The `figma` MCP server configured as described in [Setup](#setup)

## Setup

Add the Figma MCP server to the `mcpServers` object in `.mcp.json` at your workspace root:

```json
{
  "mcpServers": {
    "figma": {
      "type": "http",
      "url": "https://mcp.figma.com/mcp"
    }
  }
}
```

Copilot reads `.mcp.json` in VS Code and in Copilot CLI. To make the server available in every workspace, add the entry to your user configuration at `~/.copilot/mcp-config.json`, which also uses a top-level `mcpServers` object. HVE Core's repository root includes `.mcp.json.sample` with this entry and a WorkIQ server.

No local installation, API keys, or credential files are required. The Figma MCP server is hosted by Figma and handles authentication via browser OAuth on first use.

After adding the configuration, restart VS Code. Before exporting anything, `/design-thinking mode=export` calls the Figma `whoami` tool to confirm that the server is connected and you are signed in. If the server is missing, the skill stops and prints these setup steps.

> [!NOTE]
> If you already configured Figma in `.vscode/mcp.json`, VS Code still forwards that server to Copilot sessions. Add the entry to `.mcp.json` as well to use it in Copilot CLI.

## Usage and Confirmation Gate

Run `/design-thinking mode=export` with your project slug and optional inputs, or accept the board-export offer presented at method milestones during `/design-thinking mode=coach`. Confirm each destination separately before the skill creates or modifies any Figma board or file. After confirmation, the skill writes the export and reports the created target.

### Basic export (FigJam board from latest method)

```text
/design-thinking mode=export project-slug=factory-floor-maintenance
```

### Export a specific method

```text
/design-thinking mode=export project-slug=customer-support-ai method=1 board-title="Stakeholder Map"
```

### Export as Figma Design file

```text
/design-thinking mode=export project-slug=warehouse-onboarding method=3 output-type=design
```

### Export both formats

```text
/design-thinking mode=export project-slug=incident-response output-type=both
```

## What Gets Exported

### FigJam Boards

FigJam exports create a collaborative whiteboard with:

* Header section with project name, method name, date, and status.
* Theme and category sections arranged left to right with color-coded sticky notes.
* Mermaid-generated diagrams for stakeholder relationships (M1), theme-evidence clusters (M3), and test flows (M8).
* Footer section with summary, open questions, or how-might-we prompts.

### Figma Design Files

Design file exports create structured frames with:

* Auto-layout frames with consistent spacing and alignment across all content.
* Card colors that identify evidence, insights, questions, decisions, and constraints.
* Typography hierarchy using title (24px), body (16px), and label (12px) text.

## Limits and Pricing

Check Figma's current limits and pricing before you export. They depend on your plan, seat, and tools. `/design-thinking mode=export` treats `generate_diagram` as a write tool and requires explicit confirmation before creating or modifying any board or file. Check Figma's [tool catalog](https://developers.figma.com/docs/figma-mcp-server/tools-and-prompts/) for current tool details.

## Troubleshooting

| Issue                       | Solution                                                                             |
|-----------------------------|--------------------------------------------------------------------------------------|
| `figma` tools not available | Add the Figma server to `.mcp.json` at the workspace root and restart VS Code        |
| Authentication fails        | Ensure your browser can reach `mcp.figma.com` and complete the OAuth flow            |
| Rate limit exceeded         | Check Figma's current limits for your plan and seat, or export one method at a time  |
| `use_figma` rejects writes  | Verify you have edit access to the target Figma file or create a new one             |
| Large exports timeout       | Break the export into per-method calls instead of exporting the full project at once |

## Next Steps

* [Design Thinking Coaching](dt-coach): Overview of `/design-thinking mode=coach` and session state
* [Design Thinking Guide](./): Design Thinking methods and spaces

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
