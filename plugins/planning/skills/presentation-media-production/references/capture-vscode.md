---
title: VS Code Screenshot & Browser Animation Capture
description: Headless VS Code serve-web screenshot capture, Playwright MCP interactive capture, and offline browser WebM animation recording
---

# VS Code Screenshot & Browser Animation Capture (`mode=capture`)

Capture high-resolution VS Code editor views, walkthroughs, and Copilot Chat examples, or record self-contained HTML browser animation scenes as silent WebM clips. Prefer the scripted path for repeatable or unattended captures; use Playwright MCP interactively only for exploratory captures.

**Confirmation gate:** Obtain explicit user confirmation before launching Chromium/Playwright or `serve-web`, installing Playwright browsers, or writing outside the declared output root.

## Scripted VS Code Capture

`scripts/capture/scripts/capture_vscode.py` runs a YAML capture plan headless: starts `serve-web`, applies settings, opens each file in Monaco, measures rendered font size, and writes one PNG per capture.

Keep one-time environment and browser setup explicit and separate from ordinary checks (obtain confirmation before installing Playwright Chromium):

```bash
uv sync --locked --project "<skill-root>/scripts/capture"
uv run --locked --project "<skill-root>/scripts/capture" playwright install --with-deps chromium
```

Run the capture plan with the locked `scripts/capture` project:

```bash
uv run --locked --project "<skill-root>/scripts/capture" \
  python "<skill-root>/scripts/capture/scripts/capture_vscode.py" \
  --plan capture-plan.yml --workspace /path/to/repo --output-root /path/to/output
```

Plan contract (`id`: `[A-Za-z0-9._-]+`, relative `.png` output with `/` separators and no `..`; rejects markdown targets and symlink escapes):

```yaml
resolution: 1920x1080
min_font_pt: 18
font_size: 26
theme: Default Dark Modern
captures:
  - id: manifest-view
    file: package.json
    output: frames/manifest-view.png
```

Exits `0` only when every capture succeeds, meets `min_font_pt`, and applies the dark theme; prints one JSON summary on stdout's last line and writes `debug-<id>.png` on failure.

## Offline Browser Animation Recording

`scripts/capture/scripts/record_browser_video.py` records one self-contained HTML animation to a silent 24 fps VP9 WebM clip starting at the `data-animation-ready="true"` + `window.startAnimation()` handshake. The browser context runs offline, blocks service workers/WebSockets/popups, and serves only files beneath `--asset-root` (never grant the workspace or home directory as `--asset-root`).

```bash
uv run --locked --project "<skill-root>/scripts/capture" \
  python "<skill-root>/scripts/capture/scripts/record_browser_video.py" \
  --scene animation/scene-001/index.html \
  --output clips/scene-001.webm \
  --duration 8 \
  --resolution 1920x1080
```

Pair the resulting silent WebM clip with its narration WAV in `mode=video`.

## Verified VS Code Web Constraints

1. **User settings live in IndexedDB, not on disk:** Seeding `--server-data-dir/data/User/settings.json` has no effect on VS Code Web. Apply settings via Command Palette (`Preferences: Open User Settings (JSON)`) using a paste event (avoiding EditContext/auto-closing) or Command Palette actions after load, and adjust readability via `document.body.style.zoom`.
2. **Markdown opens in an unreachable cross-origin preview webview:** Target code or config files that open in Monaco whenever rendered font measurement is required.
3. **Verify Playwright MCP by attempting navigation:** Tool prefixes vary by registration (`mcp_microsoft_pla_browser_*`, `mcp_playwright_browser_*`); VS Code's built-in browser does not deliver keyboard/mouse events to VS Code Web.

## Interactive Playwright MCP Workflow

1. Detect VS Code CLI (`code-insiders` if `VSCODE_QUALITY` contains `insider` or available, else `code`) and launch `serve-web --port 8765 --without-connection-token --accept-server-license-terms --server-data-dir "$DIR"` inside one session; verify HTTP `200` via `curl`.
2. Navigate to `http://localhost:8765/?folder=<workspace>`, wait 5s, and resize viewport (`1920x1080` for full 16:9 slides; otherwise `width_px = 1200`, `height_px = int(1200 / (target_w / target_h))`).
3. Chain Command Palette actions atomically inside a single `run_code` call (`F1` → type command → `Enter`): dismiss Workspace Trust, `View: Close All Editors`, `Notifications: Clear All Notifications`, `Notifications: Toggle Do Not Disturb Mode`, `View: Close Primary Side Bar`, close bottom/secondary panels only if visible in snapshot, and set `document.body.style.zoom` (starting around `1.75` and verifying rendered readability).
4. Open target files via `Go to File`, capture PNGs, verify aspect ratio within 5% and font readability, then terminate `serve-web` by exact PID, remove the ephemeral data directory, and close Playwright.
