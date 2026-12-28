# Forking and Extending HVE Core

Fork HVE Core when your organization needs a private plugin marketplace, modified core skills, custom validation scripts, or divergent release governance beyond team defaults and owned repository copies.

## When to Fork

Forking gives your organization full control over every manifest, skill, and validation script at the cost of ongoing upstream merges. Compare it with lighter options before committing.

### Fork when you need to

* Replace core HVE Core skills or subagents with organization-specific versions across many repositories
* Publish a private plugin marketplace with internal skills or custom focused plugins
* Modify manifest synchronization, extension packaging, or validation rules
* Enforce custom CI governance or release policies across your organization

### Stay with team defaults or owned copies when you

* Share upstream HVE Core plugins via `.github/copilot/settings.json` and add team rules in `.github/instructions/`
* Add custom team skills in your own repository's `.github/skills/` with `/hve-builder`
* Copy HVE Core into one repository via `/hve-setup` so that repository can edit its local copies directly

> [!IMPORTANT]
> Forking introduces ongoing maintenance work. Every upstream change requires review, merge, and potential conflict resolution. Prefer team defaults or owned repository copies when they meet your requirements.

## Fork Setup

### Step 1: Create the fork

Fork the repository into a personal account or organization:

```bash
gh repo fork microsoft/hve-core --org your-org --clone
cd hve-core
```

### Step 2: Configure the upstream remote

```bash
git remote add upstream https://github.com/microsoft/hve-core.git
git fetch upstream
```

### Step 3: Install dependencies

```bash
npm ci
```

