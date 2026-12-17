# Getting Started with HVE Core

Start a new chat and check that Copilot recognizes `/rpi`. Then try the README policy example.

| Step                       | What you do                                                                   | Hands-on time | Guide                                                            |
|----------------------------|-------------------------------------------------------------------------------|---------------|------------------------------------------------------------------|
| First interaction          | Invoke `/rpi` in Copilot CLI, Copilot App, or VS Code and confirm it responds | About 5 min   | [First Interaction](#first-interaction)                          |
| First workflow             | Run a README policy decision through Plan, Implement, Review, and Follow-up   | 15-20 min     | [Your First Full Workflow](first-workflow)                       |
| Optional research          | Investigate an unknown codebase question before or alongside planning         | About 5 min   | [Optional Research](first-research)                              |
| New contributor milestones | Progress through milestones toward independent day-to-day use                 | Ongoing       | [New Contributor Milestones](../hve-guide/roles/new-contributor) |

> [!TIP]
> Need installation help first? [Installing HVE Core](install) compares the Copilot plugin, GitHub Copilot App, VS Code extension, repository defaults, repository copies, and clones. Review [HVE Core Identity and Channels](packages) to compare branches, tags, and release attestations.

## First Interaction

Start a new chat and check that Copilot recognizes `/rpi` before starting a full workflow.

### Run Your First `/rpi` Command

| Client                                 | How to invoke `rpi`                            |
|----------------------------------------|------------------------------------------------|
| Copilot CLI                            | Type `/rpi` directly in an interactive session |
| GitHub Copilot App                     | Choose the `rpi` skill and enter your request  |
| VS Code with All (`hve-core`) plugin   | Use `/hve-core:rpi` in a Copilot chat session  |
| VS Code with focused `hve-base` plugin | Use `/hve-base:rpi` in a Copilot chat session  |
| Repository copy in VS Code             | Use `/rpi` directly in a Copilot chat session  |

1. Open your client and start a new session in a workspace. In VS Code, confirm that **Copilot** appears at the start of the chat title rather than **Local**.
2. Send this verification prompt using the invocation form for your client:

   ```text
   /rpi I am learning HVE Core. Explain when to use /rpi phase=full, when a single phase such as phase=plan or phase=research is enough, and when to use /code-review instead. Do not start a task yet.
   ```

3. Check that Copilot explains when to use a single phase, a full run, or `/code-review`.

### How Workflow Context Persists

RPI saves plans and review notes in `.copilot-tracking/`. Add that folder to `.gitignore` so your notes stay local. A later phase or new session resumes from those saved files instead of relying on chat history.

## Quick Troubleshooting

| Symptom                       | First check                                                                                                                                    |
|-------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------|
| Skill not listed              | Confirm the chat uses the **Copilot** harness (not **Local**), reload the VS Code window (`Developer: Reload Window`), and start a new session |
| Plugin skills missing prefix  | In VS Code, prefix the skill with the plugin name, for example `/hve-core:rpi` or `/hve-base:rpi`                                              |
| Specialist subagents missing  | Skills call specialist subagents. You won't see those subagents in the picker                                                                  |
| Duplicate skills or subagents | Keep a single installation route and do not combine All (`hve-core`) with core focused plugins                                                 |
| Cloned folders ignored        | Check that `.github/copilot/settings.json` uses literal relative paths inside a trusted checkout                                               |

See [Troubleshooting](troubleshooting) for client-specific diagnostics, canvas checks, and proxy registry guidance.

## Optional Scripts

HVE Core includes utility scripts you can copy into a project's `scripts/` directory and adapt as needed:

| Script                                             | Purpose                                                  |
|----------------------------------------------------|----------------------------------------------------------|
| `scripts/linting/Validate-MarkdownFrontmatter.ps1` | Validate typed-artifact frontmatter and Markdown footers |
| `scripts/linting/Invoke-PSScriptAnalyzer.ps1`      | Run PSScriptAnalyzer with project settings               |
| `scripts/security/Test-DependencyPinning.ps1`      | Check GitHub Actions for pinned dependencies             |

## Next Steps

* Run the README policy decision end to end in [Your First Full Workflow](first-workflow)
* Explore an unknown codebase question on demand in [Optional Research](first-research)
* Learn the methodology and canvas controls in [RPI Workflow](../rpi/) and [RPI Workflow Canvas](../rpi/rpi-workflow-canvas)
* Configure optional external tools in [MCP Server Configuration](mcp-configuration)
* Explore [Design Thinking](../design-thinking/) or your [Role Guides](../hve-guide/roles/)

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
