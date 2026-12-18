---
title: Video-to-GIF Conversion
description: Convert videos to palette-optimized GIFs with automatic HDR tonemapping via FFmpeg two-pass scripts
---

# Video-to-GIF Conversion (`mode=gif`)

Convert local video files into palette-optimized GIF animations via FFmpeg two-pass (`palettegen` + `paletteuse`) conversion with automatic HDR detection (`BT.2020` / `SMPTE 2084`) and tonemapping.

## Prerequisites

`ffmpeg` (4.0+, with `libzimg`/`zscale` for HDR tonemapping) and `ffprobe` on `PATH`.

## Commands

```bash
scripts/gif/convert.sh --input video.mp4 --output demo.gif --fps 10 --width 1280 --dither sierra2_4a
```

```powershell
scripts/gif/convert.ps1 -InputPath video.mp4 -OutputPath demo.gif -Fps 10 -Width 1280 -Dither sierra2_4a
```

See `examples/gif/README.md` for additional examples (thumbnails, time slicing, batch conversion). After successful conversion, include the absolute output path `/absolute/path/to/filename.gif` in the response.

## Parameters

| Parameter    | Bash (`convert.sh`)          | PowerShell (`convert.ps1`) | Default      | Allowed / Notes                                                          |
|--------------|------------------------------|----------------------------|--------------|--------------------------------------------------------------------------|
| Input file   | `--input` (or positional)    | `-InputPath`               | (required)   | Searches CWD → workspace → Movies/Videos → Downloads → Desktop when bare |
| Output file  | `--output`                   | `-OutputPath`              | `input.gif`  | Must resolve to a path distinct from input                               |
| Frame rate   | `--fps`                      | `-Fps`                     | `10`         | `5` icons, `10` general, `15` UI demos, `24` smooth                      |
| Width        | `--width`                    | `-Width`                   | `1280`       | Aspect ratio preserved (`320`, `640`, `800`, `1280`)                     |
| Dithering    | `--dither`                   | `-Dither`                  | `sierra2_4a` | `sierra2_4a`, `floyd_steinberg`, `bayer`, `none`                         |
| Tonemapping  | `--tonemap`                  | `-Tonemap`                 | `hable`      | `hable`, `reinhard`, `mobius`, `bt2390` (HDR auto)                       |
| Skip palette | `--skip-palette`             | `-SkipPalette`             | `false`      | Faster single-pass fallback                                              |
| Start / Dur  | `--start` / `--duration`     | `-Start` / `-Duration`     | `0` / full   | Seconds                                                                  |
| Loop count   | `--loop`                     | `-Loop`                    | `0`          | `0` infinite, `1` once, `N` times                                        |
| Timeout      | `VIDEO_TO_GIF_TIMEOUT` (env) | `-TimeoutSeconds`          | `600`        | Per `ffprobe`/`ffmpeg` invocation timeout (seconds)                      |

## Safety Behavior

* All FFmpeg/ffprobe invocations pass discrete argument arrays (no shell string interpolation), validate numeric bounds, allow-list dither/tonemap names, use a private `0700` temporary palette directory cleaned up on exit/error/timeout, and refuse overwriting the source file when input and output resolve identically.
