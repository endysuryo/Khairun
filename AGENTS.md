# AGENTS.md — Khairun Developer & Agent Guide

This document is the single source of truth for AI coding agents and contributors working on **Khairun**. Read it carefully before modifying code, adding features, or running build/test commands.

---

## 1. Project Overview & Tech Stack

**Khairun** is a native macOS application for managing, launching, monitoring, and orchestrating local development servers, microservices, and background workers from a single app (Main Window, Menu Bar popover, and Global Quick Switcher).

- **Platform:** macOS 13.0+ (`MACOSX_DEPLOYMENT_TARGET = 13.0`)
- **Language:** Swift 5 (`SWIFT_VERSION = 5.0`)
- **UI & Architecture:** SwiftUI + AppKit hybrid (`NSApplicationDelegate`, `NSPanel`, `NSTextView`, `MenuBarExtra`), Combine (`ObservableObject` / `@Published`), pure native Apple frameworks.
- **Third-Party Dependencies:** **None** (zero CocoaPods, zero SPM packages). Keep the project dependency-free unless explicitly approved.
- **Apple Frameworks Used:** `SwiftUI`, `AppKit`, `Combine`, `Foundation`, `Darwin` (`posix_spawn`, PTY, `killpg`), `Carbon.HIToolbox` (system-wide hotkey without Accessibility permission), `ServiceManagement` (`SMAppService`), `UserNotifications`, `AppIntents`.
- **Bundle Identifier:** `com.khairdevstudio.Khairun` (Tests: `com.khairdevstudio.KhairunTests`)
- **Entitlements:** `com.apple.security.app-sandbox = false` (`ENABLE_APP_SANDBOX = NO`) — intentionally unsandboxed so Khairun can inspect arbitrary local folders, inherit login shell `PATH`, inspect TCP sockets, and spawn developer toolchains.
- **License:** MIT (`LICENSE`)

---

## 2. Build, Test & Packaging Commands

Run all commands from the repository root:

```bash
# Debug build (fast verification, no code signing required)
xcodebuild -project Khairun.xcodeproj -scheme Khairun -configuration Debug build CODE_SIGNING_ALLOWED=NO

# Release build
xcodebuild -project Khairun.xcodeproj -scheme Khairun -configuration Release build

# Run full XCTest suite
xcodebuild test -project Khairun.xcodeproj -scheme Khairun -destination "platform=macOS"

# Run a single test class (example)
xcodebuild test -project Khairun.xcodeproj -scheme Khairun -destination "platform=macOS" \
  -only-testing:KhairunTests/DocumentationTests

# Build Release DMG (ad-hoc signed, outputs dist/Khairun-<VERSION>.dmg)
bash scripts/build-dmg.sh

# Build Release DMG with Developer ID signing + Apple Notarization
DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="notarytool-profile-name" \
bash scripts/build-dmg.sh
```

> **Xcode Project File Note:** `Khairun.xcodeproj/project.pbxproj` uses explicit file references (not synchronized folders). Whenever you **add, rename, or delete** a `.swift` file, you **must** update `Khairun.xcodeproj/project.pbxproj` accordingly and verify with `xcodebuild build` and `xcodebuild test`. New `.imageset` folders inside `Khairun/Resources/Assets.xcassets/` are compiled automatically.

---

## 3. Architecture & Runtime Data Flow

```mermaid
flowchart TD
    App["KhairunApp (@main) & KhairunAppDelegate"] --> Router["AppCommandRouter.shared"]
    App --> MainWin["WindowGroup: ContentView"]
    App --> DocWin["Window: DocumentationView"]
    App --> SettingsWin["Settings: SettingsView"]
    App --> MenuBar["MenuBarExtra: MenuBarView"]

    Router --> PStore["ProjectStore (projects.json)"]
    Router --> GStore["GroupStore (groups.json)"]
    Router --> PM["ProcessManager.shared"]
    Router --> GitW["GitRepositoryWatcher"]
    Router --> TS["TailscaleService.shared"]
    Router --> HK["GlobalHotKeyService.shared -> QuickSwitcherPanel"]

    PM --> Session["RunnerSession (per project, PTY + posix_spawn)"]
    PM --> PIDReg["PIDRegistry (running_pids.json)"]
    PM --> Metrics["ProcessMetricsMonitor"]
    PM --> PortChk["PortChecker"]
    PM --> Notif["NotificationService"]
```

