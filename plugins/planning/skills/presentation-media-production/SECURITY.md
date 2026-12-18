<!-- markdownlint-disable-file -->
# Presentation Media Production Skill Security Model

This document records the unified STRIDE threat model for the `presentation-media-production` skill across all shipped runtime files: Node.js slide tooling (`scripts/slides/{render-deck,create-deck,build-decks}.mjs` and `templates/deck/{build,bundle}.mjs`), demo-material orchestration (`scripts/demo-material/scripts/{artifact_lookup.py,html_deck.py,render_checks.py,check_html_deck.py,render-level.sh,finalize-accessible-video.sh}`), Playwright capture and animation recording (`scripts/capture/scripts/{capture_vscode.py,record_browser_video.py}`), Azure AI Speech voice-over synthesis (`scripts/voiceover/scripts/{generate_voiceover.py,generate-voiceover.sh,Invoke-GenerateVoiceover.ps1}`), FFmpeg video assembly (`scripts/video/scripts/{assemble_video.py,assemble-video.sh,Invoke-AssembleVideo.ps1}`), and FFmpeg GIF conversion (`scripts/gif/{convert.sh,convert.ps1}`). The model is organized by trust bucket: HTML slide rendering, authoring, and workspace builds (B1), demo-material generation and GitHub API/site recovery (B2), Playwright capture, offline browser checks, and VS Code `serve-web` (B3), Azure AI Speech synthesis and credentials (B4), local FFmpeg video assembly, accessible finalization, and GIF conversion (B5), and CLI caller process, environment, and filesystem boundaries (B6). Each bucket covers every STRIDE category with actual in-code mitigations and residual risks.

