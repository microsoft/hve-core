---
title: Demo Video Assembly
description: Assemble ordered frames or video clips with narration WAVs and synchronized crossfade transitions into an MP4 via FFmpeg
---

# Demo Video Assembly (`mode=video`)

Assemble ordered visual segments (still PNG/JPEG frames or motion MP4/WebM clips) and matching narration WAV files into one normalized MP4 with optional synchronized audio/video crossfades via FFmpeg.

## Prerequisites

`ffmpeg` and `ffprobe` on `PATH` (or resolved via `FFMPEG_COMMAND` / `FFPROBE_COMMAND`), plus Python 3.12+ with `uv` (`scripts/video/pyproject.toml`, `uv.lock`).

## Manifest Schema (`segments.yml`)

All paths resolve relative to the manifest file (see `examples/video/segments.yml`):

```yaml
output: ./output/demo.mp4   # optional; overridden by --output / -OutputPath
resolution: 1280x720        # optional; default 1280x720
fps: 24                     # optional; default 24
transition:                 # optional; omit or set 'none' for hard cuts
  type: crossfade           # crossfade | fade
  duration: 0.5             # seconds per opening/scene/audio/closing fade
  fade_in: true
  fade_out: true
segments:
  - type: frame
    visual: ./frames/intro.png
    narration: ./audio/intro.wav
    duration: 4.5           # optional override; otherwise probed from WAV
  - type: clip
    clip: ./clips/interaction.webm
    narration: ./audio/interaction.wav
```

* `narration_wav` is accepted as an alias for `narration`.
* When transitions are enabled, the assembler automatically adds silent audio handles and held endpoint pictures so crossfades overlap handles rather than spoken words (do not pre-pad WAVs). Every segment must exceed twice the transition duration.
* Atomic output safety: renders to a staged temporary file beside the destination and moves it into place only after FFmpeg succeeds, cleaning up temporary segment files on success, error, timeout, or interrupt.

## Commands

```bash
uv run --project scripts/video python scripts/video/scripts/assemble_video.py \
  --manifest segments.yml --output ./output/demo.mp4 --resolution 1920x1080 --fps 24 --timeout 600
```

Wrappers:
* Bash: `scripts/video/scripts/assemble-video.sh --manifest examples/video/segments.yml --output ./output/demo.mp4`
* PowerShell: `scripts/video/scripts/Invoke-AssembleVideo.ps1 -ManifestPath examples/video/segments.yml -OutputPath ./output/demo.mp4`

## Parameters

| Flag (CLI / Bash) | PowerShell        | Default    | Description                                                |
|-------------------|-------------------|------------|------------------------------------------------------------|
| `--manifest`      | `-ManifestPath`   | (required) | YAML segments manifest                                     |
| `--output`        | `-OutputPath`     | manifest   | Destination MP4 path                                       |
| `--fps`           | `-Fps`            | `24`       | Output frame rate                                          |
| `--resolution`    | `-Resolution`     | `1280x720` | `WIDTHxHEIGHT` output dimensions                           |
| `--timeout`       | `-TimeoutSeconds` | `600`      | Wall-clock limit (`1..86400`s) per `ffprobe`/`ffmpeg` call |
