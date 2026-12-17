# Setup Methods

HVE Core supports several setup routes across Copilot CLI, GitHub Copilot App, VS Code, devcontainers, and Codespaces. Start with the [Copilot Plugin](cli-plugins) unless you need Marketplace VSIX attestations, repository-owned copies, a pinned clone, or a live contributor checkout.

Choose All (`hve-core`) or core focused plugins from the [plugin selection table](../../plugins/hve-core#choose-a-plugin) (`hve-base`, `hve-delivery`, `hve-planning`, and `hve-trust-and-safety`), plus optional opt-in `hve-experimentation`. Do not combine All with core focused plugins. For MCP setup or a repository-owned copy, invoke `/hve-setup` (`/hve-core:hve-setup` or `/hve-base:hve-setup` in VS Code).

## Available Methods

| Category                  | Method                                                               | Best for                                                                                       | Complexity |
|---------------------------|----------------------------------------------------------------------|------------------------------------------------------------------------------------------------|------------|
| Plugin channels           | [Copilot Plugin](cli-plugins)                                        | Copilot CLI (`main`, release branches, or tags via `#ref`), GitHub Copilot App, and VS Code    | Low        |
| Attested VSIX             | [VS Code Extension](extension)                                       | Visual Studio Marketplace Stable and PreRelease channels with release attestations             | Low        |
| Team defaults             | [Repository Default](../install#offer-the-plugin-to-your-team)       | Offering the plugin to everyone who opens a repository via `.github/copilot/settings.json`     | Low        |
| Owned copy                | [Repository Copy](../install#copy-hve-core-into-your-repository)     | Copying root manifest components into `.github/` with `/hve-setup` for local ownership         | Low        |
| Live contributor checkout | [Live Directory Marketplace](cli-plugins#live-directory-marketplace) | Testing local plugin changes live from disk via `/setup-local-dev` or `npm run plugin:local:*` | Low        |
| Clone recipes             | [Git Submodule](submodule)                                           | Pinned commit tracked in Git for a team                                                        | Medium     |
| Clone recipes             | [Git-Ignored Clone](git-ignored)                                     | Solo devcontainer copy excluded from repository history                                        | Low        |
| Clone recipes             | [Peer Clone](peer-clone)                                             | Sibling clone next to your project for local VS Code                                           | Medium     |
| Clone recipes             | [Multi-Root Workspace](multi-root)                                   | Editing an organization fork beside your project                                               | Medium     |
| Clone recipes             | [Mounted Workspace](mounted)                                         | Sharing one host copy across local devcontainers                                               | Medium     |
| Clone recipes             | [GitHub Codespaces](codespaces)                                      | Cloud containers using repository defaults or an in-repo clone                                 | Low        |

## Compare Setup Methods

Use these criteria to narrow down the right route:

1. Do you need to modify or pin HVE Core files in Git?
   * No: install the [Copilot Plugin](cli-plugins), commit [repository defaults](../install#offer-the-plugin-to-your-team), or install the [VS Code Extension](extension) for attested VSIX releases.
   * Yes: copy components into your repository with `/hve-setup`, pin a [Git Submodule](submodule), or keep a local clone.
2. Are you setting up one workstation or a shared team repository?
   * Individual workstation: Copilot Plugin, VS Code Extension, or a local clone recipe.
   * Shared team repository: repository defaults in `.github/copilot/settings.json`, a repository copy, a Git Submodule, or an organization fork.
3. Which environment do you run in?
   * Copilot CLI, GitHub Copilot App, local VS Code, local devcontainers, or GitHub Codespaces.

### Decision Matrix

| Need                                                           | Scope        | Updates                                      | Recommended method                                                   |
|----------------------------------------------------------------|--------------|----------------------------------------------|----------------------------------------------------------------------|
| Current flat catalog and canvases across CLI, App, and VS Code | Any          | Manual refresh on branch refs, fixed on tags | [Copilot Plugin](cli-plugins)                                        |
| Same plugin defaults for everyone opening a repository         | Team         | Managed through repository settings          | [Repository Default](../install#offer-the-plugin-to-your-team)       |
| Attested Marketplace Stable or PreRelease builds               | Any          | Visual Studio Marketplace updates            | [VS Code Extension](extension)                                       |
| Customized copy owned directly inside `.github/`               | Team         | Controlled via `/hve-setup`                  | [Repository Copy](../install#copy-hve-core-into-your-repository)     |
| Commit-pinned dependency tracked in Git                        | Team         | Explicit submodule commits                   | [Git Submodule](submodule)                                           |
| Live local plugin development without copying files            | Contributor  | Live from working tree                       | [Live Directory Marketplace](cli-plugins#live-directory-marketplace) |
| Local editable clone without devcontainers                     | Solo         | Manual `git pull`                            | [Peer Directory Clone](peer-clone)                                   |
| Local editable clone inside a devcontainer                     | Solo         | Container rebuild or `git pull`              | [Git-Ignored Folder](git-ignored)                                    |
| Cloud development in Codespaces                                | Any          | Repository defaults or in-repo clone         | [GitHub Codespaces](codespaces)                                      |
| Organization fork open beside your application                 | Team or solo | Sync fork on your schedule                   | [Multi-Root Workspace](multi-root)                                   |
| Single host clone shared across local devcontainers            | Solo         | Host `git pull`                              | [Mounted Directory](mounted)                                         |

### Quick Decision Tree

```text
Need canvases, path-specific instructions, or focused plugins?
├─ Individual use ──────────────────────────────► Copilot Plugin
└─ Shared team defaults without copying files ──► Repository Default (.github/copilot/settings.json)

Need attested release packages from Visual Studio Marketplace?
└─ Yes ─────────────────────────────────────────► VS Code Extension

Contributing to HVE Core or testing unpublished plugin edits live?
└─ Yes ─────────────────────────────────────────► Live Directory Marketplace (/setup-local-dev)

Need to pin or customize HVE Core files?
├─ Repository owns the files under .github/ ────► Repository Copy (/hve-setup)
├─ Pinned Git commit shared by the team ────────► Git Submodule
├─ Local VS Code without containers ────────────► Peer Directory Clone
├─ Local devcontainer (self-contained) ─────────► Git-Ignored Folder
├─ Local devcontainers sharing one host copy ───► Mounted Directory
├─ Organization fork beside your project ───────► Multi-Root Workspace
└─ Cloud containers in Codespaces ──────────────► GitHub Codespaces
```

### How Each Method Loads

Copilot discovers HVE Core through a registered plugin marketplace (GitHub or local directory), a project's own `.github/` folders, literal folders declared in `.github/copilot/settings.json`, or VS Code extension forwarding.

| Method                     | How Copilot loads it                                                | Path-specific instructions                            | Release attestation              | Source tracking                          |
|----------------------------|---------------------------------------------------------------------|-------------------------------------------------------|----------------------------------|------------------------------------------|
| Copilot Plugin             | GitHub marketplace registration (`main`, branch, or tag ref in CLI) | Yes in VS Code (CLI does not surface plugin `rules`)  | None                             | Branch ref or fixed tag                  |
| VS Code Extension          | VS Code extension forwarding                                        | May not reach Copilot sessions                        | Yes (SLSA, SPDX, Stable OpenVEX) | Marketplace Stable or PreRelease channel |
| Repository Default         | Plugin offered by `.github/copilot/settings.json`                   | Yes in VS Code                                        | None                             | Configured repository ref                |
| Repository Copy            | Project `.github/` folders                                          | Yes                                                   | None                             | Committed in your repository             |
| Live Directory Marketplace | Local directory-source marketplace (live from disk)                 | Yes in VS Code (CLI does not surface plugin `rules`)  | None                             | Your local checkout                      |
| Git Submodule              | Settings folders, live directory marketplace, or plugin from source | Yes as a plugin in VS Code, unconfirmed from settings | None                             | Pinned Git commit                        |
| Git-Ignored Folder         | Live directory marketplace, plugin from source, or settings folders | Yes as a plugin in VS Code, unconfirmed from settings | None                             | Manual `git pull`                        |
| Peer Directory Clone       | Live directory marketplace or plugin from source                    | Yes in VS Code                                        | None                             | Manual `git pull`                        |
| Multi-Root Workspace       | Live directory marketplace or plugin from source                    | Yes in VS Code                                        | None                             | Organization fork                        |
| Mounted Directory          | Settings folders mounted inside workspace                           | Unconfirmed from settings                             | None                             | Shared host clone                        |
| GitHub Codespaces          | Repository defaults or in-repo clone settings                       | Yes with plugin defaults, unconfirmed from settings   | None                             | Depends on option                        |

Use one route at a time. Copilot does not deduplicate components arriving from multiple routes, so combining routes lists skills and subagents more than once.

See [Getting Started](../) to verify your setup and run your first workflow.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
