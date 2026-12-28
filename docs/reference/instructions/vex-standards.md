# Vex Standards

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                               |
|-------------|-------------------------------------------------------------------------------------|
| Kind        | instruction                                                                         |
| Source      | `plugins/trust-and-safety/instructions/vex-standards.instructions.md`               |
| Invocation  | Applied automatically to `**/security/vex/**, **/.copilot-tracking/security/vex/**` |
| Interactive | No                                                                                  |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Guardrail pointer for OpenVEX document edits under security/vex/ directing agents to the supply-chain skill's canonical VEX standards and fail-closed status logic.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Apply these standards whenever files under `security/vex/` or its tracking root
create, change, or review OpenVEX statements. Follow the canonical
[`supply-chain`](../skills/supply-chain) (`mode=vex`) logic, source licensing,
and human author-of-record contract. Statement changes must also refresh
rolling-document metadata and provenance.

## Example usage

When updating a vulnerability statement under `security/vex/` after CVE reachability triage:

```text
Update security/vex/hve-core.openvex.json with the verified status for CVE-2025-12345.
```

With `vex-standards.instructions.md` applied automatically, Copilot follows the fail-closed `under_investigation` guardrail and refreshes rolling-document metadata rather than asserting `not_affected` without verified reachability evidence.
