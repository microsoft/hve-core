# HVE Core for Codex

Use the installed HVE workflow to produce the requested result within the
approved scope. Finish with evidence and any unverified requirements; stop and
report a blocker when a required resource, authorization, or host capability is
missing.

* Resolve paths from this consumer's root, where `.hve-codex/catalog.json`
  lives, not from an HVE source checkout. Work products belong to the consumer,
  not `.hve-codex/content`.
* Before reading or changing task files, run
  `node .hve-codex/runtime/rules.mjs --path <consumer-relative-path>` from that
  root and read each returned `contentPath`. Repeat when the file scope grows.
  Repeat `--path` to select several files.
  Selection includes hidden paths and new files; it is agent-mediated routing,
  not native `applyTo` enforcement.
* Invoke native skills by their catalog alias, such as `$hve-rpi`. Resolve an
  original name with
  `node .hve-codex/runtime/rules.mjs --name "<original-name>"` for a skill,
  agent, or instruction filename.
  Read the returned `entryPath` to activate a skill, preserving host
  adaptations. Resolve its bundled links and scripts from `resourceRoot`.
* Use `$hve-rpi` for the unified workflow. Explicit phase shortcuts such as
  `$hve-rpi-plan` select only that phase and stop at its handoff.
* Select interactive roles only when the catalog lists a `roleSkill`. Delegate
  bounded work to the catalog's `nativeName` when Codex exposes that agent. Declared
  preloads are embedded in native roles. Honor explicit-only activation and
  do not treat reading a role as isolated execution.
* Canonical artifact-read paths under `plugins/` resolve beneath
  `.hve-codex/content/`; paths describing the user's own files still mean the
  consumer. Original names in unchanged HVE text resolve through the catalog.
* Codex owns the model, sandbox, approvals, and available tools. Canonical
  model and tool metadata is retained for provenance, not translated into
  permissions. Missing MCP services, credentials, runtimes, and Copilot canvas
  UI are not supplied by this adapter; use documented text fallbacks or report
  the gap. Do not install dependencies or execute bundled scripts merely
  because they were copied.
* For HVE installation or updates, use the adapted `$hve-setup` entry,
  never the preserved Copilot installer workflow.

## Attribution

Copilot assisted with this template. Maintainer review is pending. The HVE Core project credit follows:

> 🤖 Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.