- **`KhairunApp` & `KhairunAppDelegate`** own the app lifecycle, scenes (`main`, `documentation`, `Settings`, `MenuBarExtra`), `khairun://` URL handling, and graceful teardown in `applicationWillTerminate` (`GlobalHotKeyService.unregister()`, `gitWatcher.stopAll()`, `TailscaleService.shared.unexposeAllSync()`, `ProcessManager.shared.stopAllSync()`).
- **`AppCommandRouter.shared`** is the central coordinator: initializes stores, wires `ProcessManager` callbacks (`onProjectReady` → auto-open browser + Tailscale auto-expose; `onProjectStopped` → Tailscale unexpose), manages `DockVisibilityMode`, routes `khairun://` URLs and `AppIntents`, and controls the Quick Switcher panel.
- **Test Isolation Guard:** `AppCommandRouter.performLaunchSetupIfNeeded()` intentionally returns early when `XCTestConfigurationFilePath` is present in `ProcessInfo.processInfo.environment` so unit tests never trigger auto-starts, notifications, hotkeys, or orphan checks.

---

## 4. Complete Repository Map

### `Khairun/App/` (5 files)
| File | Responsibility |
| --- | --- |
| `KhairunApp.swift` | `@main` entry point, `KhairunAppDelegate`, SwiftUI scenes (`main`, `documentation`, `Settings`, `MenuBarExtra`), Help → Documentation (`⇧⌘0`) command. |
| `AppCommandRouter.swift` | Central runtime coordinator, `khairun://` URL parser (`KhairunURLCommand`), launch setup, Dock visibility policy, Quick Switcher toggling. |
| `KhairunShortcuts.swift` | macOS `AppIntents` / Apple Shortcuts integration (Start/Stop/Restart Project, Start/Stop Group, Stop All). |
| `MenuBarView.swift` | Menu Bar popover UI for quick Start/Stop, Open in Browser, group controls, and Stop All. |
| `WorkspaceLauncher.swift` | Opens URLs in default browser, folders in Finder, preferred Editor, or preferred Terminal. |

### `Khairun/Models/` (16 files)
| File | Responsibility |
| --- | --- |
| `Project.swift` | Core `Project` model and `RunnerType` (`custom`, `nodeScript`) with backward-compatible `Codable` decoding. |
| `ProjectGroup.swift` | `ProjectGroup`, `GroupConnection`, `GroupNodePosition`, DAG validation (`validConnections`, `wouldCreateCycle`), and Kahn's topological `executionLevels()`. |
| `ProjectConfigFile.swift` | Portable `khairun.json` / `.khairun.json` Schema v1 models, validation, and sanitization helpers. |
| `AppSettings.swift` | `UserDefaults` keys and enums: `PreferredEditor`, `PreferredTerminal`, `DockVisibilityMode`, `GlobalHotKeyPreset`, trusted config folders, custom Tailscale CLI path. |
| `AutoRestartPolicy.swift` | Exponential backoff retry policy (`maxRetries`, `baseDelaySeconds`, `stableResetSeconds`). |
| `BeforeLaunchTask.swift` | Pre-flight sequential shell task model (`id`, `title`, `command`, `isEnabled`). |
| `ReadinessProbe.swift` | Readiness strategies (`tcpPort`, `http`, `logRegex`) and expected status bounds. |
| `RunState.swift` | Process lifecycle state enum (`stopped`, `starting`, `running`, `stopping`, `crashed`) + helpers (`isActive`). |
| `LogEntry.swift` | Log line model, stream/severity classification, timestamps. |
| `PortConflict.swift` | Conflicting port listener metadata (port, PID, process name). |
| `TrackedProcess.swift` | Persisted PID/PGID + start timestamp record for orphan process recovery. |
| `TailscaleModels.swift` | `TailscaleProjectConfig` (local-only, never exported to `khairun.json`), Funnel exposure state, CLI status models. |
| `DocumentationModels.swift` | DocC-style documentation models (`DocSection`, `DocArticle`, `DocBlock`, `DocCategoryKind`, `DocCalloutKind`, `DocStep`, `DocKeyValue`, `DocHeadingItem`), `DocSearchEngine`, `DocNavigationHistory`. |
| `CustomIcon.swift` | Custom project/group icon override model (SF Symbol or Emoji). |
| `EmojiCatalogData.swift` | Built-in searchable emoji catalog data for `IconPickerView`. |
| `ProjectTechStack.swift` | 27+ recognized tech stacks, detection heuristics, and asset icon mappings. |