> **See also: repo-wide STRIDE model.** This skill participates in the repository-wide threat model at [`docs/security/security-model.md`](../../../../docs/security/security-model.md) and is registered in its [Skill Security Models](../../../../docs/security/security-model.md#skill-security-models) section.

## Executive Summary

`presentation-media-production` combines local static HTML bundling, headless browser capture and verification, optional cloud TTS synthesis, GitHub artifact recovery, and local FFmpeg media encoding. Its highest-risk runtime behaviors are: (1) speaker-notes content egress to the configured Azure AI Speech region under `narration: azure` without an automated data-classification gate, (2) dynamic import of workspace-authored Node.js bundlers in `build-decks.mjs` (restricted strictly to trusted workspaces; imported content uses `render-deck.mjs` instead), (3) `GITHUB_API_URL` scheme/redirect handling during artifact lookup, (4) untrusted media bitstream decoding inside FFmpeg and browser rendering inside Chromium, and (5) execution of authored JavaScript when a recipient opens standalone HTML. In-code controls include `npm ci --ignore-scripts --no-audit --no-fund` for render-only dependency restoration, pinned reveal.js `6.0.2` patch verification, `yaml.safe_load`, XML/HTML escaping and transcript CSP, sandboxed offline Chromium with intercepted synthetic origins, discrete argument-array subprocess invocation with wall-clock timeouts, private `0700` temp directories, and staged atomic output replacement.

### Security Posture Overview

| Dimension          | Value                                                                                                                                                                                                                                                        |
|--------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Runtime surface    | Node.js 24+ CLI, Python 3.11+ CLIs, Bash/PowerShell wrappers, Playwright Chromium, VS Code `serve-web`, Azure Speech SDK, GitHub REST API, FFmpeg                                                                                                            |
| Trust buckets      | B1 Slides, B2 Demo Material & GitHub API, B3 Playwright & VS Code Capture, B4 Azure Speech TTS, B5 FFmpeg Video & GIF, B6 Caller & Filesystem                                                                                                                |
| Credentials        | `GITHUB_TOKEN` (env bearer), `SPEECH_KEY` or `SPEECH_RESOURCE_ID` (`DefaultAzureCredential`) + `SPEECH_REGION`, never persisted to disk                                                                                                                      |
| Network egress     | Azure Speech endpoint (`SPEECH_REGION`), `api.github.com` / `GITHUB_API_URL`, GitHub Pages, npm/PyPI registries during authorized dependency sync                                                                                                            |
| Local listeners    | Ephemeral loopback VS Code `serve-web` (`127.0.0.1` / `localhost`) during `capture_vscode.py` only, with no persistent listener                                                                                                                              |
| Open residual gaps | Highest residual severity: `EoP-High` (unsandboxed dynamic import of workspace-authored bundlers in `build-decks.mjs`), plus Medium gaps across InfoDisc, EoP, SupplyChain, Tampering, and DoS. See [Enterprise Readiness Gaps](#enterprise-readiness-gaps). |

## Contents

* [System Description](#system-description)
* [Trust Boundaries](#trust-boundaries)
* [Assets](#assets)
* [Adversaries](#adversaries)
* [Bucket B1: HTML Slide Rendering, Authoring, and Trusted Workspace Builds](#bucket-b1-html-slide-rendering-authoring-and-trusted-workspace-builds)
* [Bucket B2: Demo Material Source Generation and GitHub API / Site Recovery](#bucket-b2-demo-material-source-generation-and-github-api--site-recovery)
* [Bucket B3: Playwright Capture, Offline Browser Verification, and VS Code Serve-Web](#bucket-b3-playwright-capture-offline-browser-verification-and-vs-code-serve-web)
* [Bucket B4: Azure AI Speech TTS Synthesis and Credential Handling](#bucket-b4-azure-ai-speech-tts-synthesis-and-credential-handling)
* [Bucket B5: Local FFmpeg Video Assembly, Accessible Finalization, and GIF Conversion](#bucket-b5-local-ffmpeg-video-assembly-accessible-finalization-and-gif-conversion)
* [Bucket B6: CLI Caller Process, Environment, and Local Filesystem](#bucket-b6-cli-caller-process-environment-and-local-filesystem)
* [Enterprise Readiness Gaps](#enterprise-readiness-gaps)
* [References](#references)

## System Description

### Components

1. **Slides CLI & canonical template (`scripts/slides/{render-deck,create-deck,build-decks}.mjs`, `templates/deck/{build,bundle}.mjs`)** — create-only deck scaffolder, render-only standalone HTML bundler (imports only packaged canonical modules, enforces reveal.js `6.0.2` and patch anchors, rejects external resource markup), and trusted-workspace multi-deck builder.
2. **Demo-material orchestration (`scripts/demo-material/scripts/{artifact_lookup.py,html_deck.py,render_checks.py,check_html_deck.py,render-level.sh,finalize-accessible-video.sh}`)** — GitHub REST API artifact lookup and HTTPS Pages bundle recovery, YAML-to-HTML deck adapter with CSS data-URL embedding and read-only `git` metadata queries, offline Chromium verification and 1920x1080 frame export, WebVTT/transcript generation with CSP, and accessible MP4 caption finalization.
3. **Playwright capture & animation recording (`scripts/capture/scripts/{capture_vscode.py,record_browser_video.py}`)** — headless VS Code `serve-web` lifecycle manager and Monaco editor screenshotter, plus offline virtual-time 24 fps VP9 WebM animation recorder confined to `--asset-root`.
4. **Azure AI Speech voice-over (`scripts/voiceover/scripts/{generate_voiceover.py,generate-voiceover.sh,Invoke-GenerateVoiceover.ps1}`)** — parses `content.yaml` speaker notes and acronym lexicons with `yaml.safe_load`, escapes dynamic SSML fields, authenticates via `DefaultAzureCredential` or `SPEECH_KEY`, and writes per-slide WAV files.
5. **FFmpeg video assembly (`scripts/video/scripts/{assemble_video.py,assemble-video.sh,Invoke-AssembleVideo.ps1}`)** — validates `segments.yml` manifests, probes durations via `ffprobe`, renders normalized clips and synchronized crossfades with wall-clock timeouts, and stages MP4 output atomically.
6. **FFmpeg GIF conversion (`scripts/gif/{convert.sh,convert.ps1}`)** — POSIX and PowerShell twins performing HDR detection via `ffprobe` and bounded single-pass or two-pass (`palettegen`/`paletteuse`) GIF conversion using private `0700` temporary palette directories.

### Data Flow

```mermaid
flowchart TD
    subgraph INPUT["Authored & Imported Inputs (Untrusted Data)"]
        SRC["HTML / CSS / JS / JSON / Slide YAML / Lexicon / Segments Manifest"]
        MEDIA["Local Images / Video Clips / WAV Files"]
        ANIM["Self-Contained HTML Animation Scenes"]
    end
    subgraph HOST["Operator Workstation / CI Runner (Trust Zone)"]
        SLIDES["slides/{render-deck,create-deck,build-decks}.mjs"]
        DEMO["demo-material/{html_deck,render_checks,render-level,finalize}"]
        CAP["capture/{capture_vscode,record_browser_video}.py"]
        TTS["voiceover/generate_voiceover.py"]
        VID["video/assemble_video.py + gif/convert.{sh,ps1}"]
        CRED["Env Credentials: GITHUB_TOKEN, SPEECH_KEY / Entra"]
        OUT["Caller Outputs: HTML / PNG / WebM / WAV / MP4 / VTT / GIF"]
    end
    subgraph LOCALPROC["Local Subprocesses (Same Host, Separate Process)"]
        CHROMIUM["Headless Chromium (Offline Sandboxed / Loopback)"]
        VSCODE["VS Code serve-web (Loopback HTTP)"]
        FFMPEG["ffmpeg / ffprobe (Array Args + Timeout)"]
        GIT["git (Read-Only Fixed Args)"]
    end
    subgraph REMOTE["Remote Network Services"]
        AZURE["Azure AI Speech Endpoint (SPEECH_REGION)"]
        GHAPI["GitHub REST API & Pages"]
        NPM["npm / PyPI Registries (Authorized Sync Only)"]
    end
    SRC -->|"safe_load / fixed-file reads"| SLIDES
    SRC -->|"safe_load / html.escape"| DEMO
    SRC -->|"safe_load / SSML escape"| TTS
    SRC -->|"YAML validation"| VID
    MEDIA -->|"confined reads / argv"| VID
    ANIM -->|"synthetic origin (offline)"| CHROMIUM
    SLIDES -->|"staged atomic rename"| OUT
    DEMO -->|"read-only argv (30s timeout)"| GIT
    DEMO -->|"offline HTML bytes"| CHROMIUM
    DEMO -->|"HTTPS + Bearer GITHUB_TOKEN"| GHAPI
    DEMO -->|"npm ci --ignore-scripts"| NPM
    CAP -->|"loopback HTTP"| VSCODE
    CAP -->|"Playwright CDP"| CHROMIUM
    CAP -->|"24fps frames (argv)"| FFMPEG
    CRED -->|"in-memory read"| DEMO
    CRED -->|"in-memory read"| TTS
    TTS -->|"TLS SSML synthesis"| AZURE
    AZURE -->|"WAV audio (TLS)"| TTS
    TTS -->|"per-slide WAV"| OUT
    VID -->|"array args + wall-clock timeout"| FFMPEG
    FFMPEG -->|"staged MP4 / GIF / captioned MP4"| OUT
```

## Trust Boundaries

### Boundary Diagram

```text
+-------------------------------------------------------------------------+
| TRUST BOUNDARY: Operator Workstation / CI Runner                        |
|  +------------------+  +---------------------+  +--------------------+  |
|  | Slides Node CLI  |  | Demo / Capture /    |  | Video / GIF CLIs   |  |
|  | (canonical mods) |  | Voiceover Python    |  | (bash / pwsh / py) |  |
|  +--------+---------+  +----+-----------+----+  +---------+----------+  |
|           |                 |           |                 |             |
|           | fs read/stage   | env cred  | CDP / loopback  | array argv  |
+-----------|-----------------|-----------|--+--------------|-------------+
            v                 v              v              v
+-------------------+ +---------------+ +-----------+ +-------------------+
| Authored Inputs & | | Remote APIs   | | Sandboxed | | Host Binaries     |
| Caller Outputs    | | Azure Speech  | | Chromium  | | ffmpeg / ffprobe  |
| (untrusted data)  | | GitHub / npm  | | serve-web | | git / node / uv   |
+-------------------+ +---------------+ +-----------+ +-------------------+
```

### Boundary Descriptions

| Boundary                       | Assets Protected                            | Controls Enforced                                                                                                                                                       |
|--------------------------------|---------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Authored inputs to CLIs        | Host process integrity, output integrity    | `yaml.safe_load`; HTML/SSML/attribute escaping; transcript CSP; regular-file no-follow reads; no dynamic import of untrusted deck code                                  |
| CLIs to host subprocesses      | Argument integrity, availability            | Discrete array/`ArgumentList` execution (no shell interpolation); numeric/allow-list parameter validation; wall-clock timeouts; private `0700` temp dirs                |
| Browser capture & verification | Host filesystem, network egress             | Offline intercepted synthetic origin for deck checks and WebM recording; `chromium_sandbox=True`; service workers/WebSockets/popups blocked; `--asset-root` confinement |
| Workstation to remote services | Credentials, speaker notes, bundle fidelity | TLS for Azure Speech and GitHub Pages; explicit `SPEECH_REGION`; per-invocation credentials never written to disk; SHA-256 bundle verification                          |
| Delivered HTML to recipient    | Recipient browser context                   | Resource markup rejection and inert provenance; caller review and offline browser check required (bundling is not a JavaScript sanitizer)                               |

## Assets

| ID | Asset                                    | Lifetime          | Notes                                                                                                                              |
|----|------------------------------------------|-------------------|------------------------------------------------------------------------------------------------------------------------------------|
| A1 | `GITHUB_TOKEN`                           | Process lifetime  | Environment bearer token read by `artifact_lookup.py find`; never written to output or logs                                        |
| A2 | Azure Speech credentials                 | Process lifetime  | `SPEECH_KEY` or Entra token via `DefaultAzureCredential` (`SPEECH_RESOURCE_ID`) + `SPEECH_REGION`; never persisted to disk         |
| A3 | Authored content and speaker notes       | Command lifetime  | Slide HTML/CSS/JS/YAML, speaker notes, lexicons, capture plans, and segment manifests; speaker notes egress to Azure under `azure` |
| A4 | Captured screenshots, clips, and media   | Command lifetime  | Live VS Code PNGs, WebM clips, WAV files, MP4s, VTT captions, transcripts, and GIFs; may contain confidential workspace content    |
| A5 | Published bundle and artifact metadata   | Per-invocation    | GitHub Pages `index.json` and level files; GitHub Actions run/artifact IDs                                                         |
| A6 | Canonical slide template & skill install | Persistent        | `templates/deck/`, scripts, and reveal.js `6.0.2` lockfile; caller outputs are rejected inside the skill installation              |
| A7 | Host binaries & browser runtime          | Persistent (host) | `node`, `npm`, `uv`, `git`, `ffmpeg`, `ffprobe`, VS Code CLI, and Playwright Chromium resolved from operator environment           |
| A8 | Recipient browser context                | Recipient open    | Executes bundled HTML/JavaScript with recipient browser privileges                                                                 |

## Adversaries

| ID    | Adversary                                         | In-scope mitigations                                                                                                                                 |
|-------|---------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------|
| ADV-a | Malicious authored/imported content or media file | `yaml.safe_load`, HTML/SSML escaping, regular-file no-follow checks, reveal.js pin/anchors, offline sandboxed Chromium, FFmpeg timeouts (G-SUP-2)    |
| ADV-b | Spoofed or compromised remote API / site endpoint | HTTPS-only Pages URL, 60s request timeouts, Azure SDK TLS trust store; `GITHUB_API_URL` scheme/redirect gaps tracked in G-TLS-1                      |
| ADV-c | Hostile or untrusted workspace deck module        | `render-deck.mjs` never imports caller JS; `build-decks.mjs` restricted strictly to trusted workspaces (G-EOP-2)                                     |
| ADV-d | Concurrent local writer racing paths or temp dirs | Private `0700` temp dirs, exclusive staging, atomic renames, regular-file + inode/device checks; directory replacement races remain (G-TAM-1)        |
| ADV-e | Same-uid local malware or compromised PATH        | **Not defended** at skill layer; operator workstation hygiene, PATH integrity, and patched host binaries are controlling defenses (G-SUP-1, G-SUP-2) |
| ADV-f | Accidental disclosure of private workspace/notes  | Explicit confirmation gates and delivery review; no automated data-classification scanner inside media scripts (G-INF-1, G-INF-2)                    |

## Bucket B1: HTML Slide Rendering, Authoring, and Trusted Workspace Builds

Covers `scripts/slides/{render-deck,create-deck,build-decks}.mjs` and `templates/deck/{build,bundle}.mjs`.

### Spoofing

* `render-deck.mjs` requires installed reveal.js to match the source manifest pin and supported `6.0.2` with exact patch-anchor counts. Source and output paths inside the skill installation are rejected. Provenance comments record transformation metadata rather than a cryptographic author signature.

### Tampering

* Fixed source filenames are read through regular-file handles with `O_NOFOLLOW` and `dev`/`ino` identity verification. Resource markup, CSS `@import`/external URLs, and raw-text delimiters are rejected. Exclusive private staging and atomic rename prevent truncating prior output on failure. Scaffolding creates files exclusively without overwriting existing decks. Local concurrent directory-replacement races remain a residual (G-TAM-1).

### Repudiation

* Deterministic inert provenance blocks record generator identity, reveal.js version, applied patches, and passed checks; CLIs report built/checked paths and non-zero exit codes. Signed audit attestations remain caller-owned.

### Information Disclosure

* The bundler makes no network requests, reads no credentials, and does not execute source scripts. All supplied slide notes enter the shareable HTML without an automated classification gate (G-INF-2), and authored JavaScript could initiate browser requests at recipient open time.

### Denial of Service

* Source files are loaded into memory with no aggregate size cap (G-DOS-1). `build-decks.mjs` halts on the first failed deck without a timeout on imported workspace bundlers.

### Elevation of Privilege

* `render-deck.mjs` imports only its own packaged modules; render-only dependency restoration strictly documents and tests `npm ci --ignore-scripts --no-audit --no-fund` so imported lifecycle scripts never execute. Authored browser JavaScript is not sanitized and executes with recipient browser privileges when opened (G-EOP-1). `build-decks.mjs` dynamically imports workspace `bundle.mjs` modules with full Node.js privileges and must never run against untrusted content (G-EOP-2).

### Risk Rating

| Threat                                | Likelihood | Impact | Residual Risk | Status                                       |
|---------------------------------------|------------|--------|---------------|----------------------------------------------|
| Untrusted workspace module execution  | Med        | High   | High          | Trusted workspaces only (G-EOP-2)            |
| Authored JS execution in recipient    | Med        | High   | Med           | Caller review & offline validation (G-EOP-1) |
| Source/dependency substitution        | Low        | High   | Med           | Partially mitigated (G-SUP-1)                |
| Local filesystem redirection race     | Low        | High   | Med           | Operator-controlled dirs required (G-TAM-1)  |
| Private notes embedded in shared HTML | Med        | Med    | Med           | Operator review required (G-INF-2)           |

## Bucket B2: Demo Material Source Generation and GitHub API / Site Recovery

Covers `scripts/demo-material/scripts/{artifact_lookup.py,html_deck.py,render_checks.py}`.

### Spoofing

* `GITHUB_REPOSITORY` must match `owner/name` before API requests are built, and `github_blob_base` keeps only `github.com` owner/repo with a 40-hex commit (dropping URL credentials). `GITHUB_API_URL` is not scheme- or host-restricted, and `--repo-url` only checks `https://` prefix (G-TLS-1).

### Tampering

* `yaml.safe_load`, `html.escape`, JSON `<` escaping, and a strict transcript CSP (`default-src 'none'; media-src 'self'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'`) prevent markup/script injection. `html_deck.py` confines deck writes and image reads (`checked_path` rejects traversal, symlinks, reparse points) with fixed-file rollback. `render_checks.py` verifies v2 build/browser/frame SHA-256 bindings and 40-hex commit hashes before `git diff`. Workflow identifiers interpolated into API paths and unsigned published bundles remain tracked residuals (G-TAM-2, G-TAM-3).

### Repudiation

* `demo-material-build.json` and `render-result.json` record schema v2 digests, ordered slide IDs, and pass/fail evidence; API failures exit non-zero to stderr. Records provide local consistency, not cryptographic signatures.

### Information Disclosure

* `GITHUB_TOKEN` is sent only in the `Authorization` header and never logged, but urllib's default redirect handler would forward `Authorization` across cross-host redirects or `http://` downgrades (G-TLS-1). Approved-root images, captures, and transcripts can still carry confidential content without automated redaction (G-INF-2).

### Denial of Service

* GitHub HTTP requests use 60 s timeouts and `git` calls use 30 s timeouts, but API pagination count, download sizes, and embedded image/YAML memory are uncapped (G-DOS-1).

### Elevation of Privilege

* `html_deck.py` and `render_checks.py` run `git` and `ffprobe` via fixed argument lists with no shell. Git reads local workspace repository config, so untrusted checkouts are unsupported.

### Risk Rating

| Threat                                         | Likelihood | Impact | Residual Risk | Status                                      |
|------------------------------------------------|------------|--------|---------------|---------------------------------------------|
| `GITHUB_TOKEN` leaked via API URL / redirect   | Low        | High   | Med           | Open (G-TLS-1)                              |
| HTML/caption injection via authored slide YAML | Low        | Med    | Low           | Mitigated (`safe_load`, `html.escape`, CSP) |
| Unsigned published bundle tampering            | Low        | Med    | Low           | Partially mitigated via SHA-256 (G-TAM-3)   |
| API path/workflow parameter tampering          | Low        | Low    | Low           | Open (G-TAM-2)                              |

## Bucket B3: Playwright Capture, Offline Browser Verification, and VS Code Serve-Web

Covers `scripts/capture/scripts/{capture_vscode.py,record_browser_video.py}` and `scripts/demo-material/scripts/check_html_deck.py`.

### Spoofing

* `check_html_deck.py` and `record_browser_video.py` serve local HTML/assets over a synthetic intercepted HTTPS origin and abort all external network requests. `capture_vscode.py` connects to an ephemeral local `serve-web` instance started with `--without-connection-token` on loopback; any same-host process could connect during the capture window.

### Tampering

* `capture_vscode.py` validates capture IDs (`[A-Za-z0-9._-]+`), enforces relative `.png` output paths with no `..`, rejects Markdown targets and symlink escapes, and confines writes beneath `--output-root`. `record_browser_video.py` rejects traversal and escaping symlinks outside `--asset-root`. `check_html_deck.py` installs exported frames and ownership evidence transactionally with rollback on failure.

### Repudiation

* `capture_vscode.py` emits a structured JSON summary with measured font size, zoom, and resolution per capture ID and writes `debug-<id>.png` on failure. `check_html_deck.py` writes hash-bound JSON evidence.

### Information Disclosure

* Offline contexts in `check_html_deck.py` and `record_browser_video.py` block external requests, service workers, WebSockets, and popups so loaded HTML cannot exfiltrate data over the network. Live VS Code captures can photograph confidential files or settings present in the opened workspace (G-INF-2), and granting an overly broad `--asset-root` would expose sibling files to the scene page.

### Denial of Service

* Navigation, readiness, and capture waits use bounded timeouts (e.g., 20 s waits in `check_html_deck.py`), and `capture_vscode.py` tears down its ephemeral `serve-web` process and temp data directory on exit. Frame buffers remain memory-bound (G-DOS-1).

### Elevation of Privilege

* Chromium explicitly enables `chromium_sandbox=True` (failing rather than running unsandboxed). Residual risk lies in browser-engine CVEs when rendering hostile HTML/CSS/JS or unpatched host Chromium binaries (G-EOP-3, G-SUP-1).

### Risk Rating

| Threat                                         | Likelihood | Impact | Residual Risk | Status                                      |
|------------------------------------------------|------------|--------|---------------|---------------------------------------------|
| Chromium renderer CVE on hostile HTML/scene    | Low        | High   | Low           | Sandbox + offline origin enabled (G-EOP-3)  |
| Local same-host access to loopback `serve-web` | Low        | Med    | Low           | Ephemeral loopback instance; operator host  |
| Confidential workspace content in screenshots  | Med        | Med    | Med           | Operator review & confirmation (G-INF-2)    |
| Path traversal / symlink write outside root    | Low        | High   | Low           | Mitigated by root containment & link checks |

## Bucket B4: Azure AI Speech TTS Synthesis and Credential Handling

Covers `scripts/voiceover/scripts/{generate_voiceover.py,generate-voiceover.sh,Invoke-GenerateVoiceover.ps1}`.

### Spoofing

* Transport authentication is delegated to the Azure Speech SDK over TLS using the system trust store (no certificate pinning, G-TLS-2). When both `SPEECH_KEY` and `SPEECH_RESOURCE_ID` are set, the script warns and deterministically selects key auth.

### Tampering

* YAML inputs use `yaml.safe_load`. Dynamic SSML fields (speaker notes, voice name, prosody rate, acronym aliases) are XML-escaped (`xml.sax.saxutils.escape`) or attribute-quoted (`quoteattr`) with single-pass acronym substitution, mitigating SSML injection. TLS protects requests and WAV responses in transit.

### Repudiation

* Deterministic exit codes (`0`/`1`/`2`) and per-slide status logs attribute synthesis outcomes; credentials are never logged.

### Information Disclosure

* `SPEECH_KEY` and Entra tokens are held in memory per invocation and never written to disk or logs. Speaker-notes content leaves the workstation to `SPEECH_REGION` without an automated classification gate (G-INF-1). Explicit `SPEECH_REGION` is mandatory (no default region).

### Denial of Service

* Token-refresh errors are caught and logged while retaining the active token; malformed slides are skipped with warnings; partial WAV files are removed on synthesis failure.

### Elevation of Privilege

* `DefaultAzureCredential` walks a broad credential chain (environment, managed identity, Azure CLI, etc.) and could bind an unintended identity on shared runners (G-EOP-4).

### Risk Rating

| Threat                                       | Likelihood | Impact | Residual Risk | Status                               |
|----------------------------------------------|------------|--------|---------------|--------------------------------------|
| Speaker-notes content egress to Azure region | Med        | Med    | Med           | By design; region required (G-INF-1) |
| Broad Entra credential chain binds wrong ID  | Low        | Med    | Low           | Partially mitigated (G-EOP-4)        |
| SSML injection via speaker notes or lexicon  | Low        | Med    | Low           | Mitigated (`escape` / `quoteattr`)   |
| Credential leakage to disk or logs           | Low        | High   | Low           | Mitigated                            |

## Bucket B5: Local FFmpeg Video Assembly, Accessible Finalization, and GIF Conversion

Covers `scripts/video/scripts/assemble_video.py`, `scripts/demo-material/scripts/{render-level.sh,finalize-accessible-video.sh}`, and `scripts/gif/{convert.sh,convert.ps1}`.

### Spoofing

* `ffmpeg` and `ffprobe` resolve from `FFMPEG_COMMAND`/`FFPROBE_COMMAND`, `PATH`, or Homebrew's `ffmpeg-full`. Binary provenance is an operator environment responsibility (G-SUP-1).

### Tampering

* Every FFmpeg/ffprobe invocation passes discrete argument arrays (`subprocess.run([...], shell=False)`, bash `"${args[@]}"`, PowerShell `ProcessStartInfo.ArgumentList` with `UseShellExecute=$false`). Numeric parameters (`fps`, `width`, `loop`, `start`, `duration`, `timeout`) and dither/tonemap/resolution/level/mode values are validated against strict ranges and allow-lists before entering filtergraphs. Outputs stage to private `0700` temp dirs or sibling temp files and atomically replace targets only on success. `convert.{sh,ps1}` refuses overwriting the input file when input and output resolve identically. `render-level.sh` rejects character/clip inputs and L100/L200 live capture before writing.

### Repudiation

* Deterministic exit codes, explicit error naming of timed-out steps, and accessible-caption verification evidence (`open-captions.json`, `T-11` audio check) record outcomes locally without cryptographic signing.

### Information Disclosure

* No credentials are handled by `assemble_video.py` or `convert.{sh,ps1}`, and no network egress occurs. `convert.{sh,ps1}` convenience bare-filename lookup searches CWD, workspace, Movies/Videos, Downloads, and Desktop, which could resolve an unintended file (G-INF-3). Child processes spawned by `render-level.sh` inherit the caller's environment.

### Denial of Service

* Every `ffprobe` and `ffmpeg` run in `assemble_video.py` and `convert.{sh,ps1}` is bounded by a wall-clock timeout (default 600 s, configurable `1..86400` s) with guaranteed cleanup of temp directories and partial files on failure, timeout, or interrupt.

### Elevation of Privilege

* All media tools execute with caller privileges and no shell. Memory-safety vulnerabilities inside FFmpeg's container/codec decoders when parsing hostile media bitstreams cannot be fixed by the wrappers and are bounded only for availability (G-SUP-2).

### Risk Rating

| Threat                                          | Likelihood | Impact | Residual Risk | Status                              |
|-------------------------------------------------|------------|--------|---------------|-------------------------------------|
| Hostile media triggers FFmpeg decoder CVE       | Low        | High   | Med           | Partially mitigated (G-SUP-2)       |
| Filtergraph / shell argument injection          | Low        | High   | Low           | Mitigated (array args + validation) |
| Unbounded FFmpeg decode exhausts host resources | Low        | Med    | Low           | Mitigated (wall-clock timeouts)     |
| Bare-filename lookup resolves unintended video  | Low        | Low    | Low           | Accepted (G-INF-3)                  |

## Bucket B6: CLI Caller Process, Environment, and Local Filesystem

Covers argv, environment inheritance, caller-selected output paths, and lockfile/venv placement across all scripts.

### Spoofing

* Not applicable. All scripts run as the invoking OS user and assert no separate OS identity.

### Tampering

* Scripts reject writing outputs inside the installed skill directory, enforce regular-file and non-symlink checks on staged replacements, keep Python virtual environments under caller-owned directories during scripted demo renders, and avoid recursive deletion of unowned user directories. Concurrent local writers racing check-to-write sequences remain a residual (G-TAM-1).

### Repudiation

* All entrypoints emit deterministic exit codes and structured status or error output to stdout/stderr. No tamper-evident system audit log is maintained.

### Information Disclosure

* Credentials remain memory-only and are never persisted to output manifests, logs, or artifacts. Unreviewed output artifacts (HTML notes, transcripts, screenshots, videos) can expose confidential workspace information if shared without review (G-INF-2).

### Denial of Service

* Caller controls invocation cadence; aggregate disk/memory usage across large decks, frames, and videos relies on host/CI runner quotas (G-DOS-1).

### Elevation of Privilege

* No script requests privilege escalation or installs host software autonomously; package/tool installation requires explicit operator confirmation.

### Risk Rating

| Threat                                      | Likelihood | Impact | Residual Risk | Status                                      |
|---------------------------------------------|------------|--------|---------------|---------------------------------------------|
| Concurrent local filesystem race            | Low        | High   | Med           | Operator-controlled dirs required (G-TAM-1) |
| Unintended disclosure via shared media/HTML | Med        | Med    | Med           | Operator review & confirmation (G-INF-2)    |
| Unbounded disk/memory usage across pipeline | Low        | Med    | Low           | Host/runner quotas required (G-DOS-1)       |

## Enterprise Readiness Gaps

The following are known limitations recorded so operators can make informed deployment decisions. Severity ratings are the project's own assessment and are not equivalent to a CVSS score.

| ID      | Severity        | Gap                                                                                                                                                                                                                             | Status                                                                                                            |
|---------|-----------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------|
| G-EOP-2 | EoP-High        | `scripts/slides/build-decks.mjs` dynamically imports workspace-authored `bundle.mjs` modules with full Node.js privileges without sandboxing.                                                                                   | Restrict `build-decks.mjs` to trusted workspaces; use `render-deck.mjs` for imported content.                     |
| G-EOP-1 | EoP-Med         | Standalone HTML bundling does not sanitize authored browser JavaScript, which runs with recipient browser privileges when opened.                                                                                               | Require operator review and offline browser validation before sharing HTML output.                                |
| G-INF-1 | InfoDisc-Med    | Speaker-notes content leaves the workstation to the configured Azure AI Speech region without an automated data-classification gate. (audit: T-INF-1)                                                                           | By design; require explicit `SPEECH_REGION`, user confirmation, and exclusion of confidential/regulated text.     |
| G-INF-2 | InfoDisc-Med    | Slide notes, live VS Code captures, frames, transcripts, and videos can contain confidential workspace content with no automated redaction before sharing.                                                                      | Rely on explicit confirmation and delivery approval gates before distributing outputs.                            |
| G-TLS-1 | InfoDisc-Med    | `artifact_lookup.py` does not restrict `GITHUB_API_URL` scheme/host and relies on urllib's default redirect handler, which could forward `Authorization` across cross-host redirects or `http://` downgrades.                   | Run only with runner-managed `GITHUB_API_URL` and least-privilege read-only tokens; harden redirect/scheme check. |
| G-SUP-1 | SupplyChain-Med | Host binaries (`node`, `npm`, `uv`, `git`, `ffmpeg`, `ffprobe`, VS Code CLI, Playwright Chromium) are operator-installed and unpinned, and reveal.js pin/anchors do not attest the full local dependency tree. (audit: T-SUP-1) | Rely on committed lockfiles (`uv.lock`, `package-lock.json`) and patched runner images.                           |
| G-SUP-2 | SupplyChain-Med | Local FFmpeg video/GIF scripts inherit FFmpeg demuxer/decoder memory-safety CVE exposure when parsing untrusted media bitstreams; timeouts bound availability only.                                                             | Keep host FFmpeg patched and process untrusted media only in isolated environments.                               |
| G-TAM-1 | Tampering-Med   | Regular-file and ancestor link checks are not a filesystem sandbox against a concurrent hostile local writer racing check-to-write operations.                                                                                  | Use private operator-controlled working and output directories.                                                   |
| G-DOS-1 | DoS-Med         | Input slide files, embedded images, YAML, frame buffers, and API pagination have no aggregate memory/size/page cap, and subprocesses rely on host job limits for overall runtime bounds.                                        | Run inside CI/host memory, disk, and wall-clock job limits.                                                       |
| G-EOP-3 | EoP-Low         | Browser-engine vulnerabilities remain possible when rendering hostile HTML/scenes despite `chromium_sandbox=True` and offline origin interception.                                                                              | Keep Playwright Chromium patched and isolate render hosts.                                                        |
| G-EOP-4 | EoP-Low         | `DefaultAzureCredential` walks a broad credential chain and may bind an unintended identity on shared runners. (audit: T-IAM-1)                                                                                                 | Prefer explicit scoped credentials or isolated identities on shared runners.                                      |
| G-TLS-2 | InfoDisc-Low    | Azure Speech SDK uses the system trust store without endpoint certificate pinning. (audit: T-TLS-1)                                                                                                                             | Operator-acceptable for managed Azure endpoints.                                                                  |
| G-TAM-2 | Tampering-Low   | `artifact_lookup.py` interpolates caller-controlled workflow identifiers into API paths without URL quoting, and `--github-output` should only receive validated values.                                                        | Use trusted workflow identifiers and API endpoints.                                                               |
| G-TAM-3 | Tampering-Low   | A compromised GitHub Pages publisher could replace published demo content and its unsigned digest list together.                                                                                                                | Retain strict publisher access controls alongside SHA-256 recovery verification.                                  |
| G-INF-3 | InfoDisc-Low    | Bare-filename convenience search in `scripts/gif/convert.{sh,ps1}` scans working directory, workspace, and home media folders and could match an unintended file.                                                               | Pass explicit input paths when ambiguity exists.                                                                  |

For an active issue tracker entry covering these gaps, see the [hve-core issues list](https://github.com/microsoft/hve-core/issues).

## References

* [STRIDE Threat Model](https://learn.microsoft.com/azure/security/develop/threat-modeling-tool-threats)
* [OWASP Top 10 for Web Applications](https://owasp.org/www-project-top-ten/)
* [Azure AI Speech Security](https://learn.microsoft.com/azure/ai-services/speech-service/)
* [DefaultAzureCredential](https://learn.microsoft.com/azure/developer/python/sdk/authentication/credential-chains)
* [Playwright for Python Browser Launch Options](https://playwright.dev/python/docs/api/class-browsertype#browser-type-launch)
* [FFmpeg Security](https://ffmpeg.org/security.html)
* [Node.js Filesystem API](https://nodejs.org/api/fs.html)
* [reveal.js](https://revealjs.com/)
* [Repository Security Model](../../../../docs/security/security-model.md)

🤖 *Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.*
