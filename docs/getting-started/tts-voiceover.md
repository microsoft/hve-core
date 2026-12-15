---
title: TTS Voice-Over Skill
description: Generate per-slide WAV voice-over files from YAML speaker notes using Azure AI Speech neural voices
sidebar_position: 9
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - tts
  - voice-over
  - azure speech
  - ssml
  - narration
estimated_reading_time: 5
---

The voice-over workflow in `/presentation-media-production mode=voiceover` generates per-slide WAV voice-over files from YAML speaker notes using Azure AI Speech neural voices with SSML pronunciation control for technical acronyms.

## Overview

This workflow reads `content.yaml` files, extracts `speaker_notes`, applies SSML acronym aliases, and produces one WAV per slide. Use `/presentation-media-production mode=video` or `/presentation-media-production mode=demo-material` to assemble narration with visuals or run the HTML, frame, MP4, and caption workflow. Presentation-file embedding is retired.

## Prerequisites

| Requirement           | Details                                                                                                        |
|:----------------------|:---------------------------------------------------------------------------------------------------------------|
| Azure Speech resource | See [Azure AI Speech pricing](https://azure.microsoft.com/pricing/details/speech/) for the free-tier allowance |
| Python 3.11+          | With [uv](https://docs.astral.sh/uv/) for environment management                                               |
| Authentication        | Microsoft Entra ID (`SPEECH_RESOURCE_ID`, recommended) or a resource key (`SPEECH_KEY`)                        |
| Region                | `SPEECH_REGION`, required, with no default                                                                     |

## Setup

### Install Dependencies

```bash
cd plugins/planning/skills/presentation-media-production/scripts/voiceover
uv sync --locked
```

### Configure Authentication

Microsoft Entra ID authentication is recommended because it avoids storing a long-lived key. It requires a custom domain on the Speech resource and the `Cognitive Services Speech User` role for your identity. The script signs in through `DefaultAzureCredential`, so an `az login` session works:

```bash
export SPEECH_RESOURCE_ID="/subscriptions/.../Microsoft.CognitiveServices/accounts/your-resource"
export SPEECH_REGION="eastus"
```

Key-based authentication:

```bash
export SPEECH_KEY="your-speech-key"
export SPEECH_REGION="eastus"
```

When both are set, the script uses the key and logs a warning.

### Data Handling and Disclosure

Speaker notes are sent to Azure AI Speech in the region you set. For prebuilt neural voices, Microsoft states that neither the input text nor the output audio is stored in Microsoft logs. See [Data, privacy, and security for text to speech](https://learn.microsoft.com/azure/foundry/responsible-ai/speech-service/text-to-speech/data-privacy-security). Choose an approved region and leave regulated or confidential content out of narration.

The narration is a synthetic voice. Tell listeners so, following the [disclosure design guidelines for synthetic voices](https://learn.microsoft.com/azure/foundry/responsible-ai/speech-service/text-to-speech/concepts-disclosure-guidelines).

## Usage

### 1. Verify SSML Templates (Dry Run)

Preview the SSML that will be sent to Azure without generating audio:

```bash
uv run --locked scripts/generate_voiceover.py --dry-run --content-dir path/to/content
```

### 2. Generate Voice-Over WAV Files

```bash
uv run --locked scripts/generate_voiceover.py --content-dir path/to/content --output-dir voice-over
```

### 3. Assemble Narration with Visuals

Hand the WAVs and matching frames or clips to `/presentation-media-production mode=video`. For leveled training,
use `/presentation-media-production mode=demo-material`, which renders HTML through HVE Slides, exports matching
frames, and retains captions and a transcript. Standalone HTML and narrated MP4
are separate deliverables. The HTML deck does not embed audio or video.

## Cross-Platform Wrappers

Bash and PowerShell wrappers manage the Python virtual environment automatically.

### Bash

```bash
bash scripts/generate-voiceover.sh --dry-run --content-dir content
```

### PowerShell

```powershell
./scripts/Invoke-GenerateVoiceover.ps1 -DryRun -ContentDir content
```

Both wrappers accept `--skip-venv-setup` / `-SkipVenvSetup` to skip `uv sync --locked` when the environment is already initialized.

## Acronym Lexicon

The skill ships with built-in SSML aliases for common technical acronyms (OWASP, SBOM, SLSA, CI/CD, and others). To customize pronunciation, create an `acronyms.yaml` file:

```yaml
acronyms:
  HVE-Core: "H V E Core"
  OWASP: "Oh wasp"
  SBOM: "S Bomb"
```

Lexicon resolution order:

1. `--lexicon` argument
2. `acronyms.yaml` in the content directory
3. Built-in defaults

## Content Directory Structure

The skill expects this slide content directory structure:

```text
content/
├── slide-001/
│   └── content.yaml    # Must include speaker_notes: field
├── slide-002/
│   └── content.yaml
└── ...
```

## Troubleshooting

| Issue                                      | Solution                                                                  |
|:-------------------------------------------|:--------------------------------------------------------------------------|
| `Set SPEECH_KEY ... or SPEECH_RESOURCE_ID` | Export authentication environment variables                               |
| 401 with Entra ID auth                     | Verify custom domain and `Cognitive Services Speech User` role assignment |
| Empty WAV files                            | Verify `speaker_notes:` is present and non-empty in `content.yaml`        |
| Mispronounced acronyms                     | Add entries to `acronyms.yaml` with phonetic aliases                      |

## Related Resources

* [SKILL.md](https://github.com/microsoft/hve-core/blob/main/plugins/planning/skills/presentation-media-production/SKILL.md): Full skill reference with parameters and SSML template details
* [Contributing Skills](../contributing/skills): Guidelines for contributing skills to HVE Core

---

🤖 Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.
