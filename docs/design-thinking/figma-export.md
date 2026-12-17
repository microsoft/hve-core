# Export DT Artifacts to Figma

`/design-thinking mode=export` moves `.copilot-tracking/dt/` artifacts onto collaborative FigJam boards or structured Figma Design files. In VS Code with a plugin installed, invoke `/hve-core:design-thinking mode=export` (for All) or `/hve-planning:design-thinking mode=export` (for `hve-planning`).

For optional Mural board facilitation instead of Figma, install the opt-in `hve-experimentation` plugin and invoke `/mural`.

## When to Use

Use Figma export when your team wants to review or facilitate around artifacts such as:

* Method 1 stakeholder maps and constraints
* Method 3 synthesis themes and evidence clusters
* Method 4 idea clusters and convergence candidates
* Method 5 concepts and evaluation notes
* Method 6 prototype plans and testing hypotheses

The export is additive to Design Thinking coaching and does not replace `.copilot-tracking/dt/` artifacts.

## Output Types

| Type                 | Tool              | Best For                                                                                             |
|----------------------|-------------------|------------------------------------------------------------------------------------------------------|
| **FigJam** (default) | FigJam board      | Collaborative whiteboarding: sticky notes, text, connectors, and diagrams for workshop facilitation. |
| **Design**           | Figma Design file | Structured frames with auto-layout for higher-fidelity visual outputs and stakeholder presentations. |
| **Both**             | One of each       | Teams that want both a working board and a structured summary.                                       |

## Prerequisites

* A completed or in-progress DT project under `.copilot-tracking/dt/{project-slug}/`
* A Figma account with a Dev or Full seat on a Professional, Organization, or Enterprise plan (recommended for sustained usage)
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

Run `/design-thinking mode=export` with your project slug and optional inputs, or accept the board-export offer presented at method milestones during `/design-thinking mode=coach`. The skill reads your project artifacts, asks for explicit per-target write confirmation before creating or modifying any Figma board or file, and reports the created target after confirmation.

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
* Card components where each artifact item renders as a styled card colored by type (evidence, insight, question, decision, constraint).
* Typography hierarchy using title (24px), body (16px), and label (12px) text.

## Rate Limits

The Figma MCP server applies rate limits based on your Figma plan:

| Plan                                                      | Limit                                     |
|-----------------------------------------------------------|-------------------------------------------|
| Starter, View, or Collab seats                            | Up to 6 tool calls per month              |
| Dev or Full seats on Professional/Organization/Enterprise | Per-minute limits (Figma REST API Tier 1) |

A typical DT export session uses 5-15 tool calls depending on the number of artifacts. Teams on Starter plans should batch exports carefully.

## Beta Notice

The `use_figma` write capability is currently in beta and free during the beta period. Figma has indicated this will eventually become a usage-based paid feature. Read-only tools such as `get_figjam` and `get_screenshot` are unaffected. `/design-thinking mode=export` treats `generate_diagram` as a write tool, so check Figma's [tool catalog](https://developers.figma.com/docs/figma-mcp-server/tools-and-prompts/) for its current billing.

## Troubleshooting

| Issue                       | Solution                                                                             |
|-----------------------------|--------------------------------------------------------------------------------------|
| `figma` tools not available | Add the Figma server to `.mcp.json` at the workspace root and restart VS Code        |
| Authentication fails        | Ensure your browser can reach `mcp.figma.com` and complete the OAuth flow            |
| Rate limit exceeded         | Check your Figma plan and upgrade to a Dev or Full seat for higher limits            |
| `use_figma` rejects writes  | Verify you have edit access to the target Figma file or create a new one             |
| Large exports timeout       | Break the export into per-method calls instead of exporting the full project at once |

## Next Steps

* [Design Thinking Coaching](dt-coach): Overview of `/design-thinking mode=coach` and session state
* [Design Thinking Guide](./): Design Thinking methods and spaces

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
