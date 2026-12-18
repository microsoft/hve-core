# Environment Customization

Customize the HVE Core DevContainer, VS Code workspace settings, MCP servers, and the GitHub Copilot coding agent environment while keeping tool pins synchronized.

## DevContainer Configuration

HVE Core uses an Ubuntu 22.04 (Jammy) base image with Node.js `26.13.1` (`.node-version`), Python `3.12.16` (`.python-version`), and PowerShell `7.4` pre-installed. Configuration lives in `.devcontainer/devcontainer.json` and includes extensions for Markdown editing, spell checking, and GitHub integration.

### Default Tool Stack

The DevContainer ships with these pinned tools:

* Node.js 26.13.1 with npm 11.20.0 (from `.node-version`)
* Python 3.12.16 (from `.python-version`)
* uv 0.13.6, pinned and SHA-256 verified for each supported Linux architecture
* PowerShell 7.4 with PSScriptAnalyzer 1.25.0, PowerShell-Yaml 0.4.7, and Pester 6.2.0
* Git and GitHub CLI
* GitHub Copilot CLI (`copilot`)
* Azure CLI
* shellcheck 0.11.0 for bash and workflow `run:` script validation
* zizmor 1.30.1 for GitHub Actions security auditing
* cosign for artifact signing and verification
* gitleaks for secret scanning

### Customizing for Your Team

To add tools or adjust versions, edit `.devcontainer/devcontainer.json`. The `features` section controls language runtimes and CLIs:

```json
{
  "features": {
    "ghcr.io/devcontainers/features/node:1": {
      "version": "26.13.1",
      "pnpmVersion": "none"
    },
    "ghcr.io/devcontainers/features/python:1": {
      "version": "3.12.16",
      "installTools": false
    },
    "ghcr.io/devcontainers/features/powershell:1": {}
  }
}
```