If your network blocks public package registries, see [Install behind a restricted network](../contributing/validation#install-behind-a-restricted-network) and [Enterprise Artifact Hub](enterprise-artifact-hub). Configure registry overrides through environment variables rather than tracked files so the fork stays restorable across workstations.

### Step 4: Make initial configuration changes

Update these files to match your organization:

* `package.json` (`name`, `description`, and `repository` fields)
* `plugin.json`, every `plugins/<pkg>/plugin.json`, and `.github/plugin/marketplace.json` (`homepage` and `repository` URLs, since `npm run plugin:validate` enforces metadata parity)
* `README.md` (branding, installation commands, and support contacts)
* `CONTRIBUTING.md` (team contribution rules)
* `SECURITY.md` (organization security reporting instructions)

### Step 5: Verify the build

```bash
npm run plugin:sync
npm run plugin:validate
npm run validate:local
```

## Customization Areas

### 1. Plugin Packages and Paths

Distributable skills, instructions, subagents, and canvas extensions live in flat directories under `plugins/<pkg>/` (`skills/`, `instructions/`, `agents/`, `extensions/`). Repository-maintainer-only assets directly under `.github/{agents,instructions,skills,extensions}/` remain excluded from plugin manifests and VSIX packaging. Run `npm run plugin:sync` after adding, moving, or removing distributable files so root `plugin.json` and every focused `plugins/<pkg>/plugin.json` stay in sync.

### 2. VS Code Extension Packaging

The `extension/` directory holds packaging templates for distributing the root `plugin.json` component set as a VS Code extension. Update `extension/templates/` to change extension metadata or Marketplace copy. See the [VS Code Extension API](https://code.visualstudio.com/api) and `extension/PACKAGING.md` for packaging rules. Because the VSIX omits canvases and opt-in `hve-experimentation` and its instructions may not reach Copilot sessions, prefer plugin distribution when teams need the full set.

### 3. MCP Servers

Add organization MCP servers to `.mcp.json.sample` at the repository root. Copilot reads workspace servers from `.mcp.json` under a top-level `mcpServers` object, so teams copy `.mcp.json.sample` to `.mcp.json` locally. Keep server keys identical to the `server/tool` or `server/*` names listed in agent `tools:` arrays. Omit a `github` entry because Copilot provides one natively, and reference secrets with `${NAME}` environment variables instead of literal tokens.

### 4. npm Scripts and Validation

Adjust scripts in `package.json` and rules in `.markdownlint.json` or `scripts/linting/` to enforce organization-specific conventions. Keep local-safe checks inside `validate:local` and separate CI-owned or credential-dependent checks.

### 5. Release Configuration and Workflows

Update `release-please-config.json`, `release-please-prerelease-config.json`, and workflows under `.github/workflows/` to match your release cadence, runner policies, and internal signing infrastructure.

## Distribute Your Fork

Because your fork keeps root `plugin.json`, `plugins/<pkg>/plugin.json`, and `.github/plugin/marketplace.json`, Copilot clients can install plugins from your fork directly. Standardize on one route per repository to avoid duplicate skills and ambiguous slash commands.

| Route              | How Teams Use It                                                                                                                                                               |
|--------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Plugin marketplace | Run `copilot plugin marketplace add <org>/hve-core` (or `<org>/hve-core#<ref>` in Copilot CLI to select a branch or tag), then install `hve-core@hve-core` or a focused plugin |
| Repository default | Commit `.github/copilot/settings.json` pointing at `<org>/hve-core` so every contributor who opens that repository gets the same plugin selection                              |
| Local checkout     | Register a local clone with `node scripts/plugins/local-plugin.mjs` or add the clone directory in Copilot client settings when testing unreleased changes                      |

A repository default pointing at `contoso/hve-core` looks like this:

```json
{
  "extraKnownMarketplaces": {
    "hve-core": {
      "source": {
        "source": "github",
        "repo": "contoso/hve-core"
      }
    }
  },
  "enabledPlugins": {
    "hve-core@hve-core": true
  }
}
```

The key under `extraKnownMarketplaces` must match the top-level `name` field in `.github/plugin/marketplace.json`. If you rename the marketplace in your fork, update both the `extraKnownMarketplaces` key and every `plugin@marketplace` reference in `enabledPlugins` and install commands.

[Installing HVE Core](../getting-started/install) covers updates, source switching, and verification steps in detail.

## Upstream Sync Workflow

Pull upstream changes regularly so security fixes, schema updates, and skill improvements remain small and reviewable.

### Fetch and review upstream changes

```bash
git fetch upstream
git log --oneline upstream/main..HEAD
git log --oneline HEAD..upstream/main
```

### Merge upstream changes

```bash
git checkout main
git merge upstream/main
```

### Resolve conflicts and validate

Conflicts commonly occur in files you customized:

* `package.json` (custom scripts or metadata)
* `.markdownlint.json` (style rules)
* `plugin.json` and `plugins/<pkg>/plugin.json` (membership changes)
* `.github/plugin/marketplace.json` (fork URLs or renamed marketplace)
* `.github/workflows/` (CI jobs or permissions)

After resolving conflicts, synchronize manifests and validate:

```bash
npm run plugin:sync
npm run plugin:validate
npm run validate:local
```

### Files to sync vs. keep

| Prefer Upstream                            | Keep Fork Customizations             |
|--------------------------------------------|--------------------------------------|
| Core scripts in `scripts/`                 | `package.json` (organization fields) |
| Schema files in `scripts/linting/schemas/` | `README.md` (branding and contacts)  |
| Upstream skills and instructions           | `.github/workflows/` (internal CI)   |
| Security scanners and validation rules     | `CONTRIBUTING.md` and `SECURITY.md`  |
| Reference docs under `docs/`               | Custom plugin packages and overrides |

## Maintaining Your Fork

* Sync with upstream on a predictable cadence (weekly or per release) to keep merge diffs small.
* Record the last synced upstream commit or tag in release notes or a tracking file so deltas stay auditable.
* When upstream retires a skill or agent, remove it from your fork, replace it with an organization-specific skill, or document a migration window before running `npm run plugin:sync`.
* Run `npm run plugin:sync`, `npm run plugin:validate`, and `npm run validate:local` after every sync.

## Further Reading

* [Installing HVE Core](../getting-started/install) for plugin, team default, owned copy, and clone routes
* [Managing the HVE Core Plugin Manifest](packages) for manifest sync and marketplace metadata rules
* [Contributing Guides](../contributing/) for artifact syntax and repository contributor conventions
* [Validation Commands and CI-Owned Lanes](../contributing/validation) for local-safe defaults and CI lanes

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
