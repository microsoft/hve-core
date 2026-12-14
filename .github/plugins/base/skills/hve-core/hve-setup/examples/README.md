---
title: HVE Setup Examples
description: Common usage examples for the hve-setup skill scripts
---

## Script Usage Examples

### Environment Detection

Detect whether the current environment is local, devcontainer, or Codespaces.

```powershell
./scripts/detect-environment.ps1
```

```bash
./scripts/detect-environment.sh
```

### Full Component Set

Phase 7 copies the components declared in the source clone's root `plugin.json`. Omit the source prefix (`.github/` or `.github/plugins/<topic>/`) from selection names, not from the source checkout.

```powershell
$plugin = Get-Content ./lib/hve-core/plugin.json -Raw | ConvertFrom-Json
$prefix = '^\.github/(?:plugins/[a-z0-9][a-z0-9-]*/)?'
$components = @(
    $plugin.agents | ForEach-Object { $_ -creplace $prefix, '' -creplace '\.agent\.md$', '.md' }
    $plugin.commands | ForEach-Object { $_ -creplace "${prefix}prompts/", 'commands/' -creplace '\.prompt\.md$', '.md' }
    $plugin.rules | ForEach-Object { $_ -creplace "${prefix}instructions/", 'rules/' }
    $plugin.skills | ForEach-Object { $_ -creplace $prefix, '' }
)
```

```bash
mapfile -t components < <(jq -r '
  def localpath: sub("^\\.github/(plugins/[a-z0-9][a-z0-9-]*/)?"; "");
  (.agents[] | localpath | sub("\\.agent\\.md$"; ".md")),
  (.commands[] | localpath | sub("^prompts/"; "commands/") | sub("\\.prompt\\.md$"; ".md")),
  (.rules[] | localpath | sub("^instructions/"; "rules/")),
  (.skills[] | localpath)' ./lib/hve-core/plugin.json)
```

### Collision Detection

Report component types and target collisions before copying.

```powershell
./scripts/collision-detection.ps1 -HveCoreBasePath ./lib/hve-core -TargetRoot . -Component $components
```

```bash
bash ./scripts/collision-detection.sh ./lib/hve-core . "${components[@]}"
```

### Component Copy

Copy the full set from the HVE-Core source into the target project.

```powershell
./scripts/component-copy.ps1 -HveCoreBasePath ./lib/hve-core -TargetRoot . -SelectionName all -Component $components
```

```bash
bash ./scripts/component-copy.sh ./lib/hve-core . all "${components[@]}"
```

Preserve components the user chose to keep during collision resolution.

```powershell
./scripts/component-copy.ps1 -HveCoreBasePath ./lib/hve-core -TargetRoot . -SelectionName all -Component $components -KeepExisting -Collisions @('skills/rpi/rpi')
```

```bash
# collisions.txt contains one selection to keep per line, such as skills/rpi/rpi.
KEEP_EXISTING=true COLLISIONS_FILE=./collisions.txt \
  bash ./scripts/component-copy.sh ./lib/hve-core . all "${components[@]}"
```

### Upgrade Preview and Reversible Quarantine

Preview membership and digest deltas without writing (works even when the source and installed version strings are identical).

```powershell
./scripts/component-copy.ps1 -HveCoreBasePath ./lib/hve-core -TargetRoot . -SelectionName all -Component $components -PreviewUpgrade
```

```bash
PREVIEW_UPGRADE=true \
  bash ./scripts/component-copy.sh ./lib/hve-core . all "${components[@]}"
```

Apply an upgrade while preserving user-modified files and quarantining only explicitly reviewed, unchanged retired managed files outside `.github/` discovery.

```powershell
./scripts/component-copy.ps1 -HveCoreBasePath ./lib/hve-core -TargetRoot . -SelectionName all -Component $components `
  -PreserveModified -RetireUnchanged -RetirePath @('.github/agents/hve-core/retired-example.agent.md')
```

```bash
# retire-paths.txt contains one reviewed target-relative retired path per line.
PRESERVE_MODIFIED=true RETIRE_UNCHANGED=true RETIRE_PATHS_FILE=./retire-paths.txt \
  bash ./scripts/component-copy.sh ./lib/hve-core . all "${components[@]}"
```

### Upgrade Detection

Check whether an existing installation needs upgrading.

Output includes the installed profile and component paths. Validate against root `plugin.json` and run `-PreviewUpgrade` (`PREVIEW_UPGRADE=true`) to inspect exact file deltas even when `VERSION_CHANGED=false`.

```powershell
./scripts/upgrade-detection.ps1 -HveCoreBasePath ./lib/hve-core
```

```bash
./scripts/upgrade-detection.sh ./lib/hve-core
```

### Validate Installation

Verify a clone-based installation for a specific method.

```powershell
./scripts/validate-installation.ps1 -BasePath ./my-project -Method 1
```

Validate a multi-root workspace installation (method 5).

```powershell
./scripts/validate-installation.ps1 -BasePath ./my-project -Method 5
```

### Validate Extension

Check whether the HVE-Core VS Code extension is installed.

```powershell
./scripts/validate-extension.ps1
```

Use an alternate VS Code CLI.

```powershell
./scripts/validate-extension.ps1 -CodeCli 'code-insiders'
```

### File Status Check

Compare installed file hashes against the tracking manifest.

```powershell
./scripts/file-status-check.ps1
```

```bash
./scripts/file-status-check.sh
```

### Eject a Component

Mark every file of a managed component as ejected so upgrades no longer overwrite it.

```powershell
./scripts/eject.ps1 -Component skills/rpi/rpi
```

```bash
./scripts/eject.sh skills/rpi/rpi
```

*🤖 Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.*
