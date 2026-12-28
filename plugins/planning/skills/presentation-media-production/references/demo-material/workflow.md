---
title: Levelled Demo Material Orchestration Workflow
description: L100-L400 autonomy tiers, source-set resolution, deck/capture/narration/animation/assembly pipeline, and manifest completion gates
---

# Levelled Demo Material Orchestration (`mode=demo-material`)

Coordinate production of an evidence-backed HTML slide deck and accessible MP4 (narrated or silent) for each requested depth level (`L100`, `L200`, `L300`, `L400`) and topic under `.copilot-tracking/demo-material/{{YYYY-MM-DD}}/{{level}}/`.

## Inputs & Defaults

* **Levels:** subset of `L100`, `L200`, `L300`, `L400`
* **`topic`:** defaults to `hve-core-general` only when its pinned sources exist in the workspace; elsewhere required (ask under `manual`/`partial`, set `Deferred` under `full`)
* **`source_roots`:** defaults to workspace `docs/` plus skill/agent folders (or repo root when none exist)
* **`autonomy`:** `full | partial | manual` (default `partial`)
* **`capture`:** `live | deck-export` (`deck-export` fixed for `L100`/`L200` — reject `live`; defaults to `live` for `L300`/`L400`, never lowered automatically)
* **`narration`:** `azure | none` (default `azure` outside CI; CI requires `none` — never substitute another speech engine)
* **`animation`:** `none | characters` (default `none`; activate `characters` only on explicit request, never inferred; read `character-animation.md` only when `characters` is active)

## Autonomy Matrix

| Mode              | Storyboard | Capture plan (L300, L400) | Delivery acceptance                      |
|-------------------|------------|---------------------------|------------------------------------------|
| Full              | Auto       | Auto                      | Auto (`auto-accepted`, never `approved`) |
| Partial (default) | Gate       | Auto                      | Gate (`approved` by human)               |
| Manual            | Gate       | Gate                      | Gate (`approved` by human)               |

* Host dependency installation is always a gate under `manual`/`partial` and never performed under `full` (defer with setup command).
* Under `full`, never invoke interactive prompts; resolve from documented defaults or set `Deferred` with the shortfall named.

## End-to-End Phases

### 1. Confirm Scope & Prerequisites

1. Resolve inputs, reject `capture: live` for `L100`/`L200`, and create `.copilot-tracking/demo-material/{{YYYY-MM-DD}}/{{level}}/` subdirectories per `output-contract.md`.
2. Check prerequisites: `uv`, Node.js 24+, pinned reveal.js `6.0.2`, Chromium in `scripts/capture`, Azure Speech credentials (`SPEECH_RESOURCE_ID` or `SPEECH_KEY` + `SPEECH_REGION`) when `narration: azure`, VS Code CLI for `capture: live`, and `bash scripts/demo-material/scripts/finalize-accessible-video.sh --check-prerequisites` (export resolved `FFMPEG_COMMAND` and `FFPROBE_COMMAND` and prepend their parent directories to `PATH`).
3. Defer with the exact missing entrypoint and rerun condition when any required prerequisite is absent.

### 2. Resolve Sources & Storyboard

1. Read `curriculum.md`. For `hve-core-general`, read pinned sources directly; for any other topic, run the `rpi` skill's research phase autonomously across `source_roots`.
2. Write `research/source-register.md` (`pinned` or `dynamic` mode per entry) and instantiate the level's acceptance criterion templates (defer if evidence is insufficient — never pad with unsourced claims).
3. Draft the storyboard and narration word budget from `curriculum.md`. Under `animation: characters`, read `character-animation.md` and include character sheet, speaker-to-voice map, and scene-to-product handoffs.
4. Gate storyboard approval under `manual`/`partial`.

### 3. Build & Validate HTML Deck

1. Copy `templates/style.yaml` to `content/global/style.yaml` and author slide YAML per `slide-content.md` and `house-style.md`.
2. Complete live captures required by image elements first (gate capture plan under `manual`).
3. Generate deck source with `uv run --project scripts/demo-material python scripts/demo-material/scripts/html_deck.py --template templates/deck ...`, install pinned reveal.js with `npm ci --ignore-scripts --no-audit --no-fund`, and render via `node scripts/slides/render-deck.mjs --deck-dir <deck-dir> --output output/hve-demo-<level>.html`.
4. Run offline browser check & 1920x1080 frame export via `scripts/demo-material/scripts/check_html_deck.py` (in the `scripts/capture` Playwright environment) and inspect slides for clipping, contrast, and readability.

### 4. Capture, Narrate, Assemble & Finalize Accessible Video

* **Silent CI / `narration: none` path:** Run `bash scripts/demo-material/scripts/render-level.sh --level <L> --level-dir <dir> --workspace <repo> --narration none --slides-skill-root <skill-root>` (supports `animation: none` only; rejects character/clip inputs).
* **Narrated (`narration: azure`) path:**
  1. Synthesize per-slide WAVs in `audio/` via `mode=voiceover` (`--collapse-newlines` for YAML block scalars; never print or store keys/tokens). For character scenes, synthesize per speaker using `--slide` and measure each WAV with `ffprobe` before recording animation clips via `mode=capture`.
  2. Create `output/segments.yml` with `crossfade` (`0.5`s, `fade_in: true`, `fade_out: true`) and assemble `output/hve-demo-<level>.raw.mp4` via `mode=video`.
  3. Run `bash scripts/demo-material/scripts/finalize-accessible-video.sh --level <L> --level-dir <dir>` to burn open captions, retain English selectable subtitles, and write WebVTT + accessible transcript (never mark raw MP4 complete before finalization succeeds).
* Generate a GIF via `mode=gif` ONLY if explicitly requested.

### 5. Verify & Finalize Manifest

1. Evaluate all instantiated criteria in `output/manifest.yml` (`T-04` through `T-10`, plus `T-11` for silent runs) with measured duration, word count, contract range, source register, and hashes.
2. Under `manual`/`partial`, set `Deferred` while `approvals.delivery: pending` and mark `Complete` only after human approval (`approvals.delivery: approved`). Under `full`, mark `Complete` only when every criterion and validation passes (`approvals.delivery: auto-accepted`).
3. Never publish or distribute outputs; return the status summary table and next approval or remediation action.