### `Khairun/Services/` (19 files)
| File | Responsibility |
| --- | --- |
| `ProcessManager.swift` | Central manager of `RunnerSession` instances, DAG group start/stop orchestration, orphan recovery, and aggregated CPU/RAM metrics polling. |
| `RunnerSession.swift` | Per-project execution engine: PTY + `posix_spawn` (`/bin/zsh -l -i -c`), `killpg` termination, 5,000-line log ring buffer, before-launch tasks, readiness probes, dynamic port detection, auto-restart backoff, interactive stdin/PTY resize. |
| `PIDRegistry.swift` | Atomic persistence of active PIDs/PGIDs in `running_pids.json` and orphan verification. |
| `PortChecker.swift` | Listening TCP socket inspection and external conflicting process lookup/termination. |
| `ProcessMetricsMonitor.swift` | Process-group (`pgid`) CPU% and RSS memory sampler. |
| `ANSILogParser.swift` | ANSI SGR parser (16-color, 256-color, TrueColor RGB, bold/dim/underline) + ANSI stripping for plain text/regex. |
| `DotEnvParser.swift` | `.env` file parser (`KEY=VALUE`, `export`, quotes, escapes, comments). |
| `ProjectStore.swift` | Atomic JSON persistence for `projects.json` + CRUD/pin/reorder operations. |
| `GroupStore.swift` | Atomic JSON persistence for `groups.json` + CRUD/DAG edge/position updates. |
| `ProjectDetector.swift` | Heuristic manifest detector (`package.json`, `go.mod`, `Cargo.toml`, `manage.py`, Docker Compose, `Makefile`) and lockfile-aware PM selection. |
| `ProjectConfigService.swift` | Import/export `khairun.json` / `.khairun.json` (256 KB & 20-config limits, `cwd` sandboxing, secret key stripping, trusted-folder permissions). |
| `WorkspaceScanner.swift` | Recursive workspace & monorepo (`apps/*`, `packages/*`, `services/*`) scanner with deduplication. |
| `RuntimeInspector.swift` | Inspects available Node runtimes and package managers on macOS. |
| `GitRepositoryWatcher.swift` | Watches `.git/HEAD` (including worktrees & monorepo subdirectories) for live branch badges. |
| `TailscaleService.swift` | Tailscale CLI integration (`TailscaleCLIExecuting` protocol + `SystemTailscaleCLIExecutor`), Funnel port allocation (`443`/`8443`/`10000`), and automatic teardown. |
| `GlobalHotKeyService.swift` | System-wide Carbon hotkey registration for Quick Switcher. |
| `LaunchAtLoginService.swift` | `SMAppService.mainApp` registration wrapper. |
| `NotificationService.swift` | `UserNotifications` wrapper for non-zero crash alerts. |
| `DocumentationCatalog.swift` | **Central catalog of all built-in Khairun Documentation** (7 sections, 18+ articles). |

