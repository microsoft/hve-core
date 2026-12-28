# Trust and Safety: Security, Supply Chain, Privacy, RAI, and Accessibility

The `hve-trust-and-safety` plugin delivers planning, review, and governance workflows across application security, software supply chain security, privacy, Responsible AI, and accessibility. High-sensitivity evaluations delegate to read-only guard-isolated subagents, and the plugin ships an automatic VEX guardrail instruction scoped to `security/vex/`.

## Install

Register `microsoft/hve-core` (on `main` for the current flat catalog, or inspect a `#ref` catalog before installing focused plugins by name), then install `hve-trust-and-safety`:

```bash
copilot plugin marketplace add microsoft/hve-core
copilot plugin install hve-trust-and-safety@hve-core
```

In GitHub Copilot App (**Customize**) or VS Code (**Chat: Open Customizations**), add `microsoft/hve-core` and choose `hve-trust-and-safety`. See [Copilot Plugin](../getting-started/methods/cli-plugins) for branch and tag refs in Copilot CLI and source switching.

Do not combine `hve-trust-and-safety` with [All (`hve-core`)](hve-core), because All already includes every component in `hve-trust-and-safety`.

## Compose with Other Focused Plugins

Pair `hve-trust-and-safety` with [`hve-base`](hve-base) when you want `/rpi` workflows and opt-in non-functional `/code-review` vectors, or with [`hve-planning`](hve-planning) to seed security, privacy, Responsible AI, and accessibility plans from PRDs and BRDs. Opt-in [`hve-experimentation`](hve-experimentation) can accompany either focused setups or All. No companion install is required.

## Included Components

| Kind                | Entries                                                                                                                                                                                                                                          |
|---------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Skills              | [Security](../reference/skills/security), [Supply Chain](../reference/skills/supply-chain), [Privacy](../reference/skills/privacy), [Responsible AI](../reference/skills/responsible-ai), and [Accessibility](../reference/skills/accessibility) |
| Instructions        | `vex-standards`                                                                                                                                                                                                                                  |
| Delegated subagents | `cve-reachability-assessor`, `privacy-control-assessor`, `rai-governance-assessor`, `security-assessor`, and `security-verifier`                                                                                                                 |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
