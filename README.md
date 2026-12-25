<img src="Khairun/Resources/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="80" height="80" alt="Khairun Icon" />

# Khairun

A native macOS application (SwiftUI + AppKit, macOS 13+) for managing, launching, monitoring, and orchestrating local development servers, microservices, and background workers from a single app — without juggling terminal tabs or keeping heavy IDEs open.

![Khairun Screenshot](docs/screenshot.png)

## Key Features

- **Main Window, Menu Bar & Global Quick Switcher:** Control projects and groups from the main window, the Menu Bar popover, or the floating Spotlight-style Quick Switcher (`⌃⌥Space`, configurable) with Smart / Menu Bar Only Dock visibility modes.
- **Process Group Isolation (`posix_spawn` + PTY + `killpg`):** Runs commands inside an interactive login shell (`/bin/zsh -l -i -c`) with a dedicated process group so child processes (`node`, `vite`, `go`, `cargo`, `python`, etc.) terminate cleanly with zero orphans.
- **Interactive PTY Terminal & High-Performance Logs:** `NSTextView`-backed log viewer with full ANSI SGR color rendering, a 5,000-line ring buffer, dynamic PTY resize, direct raw keystrokes (for Expo, Vite, `y/n` prompts, etc.), stdin line input, `Ctrl+C`, Regex search (`⌘F` / `⌘G`), and severity filters.
- **IDE-Grade Run Configurations:**
  - **Node / Package Script** (`pnpm`, `yarn`, `bun`, `npm` with automatic `--` forwarding, custom Node runtime path, `NODE_OPTIONS`) and **Shell Command** modes.
  - **`.env` File Layering** + per-project environment variable overrides.
  - **Before-Launch Tasks:** Run sequential pre-flight commands (Docker containers, database migrations, codegen) before starting the main server.
  - **Readiness Probes:** TCP Port, HTTP healthcheck, or Log Regex matching to gate **Running** state, auto-open browser, and DAG waves.
  - **Auto-Restart Policy:** Exponential backoff recovery on unexpected crashes, plus native macOS crash notifications.
- **Project Groups, Visual DAG Canvas & Combined Logs:** Bundle microservices into reusable profiles, connect startup dependencies on an interactive drag-and-drop DAG canvas (with automatic cycle prevention and Auto-Layout), boot services in topological waves, and trace interleaved `[Project]` logs in one console.
- **Tailscale Funnel (Public HTTPS Sharing):** Expose any running local dev server to the public internet over HTTPS (`*.ts.net`) with automatic port allocation (`443` / `8443` / `10000`), optional auto-expose on start, and automatic teardown on stop or quit.
- **Workspace Scanner & Portable `khairun.json`:** Bulk-import workspaces and monorepos (`apps/*`, `packages/*`, `services/*`), auto-detect `package.json`, `go.mod`, `Cargo.toml`, `manage.py`, Docker Compose, and `Makefile`, and commit sanitized `khairun.json` (Schema v1) run configs with automatic secret filtering.
- **Live Monitoring & Workspace Shortcuts:** Real-time process-group CPU% and RAM usage, live Git branch badges (`.git/HEAD` watcher), 27+ recognized tech stack icons (plus custom SF Symbol / Emoji icons), port conflict detection with one-click *Kill Process*, orphan process recovery, and quick launchers for Browser (`{PORT}` templates), Finder, Editors (VS Code, Cursor, Zed, Windsurf, Antigravity, WebStorm, IntelliJ IDEA, Xcode), and Terminals (Terminal, iTerm2, Ghostty, Warp, Kitty).
- **macOS Automation & Built-in Documentation:** Automate via Apple Shortcuts (`AppIntents`) or the `khairun://` URL scheme (`start`, `stop`, `restart`, `stop-all`, `open`), and explore the built-in DocC-style Documentation window anytime with `⇧⌘0`.

## Data Storage

All user configuration is stored locally on your Mac using atomic JSON writes (no cloud account or external database):

- `~/Library/Application Support/Khairun/projects.json` — Saved projects, run configs, tags, and local settings
- `~/Library/Application Support/Khairun/groups.json` — Project groups, DAG edges, and canvas node positions
- `~/Library/Application Support/Khairun/running_pids.json` — Active PID/PGID registry for orphan process recovery

## Installation

1. Download or build `Khairun-<version>.dmg` (see *Build & Distribution*).
2. Open the `.dmg` and drag **Khairun.app** to **Applications**.
3. If macOS Gatekeeper warns that an unsigned / ad-hoc build cannot be opened:
   - Right-click **Khairun.app** in Finder → choose **Open** → confirm **Open**, or
   - Open **System Settings → Privacy & Security** and click **Open Anyway**.

## macOS Permissions & Security

- **App Sandbox OFF:** Khairun runs outside the macOS App Sandbox so it can inspect arbitrary local folders, inherit your login shell `PATH`, inspect TCP sockets, and spawn developer toolchains.
- **Notifications:** Allow macOS notifications on first launch to receive alerts when a managed server crashes.

## Troubleshooting `PATH` (`nvm`, `fnm`, `asdf`, `mise`, Homebrew)

macOS GUI apps do not inherit an open Terminal window's `PATH` directly. Khairun runs every command inside an interactive login shell:

```zsh
/bin/zsh -l -i -c "<command>"
```

If tools such as `node`, `pnpm`, `yarn`, `go`, or `cargo` are not found:
1. Ensure your toolchain initialization (`eval "$(/opt/homebrew/bin/brew shellenv)"`, `nvm`, `fnm`, `asdf`, `mise`) is loaded in `~/.zprofile` or `~/.zshrc`.
2. Verify `/bin/zsh -l -i -c "which node"` succeeds in Terminal.
3. Optionally configure a custom Node runtime path or `PATH` override per project in the project editor.

## Build, Test & Distribution

Zero third-party dependencies — builds directly with Xcode on macOS 13+.

### Build & Run Unit Tests

```bash
# Debug build (no code signing required)
xcodebuild -project Khairun.xcodeproj -scheme Khairun -configuration Debug build CODE_SIGNING_ALLOWED=NO

# Release build
xcodebuild -project Khairun.xcodeproj -scheme Khairun -configuration Release build

# Run full XCTest suite
xcodebuild test -project Khairun.xcodeproj -scheme Khairun -destination "platform=macOS"
```

### Package DMG

```bash
# Release build + create dist/Khairun-1.0.0.dmg (ad-hoc signed)
bash scripts/build-dmg.sh

# Release build + Developer ID signing + Apple Notarization + Staple + DMG
DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="notarytool-profile-name" \
bash scripts/build-dmg.sh
```

> To store `notarytool` credentials once:
> `xcrun notarytool store-credentials "notarytool-profile-name" --apple-id "<email>" --team-id "<TEAMID>" --password "<app-specific-password>"`

## License

Licensed under the [MIT License](LICENSE).