Add published features from the [DevContainers feature registry](https://containers.dev/features):

```json
{
  "features": {
    "ghcr.io/devcontainers/features/terraform:1": {
      "version": "1.6"
    }
  }
}
```

### Lockfile

Building the dev container generates `devcontainer-lock.json` beside `devcontainer.json`, pinning each feature to an exact version and OCI SHA-256 digest. After modifying features in `devcontainer.json`, rebuild the dev container to refresh `devcontainer-lock.json` and commit both files together. Pull request validation fails if the lockfile is missing or out of sync.

### Adding VS Code Extensions

Add team extensions in `customizations.vscode.extensions` using `publisher.extensionId` format:

```json
{
  "customizations": {
    "vscode": {
      "extensions": [
        "streetsidesoftware.code-spell-checker",
        "davidanson.vscode-markdownlint",
        "ms-python.python"
      ]
    }
  }
}
```

### Lifecycle Scripts

Container setup executes these lifecycle hooks:

* `onCreateCommand` runs `.devcontainer/scripts/on-create.sh` to install shellcheck, zizmor, gitleaks, cosign, osv-scanner, and uv, each pinned and SHA-256 verified against `scripts/security/tool-checksums.json` (checked by `npm run lint:tool-version-consistency`), plus version-pinned PowerShell modules from `scripts/security/ps-module-versions.json`
* `updateContentCommand` runs `npm ci` at the repository root and `npm ci --prefix scripts/linting/workflow-validator --ignore-scripts`
* `postCreateCommand` runs `.devcontainer/scripts/post-create.sh` for final setup

## VS Code Settings

Workspace settings in `.vscode/settings.json` configure formatting, schema validation, and commit message instructions for contributors opening the repository in VS Code.

### Key Settings

```json
{
  "editor.formatOnSave": true,
  "[markdown]": {
    "editor.defaultFormatter": "davidanson.vscode-markdownlint"
  },
  "search.followSymlinks": false
}
```

### Copilot Discovery

Repository-maintainer-only rules and tooling live under `.github/`. Distributable focused content lives in flat packages under `plugins/<pkg>/` beside each manifest:

```text
plugins/
  {pkg}/plugin.json
  {pkg}/agents/{name}.agent.md
  {pkg}/instructions/{name}.instructions.md
  {pkg}/skills/{skill-name}/SKILL.md
  {pkg}/extensions/{ext-name}/extension.mjs
```

VS Code caches path-specific instructions for the lifetime of the window. After adding or editing `.instructions.md` files, run **Developer: Reload Window** so new chat sessions pick up the change.

VS Code's `chat.agentFilesLocations`, `chat.instructionsFilesLocations`, and
`chat.agentSkillsLocations` apply to local VS Code workspace discovery and do
not configure Copilot CLI or GitHub Copilot App. To test local HVE Core plugins
live across VS Code, VS Code Agents App, GitHub Copilot App, and Copilot CLI
without copying files or modifying manifests, run the contributor-only
`/setup-local-dev` skill or `npm run plugin:local:install -- <plugin>` (see
[Live Directory Marketplace](../getting-started/methods/cli-plugins#live-directory-marketplace)).
For one-off CLI checks without installing, pass `--plugin-dir` from outside the
checkout.

In a consumer repository that uses HVE Core, remove legacy `chat.*Locations` entries pointing at an HVE Core clone once Copilot harness delivery is confirmed so skills and agents do not load twice (see [Use One Route at a Time](../getting-started/install#use-one-route-at-a-time)). To load customizations from a subfolder such as a submodule, declare its folders in `.github/copilot/settings.json` as shown in [Work From a Clone](../getting-started/install#work-from-a-clone).

### YAML Schema Validation

The workspace binds JSON Schema validation for structured ADR records when `redhat.vscode-yaml` is installed:

```json
{
  "yaml.schemas": {
    "./plugins/planning/skills/architecture/assets/schemas/adr-frontmatter.schema.json": [
      "docs/planning/adrs/[0-9][0-9][0-9][0-9]-*.md"
    ]
  }
}
```

### Commit Message Instructions

VS Code commit message generation points to the same conventions file used by `/git-workflow`:

```json
{
  "github.copilot.chat.commitMessageGeneration.instructions": [
    {
      "file": "plugins/delivery/skills/git-workflow/references/commit-message.md"
    }
  ]
}
```

## MCP Server Integration

Model Context Protocol (MCP) servers connect Copilot to external tools and data sources.

### Configuration

Copilot reads workspace MCP servers from `.mcp.json` at the repository root under a top-level `mcpServers` object, and reads user-level servers from `~/.copilot/mcp-config.json` (or `$COPILOT_HOME/mcp-config.json`). Stdio servers specify `command` and `args`, while HTTP servers specify `"type": "http"` and `url`.

HVE Core ships `.mcp.json.sample` at the repository root with optional servers such as WorkIQ and Figma. Copy it to `.mcp.json` and remove unused servers. `.gitignore` excludes `.mcp.json` from commits. Leave `github` out of `.mcp.json` because Copilot includes a built-in GitHub MCP server.

### Adding Team-Specific MCP Servers

Add an entry to `mcpServers` using the same key referenced by agent `tools:` entries (`contoso-api/<tool>` or `contoso-api/*`):

```json
{
  "mcpServers": {
    "figma": {
      "type": "http",
      "url": "https://mcp.figma.com/mcp"
    },
    "contoso-api": {
      "type": "http",
      "url": "https://mcp.contoso.com/v1/"
    }
  }
}
```

Keep tokens out of `.mcp.json`. Reference secrets with `${NAME}` environment variables in `env` values or HTTP headers and supply those variables outside the repository. Because `.mcp.json` does not use `${input:...}` or `${command:...}` prompts, migrate any `.vscode/mcp.json` servers that rely on them to `.mcp.json`. See [MCP Server Configuration](../getting-started/mcp-configuration) for supported HVE Core servers.

## Coding Agent Environment

The GitHub Copilot coding agent runs in a GitHub Actions environment provisioned by `.github/workflows/copilot-setup-steps.yml`, separate from the local DevContainer.

### Pre-Installed Tools

* Node.js 26.13.1 (from `.node-version`) with npm dependencies from `package.json`
* Python 3.12.16 (from `.python-version`)
* uv 0.13.6, matching the DevContainer release
* PowerShell 7.4 with PSScriptAnalyzer 1.25.0, PowerShell-Yaml 0.4.7, and Pester 6.2.0
* shellcheck 0.11.0 and zizmor 1.30.1, SHA-256 verified against `scripts/security/tool-checksums.json`
* cosign for artifact signing and verification
* osv-scanner for dependency vulnerability scanning

### Adding Tools for the Coding Agent

Add SHA-verified installation steps to `.github/workflows/copilot-setup-steps.yml` and register the same version and per-architecture digests in `scripts/security/tool-checksums.json`:

```yaml
- name: Install custom tool
  env:
    TOOL_VERSION: '1.0.0'
    TOOL_SHA256: 'abc123...'
  run: |
    curl -sLO "https://example.com/tool_${TOOL_VERSION}.tar.gz"
    echo "${TOOL_SHA256}  tool_${TOOL_VERSION}.tar.gz" | sha256sum -c -
    tar -xzf "tool_${TOOL_VERSION}.tar.gz" tool
    sudo install tool /usr/local/bin/tool
```

Use `workflow_dispatch` on `copilot-setup-steps.yml` to test setup updates before coding agent sessions consume them.

## Environment Synchronization

The DevContainer (`.devcontainer/scripts/on-create.sh`) and coding agent (`.github/workflows/copilot-setup-steps.yml`) share the same core tool stack, with `gitleaks` kept local to the DevContainer for local secret scanning.

| Tool                    | DevContainer | Coding Agent |
|-------------------------|--------------|--------------|
| Node.js 26.13.1         | Yes          | Yes          |
| Python 3.12.16          | Yes          | Yes          |
| uv 0.13.6               | Yes          | Yes          |
| PowerShell 7.4          | Yes          | Yes          |
| PSScriptAnalyzer 1.25.0 | Yes          | Yes          |
| Pester 6.2.0            | Yes          | Yes          |
| shellcheck              | Yes          | Yes          |
| zizmor                  | Yes          | Yes          |
| cosign                  | Yes          | Yes          |
| osv-scanner             | Yes          | Yes          |
| gitleaks                | Yes          | No           |

Pin updates apply to newly created environments. Rebuild existing DevContainers and recreate project virtual environments from committed lockfiles to pick up runtime or certificate updates.

1. Decide whether the new or updated tool belongs in the DevContainer, the coding agent, or both.
2. Update `.devcontainer/scripts/on-create.sh` and `.github/workflows/copilot-setup-steps.yml` as needed.
3. Update `scripts/security/tool-checksums.json` and run `npm run lint:tool-version-consistency`.
4. Rebuild the DevContainer and test `copilot-setup-steps.yml` via `workflow_dispatch`.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