### `Khairun/Views/` (15 files)
| File | Responsibility |
| --- | --- |
| `ContentView.swift` | Main window split view, sidebar (search, status pills, pinned/reordered projects, groups), toolbar, orphan banner. |
| `ProjectDetailView.swift` | Selected project header, action bar (Start/Stop/Restart/Browser/Editor/Terminal/Finder/Tailscale Expose), port conflict banner, metrics, embedded `LogView`. |
| `ProjectFormView.swift` | Add/Edit Project sheet (Runner config, Node options, Ports/Browser, Tailscale, Env/`.env`, Before-Launch tasks, Readiness Probe, Auto-Restart, `khairun.json` export). |
| `LogView.swift` | High-performance `NSTextView`-backed interactive terminal/log viewer, search (`⌘F`/`⌘G`), regex, severity filters, raw PTY keystrokes, line input bar, `Ctrl+C`. |
| `LogRenderingSupport.swift` | Shared attributed string styling, search highlighting, and log rendering helpers. |
| `GroupDetailView.swift` | Project Group detail view switching between member list, Visual DAG Canvas, and Combined Logs. |
| `GroupFormView.swift` | Create/Edit Project Group sheet (member selection, start delay, custom icon). |
| `GroupGraphCanvasView.swift` | Interactive drag-and-drop DAG canvas, edge creation with cycle prevention, and Auto-Layout. |
| `GroupCombinedLogView.swift` | Interleaved multi-project chronological log stream with color-coded `[Project]` prefixes and filters. |
| `QuickSwitcherPanel.swift` | Floating `NSPanel` command palette (`QuickSwitcherPanelController`) with keyboard-first navigation. |
| `SettingsView.swift` | Settings tabs: General (Editor, Terminal, Dock, Hotkey, Launch at Login, Trusted Folders), Tailscale, and About (MIT License + GitHub repo link). |
| `DocumentationView.swift` | Built-in DocC-style Documentation window (`⇧⌘0`) with sidebar, full-text search (`⌘F`), Back/Forward history (`⌘[`/`⌘]`), and "On This Page" outline. |
| `IconPickerView.swift` | Custom SF Symbol & Emoji icon picker sheet. |
| `WorkspaceScanSheet.swift` | Bulk workspace/monorepo import sheet. |
| `RunState+Style.swift` | Status badge colors and SF Symbols for `RunState`. |

### `Khairun/Resources/`, `KhairunTests/`, `scripts/`
- **`Khairun/Resources/`:** `Info.plist` (registers `khairun://` URL scheme), `Khairun.entitlements`, `Assets.xcassets` (`AppIcon`, `MenuBarIcon`, `GitHubIcon`, `TechIcons/`).
- **`KhairunTests/` (13 files):** `DocumentationTests`, `EnvAndWorkspaceTests`, `KhairunTests`, `LogAndPortDetectionTests`, `MacOSAndGitIntegrationTests`, `PortAndOrphanTests`, `ProjectConfigTests`, `ProjectDetectorAndGroupTests`, `ProjectStoreTests`, `ReliabilityAndMetricsTests`, `RunConfigurationTests`, `RunnerSessionTests`, `TailscaleServiceTests`.
- **`scripts/build-dmg.sh`:** Release build, optional Developer ID signing & `notarytool` notarization/stapling, DMG creation & verification.

---

## 5. Core Technical Invariants (Do Not Break)

1. **Process Group Isolation:** Commands run via `/bin/zsh -l -i -c "<command>"` with `posix_spawn` + PTY in their own process group so `killpg` cleanly stops all child processes. Never replace this with a plain `Process` pipe that loses TTY support or leaks child processes.
2. **Backward-Compatible `Codable` Persistence:** User data lives in `~/Library/Application Support/Khairun/{projects,groups,running_pids}.json`. Whenever adding fields to `Project`, `ProjectGroup`, or nested config structs, **always** provide default values via `decodeIfPresent` in `init(from decoder:)` so existing user JSON files decode seamlessly.
3. **`khairun.json` Security & Privacy:**
   - Never export machine-local settings (such as `tailscale` config or local runtime paths) to `khairun.json`.
   - Preserve automatic secret-key filtering (`SECRET`, `TOKEN`, `PASSWORD`, `API_KEY`, `PRIVATE_KEY`, `AUTH`).
   - Preserve `cwd` path-traversal validation (must remain within the repo root), 256 KB max size, and 20-config limit.
4. **Tailscale Funnel Safety:** Only tear down the exact Funnel port created by Khairun; never wipe unrelated external Funnel rules. Keep `TailscaleCLIExecuting` protocol abstraction for deterministic unit tests.
5. **DAG Cycle Prevention:** Every edge added to `ProjectGroup.connections` must pass `wouldCreateCycle(from:to:)` and be sanitized via `validConnections()`.
6. **Public Open-Source Hygiene:** Do not add hardcoded personal domains, donation/monetization links, proprietary copyright headers, or local machine paths into app UI or committed files.

