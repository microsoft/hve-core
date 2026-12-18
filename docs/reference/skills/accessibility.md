# accessibility

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                           |
|-------------|---------------------------------------------------------------------------------|
| Kind        | skill                                                                           |
| Source      | `plugins/trust-and-safety/skills/accessibility`                                 |
| Invocation  | Invoked directly as `/accessibility`, or loaded on demand by referencing agents |
| Interactive | No                                                                              |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Accessibility planning, WCAG 2.2 / ARIA APG / COGA / Section 508 / EN 301 549 reviews, coverage matrices, runtime probes, and design-intent verification.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Invoke `/accessibility` (or let an agent load it on demand) for phase-gated
accessibility planning (`mode=planning`), framework reviews (`mode=review`),
coverage matrices (`mode=coverage`), runtime probes (`mode=probe`), and
design-intent verification (`mode=verify-intent`). Choose `mode=planning` to
define scope and evidence. Choose `mode=probe` or `mode=coverage` only when
authorized targets and separate runtime prerequisites are ready.

A static scan cannot settle keyboard behavior, announcement correctness, reflow,
or every semantic issue. The skill distinguishes methods that decide a criterion
from those that only inform it. Harness completion and AT-stack calibration are
not conformance verdicts.

## Example usage

Invoke `/accessibility mode=planning` for a sample checkout dialog and supply
its states, keyboard expectations, intended announcements, and target framework
and level:

```text
/accessibility mode=planning scope=checkout-dialog map WCAG 2.2 AA criteria, keyboard flows, and manual AT verification needs before running probes
```

Expect mappings for the relevant surface and state pairs, suitable verification
methods, and manual assistive-technology work where automation cannot decide.

After separately authorizing a local test target and prerequisites, a
`mode=coverage` workflow can collect probe results and render a matrix, EARL
output, and manual test plans. Each claimed result requires an adequate method
and evidence, and inconclusive observations remain `cantTell` rather than
passes. An authored design-intent record stays read-only during verification,
and missing checks stay visible.

Remote scanning needs explicit host authorization, which constrains only the
initial target rather than every browser-derived request. Do not scan
confidential pages or unapproved networks, reproduce restricted standards text,
or substitute automation for qualified human review.
