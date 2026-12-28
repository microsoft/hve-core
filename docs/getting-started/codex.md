# Use HVE Core in Codex

The experimental adapter installs the skills, roles and scoped instructions listed in the root `plugin.json` for use in OpenAI Codex. It leaves the Copilot installation unchanged and excludes opt-in plugins outside the root manifest.

## Choose an installation

Use `--global` to make HVE available across projects for your user account. Use `--target` to install it in one repository for your team. Specify exactly one option for installation, inspection and removal. The Copilot plugin and extension don't install this adapter.

Run the npm commands from a Git checkout of HVE Core that contains `scripts/codex/`. The installer reads tracked packages, so a source archive without Git metadata won't work. Use the Node version in `.node-version` and run `npm ci` with your organization's approved registry to install the locked development dependencies. Codex needs `node` on its shell's `PATH` for rule selection. Your projects don't need the source's npm packages.

### Install for your account

Open Codex once to initialize your profile. `--global` uses the existing directory in `CODEX_HOME`, or `~/.codex` by default. Use the same profile in your terminal and the Codex app.

```bash
npm run codex:install -- --global --dry-run
npm run codex:install -- --global
npm run codex:doctor -- --global
```

If the preview reports an unowned `skills/hve-rpi/SKILL.md`, move the entire old `hve-rpi` folder to a backup outside all skill directories. Repeat the preview before installing. To restore the old skill later, uninstall the global adapter first, then move the backup back to its original location.

Global mode installs `skills/hve-*`, `agents/hve-*.toml` and `.hve-codex/` in your profile. It leaves personal instructions, configuration and repositories untouched. HVE entries direct Codex to read scoped rules when you use them. Workflow outputs belong to the active project.

### Install in one project

Set `TARGET` to the absolute path of a separate existing project. Review the preview before installing.

```bash
TARGET=/absolute/path/to/team-project
npm run codex:install -- --target "$TARGET" --dry-run
npm run codex:install -- --target "$TARGET"
npm run codex:doctor -- --target "$TARGET"
```

Project mode installs a managed instruction block in the effective root instructions. It refuses personal profiles as project targets. Both modes use the same skill names. To avoid duplicate entries, use one mode for a given project when possible.

### Check the installation

Look for `ok: true`, `issues: []` and the intended `scope`. `doctor` checks ownership, file hashes, modes and, for project installs, the instruction block. `codexOnPath: false` is informational when your IDE bundles Codex. A successful check does not verify model access, service credentials or native discovery.

Open a project in Codex, review its instructions and use the client's normal trust mechanism. Start a new conversation and type `$hve-rpi-` to find individual phases such as `$hve-rpi-research`. Restart the client if it still shows a cached list. The adapter does not grant trust or change sandbox, approval or model settings.

## Run a first RPI task

In a disposable project with a module that produces tabular data and a test for it, explicitly select the workflow:

```text
$hve-rpi Research and plan how to add a CSV export. Stop before implementation.
```

Check `.copilot-tracking/research/` and `.copilot-tracking/plans/` in the project. The plan should name the actual data source, account for its fields and propose a test. Confirm that only workflow records changed since installation. The checkpoint under `.copilot-tracking/rpi-sessions/` should show `active_phase: Plan` and `session_status: stopped`.

To continue later, open the same target in a fresh Codex thread. Select `$hve-rpi`, identify the saved task and explicitly authorize implementation and review when you're ready. Keep the checkpoint and its referenced files together. A stop before implementation requires explicit approval to advance.

For a single phase, use `$hve-rpi phase=research` or its explicit shortcut `$hve-rpi-research`. Both use the same installed RPI skill. A fresh single-phase request stops at its handoff without starting a full session.

* `$hve-rpi-plan`, `$hve-rpi-implement`, `$hve-rpi-review`, `$hve-rpi-refine` and `$hve-rpi-walkthrough` select the phase named in the shortcut.
* `$hve-rpi-challenger` selects `phase=challenge`. `$hve-rpi-plan-critique` selects `phase=critique`.

Use `$hve-rpi` for a full workflow or to resume a checkpoint. The unified skill replaces the separate RPI agent. Roles marked `user-invocable: false` are available for delegation only.

## Inspect compatibility

| HVE feature                  | Codex behavior                                                                                                                                                        |
|------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Skills and resources         | Project entries under `.agents/skills/` or profile entries under `skills/` load preserved packages under `.hve-codex/content/` in the same installation.              |
| Agents and preloads          | Project roles under `.codex/agents/` and profile roles under `agents/` include declared skill preloads. Copilot tool lists and model names do not configure Codex.    |
| Scoped instructions          | Project instructions or a selected global HVE entry ask the agent to read rules for the current paths. Selection is deterministic. Codex does not enforce compliance. |
| Canvas and external services | No Copilot canvas. Use the workflow's text fallback. Arrange MCP, authentication, browser or language runtimes separately for workflows that need them.               |

From the source checkout, `npm run --silent codex:catalog -- --json` prints the project inventory. Add `--global` for profile paths. From your active project, inspect installed names and file-specific rules without contacting a service:

```bash
HVE_ROOT="${CODEX_HOME:-$HOME/.codex}"  # Use HVE_ROOT=. for a project install
node "$HVE_ROOT/.hve-codex/runtime/rules.mjs" --name rpi-research
node "$HVE_ROOT/.hve-codex/runtime/rules.mjs" --path docs/intro.md
```

Use `npm run test:codex` in the source checkout for deterministic regression tests. Run `npm run codex:smoke -- --codex /absolute/path/to/codex` separately for the native protocol check. Append `--global` to test profile discovery. Both checks use a disposable home and project. A local provider fixture can demonstrate which instructions enter a request; it cannot judge model reasoning or certify a customer deployment. Test the intended client version and a representative task before rollout.

On macOS, Codex CLI `0.180.0-alpha.5.1` discovered the manifest skills and RPI shortcuts in both modes. The checks verified the selected planning shortcut, routing instructions and the delegated Privacy Control Assessor with its declared preload. This test does not establish a minimum version or cross-platform compatibility.

For a real-model pilot, open the disposable target with your team's approved, authenticated Codex client and enter the RPI prompt above. Check that the generated plan addresses the CSV export, references the target project and stops before changing source. This step uses your model allowance; the automated smoke test does not. No credentials or external MCP services are set up by the adapter.

## Update or remove

Preview and repeat `codex:install` with the same scope from a reviewed source revision to update. An update removes previously managed entries that no longer appear in the catalog. Start a new conversation after updating. To remove the global installation:

```bash
npm run codex:uninstall -- --global --dry-run
npm run codex:uninstall -- --global
```

To remove a project installation:

```bash
npm run codex:uninstall -- --target "$TARGET" --dry-run
npm run codex:uninstall -- --target "$TARGET"
```

The adapter preserves user text outside its managed block. For a collision or changed owned file, preserve your edits separately and resolve the reported conflict before retrying. Installation also stops if the effective root instructions would exceed 32 KiB.

If an interrupted operation left `.hve-codex-install.lock` in the target, check its process ID and confirm no installer is active. If you can't confirm that, leave the lock in place. Otherwise remove only the stale lock, inspect the target with `codex:doctor` and review any partial changes before retrying the preview. Do not delete the ownership record to force an update.

Copilot assisted with this experimental adapter guide. Maintainer review of the guide is pending. The upstream HVE Core workflows carry the following project credit:

> 🤖 Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.