---

## 6. MANDATORY RULE: Document Every New Feature in Khairun Documentation

> **NON-NEGOTIABLE REQUIREMENT:** Whenever you add a new user-facing feature, modify an existing workflow, add/change a setting, introduce a keyboard shortcut, extend `khairun.json`, add a `khairun://` URL endpoint, or add an App Intent, **you MUST update the built-in Khairun Documentation** in the same change. A feature is **not complete** until it is documented in Khairun Documentation and `DocumentationTests` passes.

### Checklist for Documenting Features in Khairun Documentation

1. **Update `Khairun/Services/DocumentationCatalog.swift`:**
   - Add content to the appropriate existing `DocArticle` **or** create a new `DocArticle` (and register it in its `DocSection.articles` array).
   - Structure content using `DocBlock` primitives from `Khairun/Models/DocumentationModels.swift`:
     - `.heading(id:level:text:)` — `id` must be **unique within the article** (used for "On This Page" TOC).
     - `.paragraph(_:)` — supports inline `` `code` `` and `**bold**` markdown.
     - `.callout(kind:title:body:)` — `.note`, `.tip`, `.important`, or `.warning`.
     - `.codeBlock(language:title:code:)`
     - `.bulletList([String])`
     - `.numberedSteps([DocStep])`
     - `.table(headers:rows:)` — every row **must** have the exact same column count as `headers`.
     - `.keyValueList([DocKeyValue])`
     - `.topicLinks(title:articleIDs:)` — every `articleID` **must** match an existing `DocArticle.id`.
   - Populate `keywords: [String]` with natural search terms, acronyms, and UI labels so `DocSearchEngine` ranks the article accurately when users search (`⌘F`) in the Documentation window.
   - If the feature adds a **keyboard shortcut**, also add it to `keyboardShortcutsArticle` (`id: "keyboard-shortcuts"`).
   - If the feature adds a **setting or preference**, also document it in `settingsPreferencesArticle` (`id: "settings-preferences"`).
   - If the feature adds a **`khairun.json` field**, update the example JSON and field reference table in `khairunJSONArticle` (`id: "khairun-json"`).
   - If the feature adds a **`khairun://` endpoint or Apple Shortcut**, update `urlSchemeShortcutsArticle` (`id: "url-scheme-shortcuts"`).
2. **Update `KhairunTests/DocumentationTests.swift`:**
   - If you add a new `DocSection`, update `XCTAssertEqual(sections.count, ...)` in `testCatalogStructureAndUniqueIDs()`.
   - Add at least one `DocSearchEngine.search(...)` assertion in `testSearchEngineRankingAndSnippets()` verifying that searching for the new feature finds the right article.
3. **Update `README.md`** (if the change is a major user-facing capability worth highlighting on GitHub).
4. **Verify:** Run `xcodebuild test -project Khairun.xcodeproj -scheme Khairun -destination "platform=macOS" -only-testing:KhairunTests/DocumentationTests` (and the full suite) to validate unique IDs, table column counts, non-broken `topicLinks`, and search ranking.

---

## 7. Coding Conventions & Verification Bar

- **UI Language:** Keep all user-facing UI strings and Khairun Documentation articles in clear, concise **English**.
- **Light & Dark Mode:** Use semantic SwiftUI/AppKit colors (`.primary`, `.secondary`, `.controlBackgroundColor`, etc.) and template-rendered SVGs (`"template-rendering-intent": "template"`) for monochrome icons.
- **Testability:** Inject external dependencies (file paths, `UserDefaults` suites, CLI executors like `TailscaleCLIExecuting`) rather than hardcoding global singletons inside pure logic.
- **Before Finishing Any Task:**
  1. Verify Debug build passes (`xcodebuild ... build CODE_SIGNING_ALLOWED=NO`).
  2. Run relevant XCTest suites (and full `xcodebuild test` for multi-file or core changes).
  3. Confirm Khairun Documentation is updated for any user-facing change.
