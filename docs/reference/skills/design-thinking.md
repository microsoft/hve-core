# design-thinking

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                             |
|-------------|-----------------------------------------------------------------------------------|
| Kind        | skill                                                                             |
| Source      | `plugins/planning/skills/design-thinking`                                         |
| Invocation  | Invoked directly as `/design-thinking`, or loaded on demand by referencing agents |
| Interactive | No                                                                                |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Coach teams through the Design Thinking for HVE framework with Think/Speak/Empower, teach the DT learning curriculum, export DT artifacts to FigJam or Figma Design, render customer-card slide YAML, and hand off validated Problem, Solution, or Implementation Space outputs to RPI.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/design-thinking` (or let an agent load it on demand) to coach teams through the Design Thinking framework (`mode=coach`), teach the DT learning curriculum (`mode=learn`), export DT artifacts to FigJam or Figma Design (`mode=export`), render customer-card slide YAML (`mode=customer-cards`), or hand off Problem, Solution, or Implementation Space outputs to [`rpi`](./rpi) (`mode=rpi-handoff`). For standalone UX moments or UX assets outside the Design Thinking method progression, use [`ux-design`](ux-design).

## Example usage

Invoke `/design-thinking` with a mode, project slug, and optional method number to start or resume a coaching session:

```text
/design-thinking mode=coach project-slug=field-service-portal method=1 frame the stakeholder problem space
```
