---
title: Azure AI Speech TTS Voice-Over
description: Per-slide WAV narration synthesis from YAML speaker notes using Azure AI Speech neural voices with SSML pronunciation control
---

# Azure AI Speech TTS Voice-Over (`mode=voiceover`)

Synthesize per-slide WAV voice-over files from `slide-NNN/content.yaml` `speaker_notes` using Azure AI Speech neural voices and SSML `<sub alias>` pronunciation control.

**Confirmation & privacy gate:** Obtain explicit user confirmation before invoking paid Azure AI Speech synthesis (`--dry-run` is local-only and free). Speaker notes leave the workstation to the configured `SPEECH_REGION` — verify an approved region, exclude confidential or regulated content, and disclose wherever published that the narration is AI-generated.

## Prerequisites & Authentication

* **Python 3.11+** with `uv` (`scripts/voiceover/pyproject.toml`, `uv.lock`).
* **`SPEECH_REGION`** (required for synthesis; no default; check Azure Speech regions for HD voices like `en-US-Andrew:DragonHDLatestNeural` or `en-US-Jenny:DragonHDLatestNeural`).
* **Authentication (never log or persist secrets):**
  * **Recommended — Microsoft Entra ID:** `export SPEECH_RESOURCE_ID="/subscriptions/.../Microsoft.CognitiveServices/accounts/<name>"` (requires custom domain + `Cognitive Services Speech User` role; resolved via `DefaultAzureCredential`).
  * **Key-based:** `export SPEECH_KEY="<key>"` (takes precedence with a warning if both are set; unset `SPEECH_KEY` to use Entra ID).

## Commands

Install locked dependencies once from the `scripts/voiceover` project when needed:

```bash
uv sync --locked --project "<skill-root>/scripts/voiceover"
```

Dry-run SSML inspection (no Azure call or credentials required):

```bash
uv run --locked --project "<skill-root>/scripts/voiceover" \
  python "<skill-root>/scripts/voiceover/scripts/generate_voiceover.py" \
  --dry-run --content-dir path/to/content
```

Synthesize WAV files (always pass `--collapse-newlines` when speaker notes use YAML block scalars `|`, avoiding choppy spoken pauses on line wraps):

```bash
uv run --locked --project "<skill-root>/scripts/voiceover" \
  python "<skill-root>/scripts/voiceover/scripts/generate_voiceover.py" \
  --content-dir path/to/content \
  --output-dir voice-over \
  --voice "en-US-Andrew:DragonHDLatestNeural" \
  --rate "+10%" \
  --collapse-newlines
```

Wrappers are also available at `scripts/voiceover/scripts/generate-voiceover.sh` and `scripts/voiceover/scripts/Invoke-GenerateVoiceover.ps1`.

## Parameters

| Parameter             | Default                             | Description                                                                     |
|-----------------------|-------------------------------------|---------------------------------------------------------------------------------|
| `--dry-run`           | `false`                             | Print SSML without calling Azure or writing audio                               |
| `--voice`             | `en-US-Andrew:DragonHDLatestNeural` | Azure AI Speech neural voice name                                               |
| `--rate`              | `+10%`                              | SSML prosody rate                                                               |
| `--content-dir`       | `content`                           | Directory containing `slide-NNN/content.yaml` with `speaker_notes:`             |
| `--output-dir`        | `voice-over`                        | Destination directory for `slide-NNN.wav` outputs                               |
| `--slide`             | all slides                          | Repeatable slide number for selective multi-speaker synthesis                   |
| `--lexicon`           | auto-detect                         | Custom `acronyms.yaml` (`--lexicon` → `<content-dir>/acronyms.yaml` → built-in) |
| `--collapse-newlines` | `false`                             | Collapse newlines/whitespace runs into single spaces before SSML synthesis      |
| `--verbose` / `-v`    | `false`                             | Enable DEBUG logging                                                            |

## Content & Lexicon Contract

* Content layout: `content/slide-001/content.yaml` containing `speaker_notes: ...`, outputting `voice-over/slide-001.wav`.
* Acronym lexicon (`acronyms.yaml`): `acronyms: { HVE-Core: "H V E Core", OWASP: "Oh wasp", SBOM: "S Bomb", SLSA: "Salsa", CI/CD: "C I C D" }`.
* Partial WAV files are cleaned up automatically on synthesis failure.
