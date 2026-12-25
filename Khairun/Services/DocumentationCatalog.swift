import Foundation

/// Central catalog of all built-in Khairun documentation sections and articles.
enum DocumentationCatalog {
    static let defaultArticleID = "overview"

    static let sections: [DocSection] = [
        gettingStartedSection,
        projectsAndConfigsSection,
        groupsAndDAGSection,
        logsAndTerminalSection,
        portableConfigSection,
        navigationAndAutomationSection,
        referenceAndSupportSection
    ]

    static let allArticles: [DocArticle] = sections.flatMap(\.articles)

    private static let articlesByID: [String: DocArticle] = Dictionary(
        uniqueKeysWithValues: allArticles.map { ($0.id, $0) }
    )

    private static let sectionsByID: [String: DocSection] = Dictionary(
        uniqueKeysWithValues: sections.map { ($0.id, $0) }
    )

    static func article(withID id: String) -> DocArticle? {
        articlesByID[id]
    }

    static func section(withID id: String) -> DocSection? {
        sectionsByID[id]
    }

    static func section(forArticleID articleID: String) -> DocSection? {
        guard let article = articlesByID[articleID] else { return nil }
        return sectionsByID[article.sectionID]
    }

    static func adjacentArticles(for articleID: String) -> (previous: DocArticle?, next: DocArticle?) {
        guard let index = allArticles.firstIndex(where: { $0.id == articleID }) else {
            return (nil, nil)
        }
        let previous = index > 0 ? allArticles[index - 1] : nil
        let next = index + 1 < allArticles.count ? allArticles[index + 1] : nil
        return (previous, next)
    }

    // MARK: - 1. Getting Started

    private static let gettingStartedSection = DocSection(
        id: "getting-started",
        title: "Getting Started",
        symbolName: "sparkles",
        articles: [
            overviewArticle,
            quickStartArticle,
            workspaceScannerArticle
        ]
    )

    private static let overviewArticle = DocArticle(
        id: "overview",
        sectionID: "getting-started",
        title: "Welcome to Khairun",
        summary: "Manage, launch, monitor, and orchestrate all your local development servers from a single native macOS app.",
        kind: .overview,
        symbolName: "doc.richtext",
        keywords: ["welcome", "introduction", "overview", "architecture", "storage", "tech stack", "macos"],
        blocks: [
            .paragraph("Khairun is a native macOS application (macOS 13+) built for developers who run multiple local servers, microservices, frontend bundlers, and background workers every day—without juggling dozens of terminal tabs or keeping heavy IDEs open."),
            .heading(id: "core-capabilities", level: 2, text: "Core Capabilities"),
            .bulletList([
                "**Process Group Isolation (`posix_spawn` + PTY + `killpg`):** Every project runs inside an interactive login shell (`/bin/zsh -l -i -c`) with its own process group, ensuring child processes (`node`, `vite`, `go`, `cargo`, `python`, etc.) terminate cleanly with zero left-behind orphans.",
                "**Menu Bar + Main Window + Quick Switcher:** Start, stop, restart, or jump to logs from the main window, the Menu Bar popover, or the global Spotlight-style Quick Switcher (`⌃⌥Space`).",
                "**Visual DAG Orchestration:** Group related microservices into profiles with an interactive dependency graph so databases, APIs, and frontends boot in topological order as upstream readiness probes pass.",
                "**High-Performance Interactive Logs:** `NSTextView`-backed terminal viewer supporting ANSI colors, a 5,000-line ring buffer, instant Regex search, and direct interactive PTY input.",
                "**Portable `khairun.json` Configs:** Share sanitized run configurations with your team right inside Git repositories while keeping local secrets and paths private.",
                "**macOS Automation:** First-class support for Apple Shortcuts, Siri, and the `khairun://` URL scheme."
            ]),
            .heading(id: "supported-stacks", level: 2, text: "Recognized Tech Stacks"),
            .paragraph("Khairun automatically recognizes and displays stack badges for **27+ frameworks and runtimes**, including Next.js, Vite, Astro, Nuxt, Vue, Svelte, Angular, React, React Native, Expo, NestJS, Node.js, TypeScript, Go, Rust, Django, FastAPI, Python, Flutter, Swift, Laravel, PHP, Ruby, Java, Docker Compose, Makefile, and custom Shell scripts."),
            .heading(id: "local-storage", level: 2, text: "Where Data Is Stored"),
            .paragraph("Khairun stores all configuration locally on your Mac using atomic JSON writes—no cloud account or external database is required:"),
            .table(
                headers: ["File / Location", "Purpose"],
                rows: [
                    ["`~/Library/Application Support/Khairun/projects.json`", "Saved projects, run configurations, tags, and environment overrides."],
                    ["`~/Library/Application Support/Khairun/groups.json`", "Project groups, DAG dependency edges, start delays, and canvas node positions."],
                    ["`~/Library/Application Support/Khairun/running_pids.json`", "Active PID/PGID registry used to detect and recover orphan processes after an unexpected quit."],
                    ["`UserDefaults` (`com.khairdevstudio.Khairun`)", "Preferred editor, preferred terminal, Dock visibility mode, global hotkey preset, and trusted `khairun.json` folders."]
                ]
            ),
            .callout(
                kind: .note,
                title: "App Sandbox & Local Access",
                body: "Khairun runs outside the macOS App Sandbox so it can inspect arbitrary workspace directories, read your shell `PATH`, bind local healthcheck sockets, and spawn developer toolchains freely."
            ),
            .topicLinks(
                title: "Next Steps",
                articleIDs: ["quick-start", "workspace-scanner", "projects-run-configs"]
            )
        ]
    )

    private static let quickStartArticle = DocArticle(
        id: "quick-start",
        sectionID: "getting-started",
        title: "Quick Start Guide",
        summary: "Add your first project, launch a local server, inspect real-time logs, and open workspace shortcuts in under a minute.",
        kind: .guide,
        symbolName: "play.circle",
        keywords: ["quick start", "tutorial", "first project", "add project", "pin", "tags", "browser", "editor"],
        blocks: [
            .heading(id: "create-first-project", level: 2, text: "Add & Launch Your First Project"),
            .numberedSteps([
                DocStep(
                    title: "Click Add Project (⌘N)",
                    detail: "Press `⌘N` or click the **+** button in the main window toolbar to open the project configuration sheet."
                ),
                DocStep(
                    title: "Choose Your Project Folder",
                    detail: "Click **Browse…** and select a local project directory. Khairun immediately inspects the folder and auto-fills the project name, runner mode, start command, and suggested port."
                ),
                DocStep(
                    title: "Review Command & Port",
                    detail: "Adjust the script or shell command, optional port (for example `3000` or `5173`), and toggle **Open Browser on Ready** if desired, then click **Save**."
                ),
                DocStep(
                    title: "Start the Server (⌘R)",
                    detail: "Select the project in the sidebar and click **Start** (or press `⌘R`). The status badge transitions from **Starting** to **Running** as soon as the readiness check succeeds."
                )
            ]),
            .heading(id: "workspace-actions", level: 2, text: "One-Click Workspace Actions"),
            .paragraph("From the project detail header (or context menus), you can jump straight into your daily tools:"),
            .bulletList([
                "**Open in Browser (`⌘O`):** Opens `http://localhost:<activePort>` or your custom Browser URL template.",
                "**Open in Editor:** Launches the project folder in your preferred IDE (VS Code, Cursor, Zed, Windsurf, Antigravity, WebStorm, IntelliJ IDEA, or Xcode).",
                "**Open in Terminal:** Opens a new terminal session rooted at the project path (Terminal, iTerm2, Ghostty, Warp, or Kitty).",
                "**Reveal in Finder:** Opens the project directory in macOS Finder."
            ]),
            .heading(id: "organizing-sidebar", level: 2, text: "Organizing the Sidebar"),
            .paragraph("As your workspace grows, use sidebar filters and metadata to keep key services within reach:"),
            .bulletList([
                "**Pin Projects:** Right-click any project and choose **Pin Project** to keep it anchored at the top of the list.",
                "**Tags & Search:** Add tags (such as `frontend`, `api`, `client-a`) in the project form. The sidebar search bar matches project names, paths, commands, active ports, and tags.",
                "**Status Filters:** Switch between **All**, **Running**, **Crashed**, and **Pinned** pills above the project list.",
                "**Drag Reordering:** Drag projects up or down (or use **Move Up** / **Move Down** in the context menu) when no active filter is applied."
            ]),
            .topicLinks(
                title: "See Also",
                articleIDs: ["workspace-scanner", "projects-run-configs", "keyboard-shortcuts"]
            )
        ]
    )

    private static let workspaceScannerArticle = DocArticle(
        id: "workspace-scanner",
        sectionID: "getting-started",
        title: "Workspace Scanner & Auto-Detection",
        summary: "Bulk-import an entire workspace or monorepo and learn how Khairun detects package managers, scripts, and ports.",
        kind: .guide,
        symbolName: "doc.text.magnifyingglass",
        keywords: ["scan workspace", "monorepo", "auto detect", "package.json", "pnpm", "yarn", "bun", "npm", "go.mod", "cargo", "docker"],
        blocks: [
            .paragraph("Instead of adding projects one by one, click **Scan Workspace** (the magnifying-glass document icon in the toolbar) and select a parent folder such as `~/Projects` or a monorepo root."),
            .heading(id: "how-scanning-works", level: 2, text: "How Workspace Scanning Works"),
            .bulletList([
                "Scans immediate project folders as well as common monorepo workspaces (`apps/*`, `packages/*`, `services/*`).",
                "Reads portable `khairun.json` or `.khairun.json` files first when present in a repository.",
                "Falls back to heuristic manifest detection (`package.json`, `go.mod`, `Cargo.toml`, `manage.py`, Docker Compose, `Makefile`).",
                "Automatically marks projects that are already registered in Khairun (matched by canonical path and command) so you never import duplicates by mistake."
            ]),
            .heading(id: "detection-priority", level: 2, text: "Auto-Detection Priority Rules"),
            .paragraph("When inspecting a folder without a `khairun.json` file, `ProjectDetector` evaluates manifests in the following order:"),
            .table(
                headers: ["Manifest / File", "Detected Command", "Default Port Hint"],
                rows: [
                    ["`khairun.json` / `.khairun.json`", "All configurations defined in the schema", "Defined per entry"],
                    ["`package.json`", "Lockfile PM (`pnpm` / `yarn` / `bun` / `npm`) + `dev` → `start` → `serve`", "Framework-aware (e.g. `3000`, `5173`, `4321`, `8081`)"],
                    ["`go.mod`", "`go run .`", "`8080`"],
                    ["`Cargo.toml`", "`cargo run`", "`8080`"],
                    ["`manage.py`", "`python3 manage.py runserver`", "`8000`"],
                    ["`docker-compose.yml` / `compose.yml`", "`docker compose up`", "Detected from port mappings when available"],
                    ["`Makefile`", "`make dev` / `make run` / `make serve`", "—"]
                ]
            ),
            .callout(
                kind: .tip,
                title: "Lockfile-Aware Package Manager Selection",
                body: "For Node.js repositories, Khairun checks `pnpm-lock.yaml`, `yarn.lock`, `bun.lockb` / `bun.lock`, and `package-lock.json` (plus the `packageManager` field in `package.json`) so the generated run configuration uses the exact package manager your repo expects."
            ),
            .topicLinks(
                title: "See Also",
                articleIDs: ["khairun-json", "projects-run-configs"]
            )
        ]
    )

    // MARK: - 2. Projects & Run Configurations

    private static let projectsAndConfigsSection = DocSection(
        id: "projects-configs",
        title: "Projects & Run Configurations",
        symbolName: "terminal",
        articles: [
            runConfigurationsArticle,
            envVariablesArticle,
            beforeLaunchTasksArticle,
            readinessProbesArticle,
            autoRestartArticle
        ]
    )

    private static let runConfigurationsArticle = DocArticle(
        id: "projects-run-configs",
        sectionID: "projects-configs",
        title: "Run Configurations",
        summary: "Configure structured Node.js package scripts or arbitrary shell commands with custom arguments, runtime paths, and browser URLs.",
        kind: .guide,
        symbolName: "gearshape.2",
        keywords: ["runnerType", "nodeScript", "shell command", "arguments", "NODE_OPTIONS", "browserURL", "autoStart", "port"],
        blocks: [
            .paragraph("Each project in Khairun is backed by a rich, IDE-grade run configuration. You can choose between two execution modes depending on your stack."),
            .heading(id: "runner-types", level: 2, text: "Runner Types"),
            .table(
                headers: ["Mode", "Best For", "Configurable Fields"],
                rows: [
                    ["**Node / Package Script**", "Next.js, Vite, NestJS, Astro, Expo, Nuxt, npm/pnpm/yarn/bun workspaces", "Package Manager (`npm`, `pnpm`, `yarn`, `bun`, or custom path), Subcommand (`run`, `exec`, `dlx`), Script picker from `package.json`, Extra Arguments, Node Runtime path, and `NODE_OPTIONS`."],
                    ["**Shell Command**", "Go, Rust, Python, Docker Compose, Swift, Ruby, PHP, Makefile, or multi-tool scripts", "Full zsh command line plus optional appended Arguments."]
                ]
            ),
            .callout(
                kind: .note,
                title: "Automatic npm `--` Argument Forwarding",
                body: "When running in **Node / Package Script** mode with `npm run`, Khairun automatically inserts `--` before extra arguments (for example `npm run dev -- --port 3001`) so flags are forwarded cleanly to the underlying script."
            ),
            .heading(id: "ports-and-browser", level: 2, text: "Port Detection & Custom Browser URL"),
            .paragraph("You can specify an expected **Port** (such as `3000`) or leave it blank and let Khairun detect the active listening port dynamically from log output and child socket inspection."),
            .bulletList([
                "**Custom Browser URL:** Override the default `http://localhost:<port>` URL with any path or local domain. Use the `{PORT}` placeholder (for example `http://localhost:{PORT}/admin` or `https://app.local:{PORT}`) to inject the resolved port dynamically.",
                "**Open Browser on Ready:** When enabled, Khairun automatically opens the resolved URL in your default browser the moment the project's readiness probe transitions to **Running**.",
                "**Auto-Start on App Launch:** Enable **Auto-Start** on critical services so they boot automatically whenever Khairun launches."
            ]),
            .codeBlock(
                language: "text",
                title: "Browser URL Template Examples",
                code: """
                http://localhost:{PORT}
                http://localhost:{PORT}/api/docs
                http://127.0.0.1:{PORT}/graphql
                """
            ),
            .topicLinks(
                title: "See Also",
                articleIDs: ["env-variables", "before-launch-tasks", "readiness-probes"]
            )
        ]
    )

    private static let envVariablesArticle = DocArticle(
        id: "env-variables",
        sectionID: "projects-configs",
        title: "Environment Variables & .env Files",
        summary: "Layer `.env` files with per-project environment variable overrides and Understand variable precedence.",
        kind: .guide,
        symbolName: "list.bullet.rectangle",
        keywords: ["env", "dotenv", ".env", ".env.local", "environment variables", "PATH", "secrets", "precedence"],
        blocks: [
            .paragraph("Khairun makes it easy to test different environment configurations without modifying files tracked by Git or cluttering your global shell profile."),
            .heading(id: "dotenv-files", level: 2, text: "Loading `.env` Files"),
            .paragraph("In the **Environment** section of the project editor, you can attach one or more `.env` files (relative to the project directory, such as `.env` followed by `.env.local`)."),
            .bulletList([
                "Supports standard `KEY=VALUE` syntax, `#` comments, `export KEY=VALUE` prefixes, single-quoted literals, and double-quoted strings with escape sequences (`\\n`, `\\t`, `\\\"`).",
                "Files are evaluated in list order: later files in the list override keys defined in earlier files."
            ]),
            .heading(id: "precedence-order", level: 2, text: "Environment Precedence Order"),
            .paragraph("When spawning a project process, environment variables are merged from lowest to highest priority:"),
            .numberedSteps([
                DocStep(
                    title: "1. Interactive Login Shell Environment",
                    detail: "Variables exported by `/bin/zsh -l -i` (including `~/.zprofile` and `~/.zshrc`)."
                ),
                DocStep(
                    title: "2. Attached `.env` Files (in top-to-bottom order)",
                    detail: "Parsed by `DotEnvParser` right before each launch so edits to `.env` take effect on the next Start or Restart."
                ),
                DocStep(
                    title: "3. Project Environment Table Overrides",
                    detail: "Explicit key-value pairs defined in the project form (plus `NODE_OPTIONS` and custom Node runtime `PATH` prepending when configured)."
                )
            ]),
            .callout(
                kind: .important,
                title: "Secret Protection During Export",
                body: "When exporting a project to `khairun.json`, Khairun automatically filters out sensitive keys matching patterns like `SECRET`, `TOKEN`, `PASSWORD`, `API_KEY`, `PRIVATE_KEY`, or `AUTH` so credentials are never accidentally committed."
            ),
            .topicLinks(
                title: "See Also",
                articleIDs: ["projects-run-configs", "khairun-json", "troubleshooting"]
            )
        ]
    )

    private static let beforeLaunchTasksArticle = DocArticle(
        id: "before-launch-tasks",
        sectionID: "projects-configs",
        title: "Before-Launch Tasks",
        summary: "Run sequential pre-flight shell commands—such as Docker containers, Prisma/SQL migrations, or code generation—before the main server starts.",
        kind: .guide,
        symbolName: "checklist",
        keywords: ["before launch", "pre-launch", "migrations", "codegen", "docker compose up", "prisma", "hooks"],
        blocks: [
            .paragraph("Many services require preparatory steps before their main dev server can boot—for example starting a Postgres container, generating GraphQL/OpenAPI types, or building a shared workspace package."),
            .heading(id: "execution-lifecycle", level: 2, text: "How Before-Launch Tasks Execute"),
            .bulletList([
                "**Sequential Execution:** Enabled tasks run one after another in top-to-bottom order inside the project's working directory with the same merged environment variables.",
                "**Unified Log Output:** Output from each task streams directly into the project's log console so you can watch migration or build progress live.",
                "**Fail-Fast Safety:** If any enabled Before-Launch task exits with a non-zero status code, Khairun aborts launching the main command and marks the session as crashed so you immediately see which prerequisite failed.",
                "**Quick Toggle:** Individual tasks can be toggled on or off without deleting them—ideal when you only occasionally need a clean build step."
            ]),
            .codeBlock(
                language: "zsh",
                title: "Common Before-Launch Task Examples",
                code: """
                # 1. Ensure local Redis & Postgres containers are up
                docker compose up -d postgres redis

                # 2. Apply pending Prisma / database migrations
                npx prisma migrate deploy

                # 3. Build shared monorepo types
                pnpm --filter @acme/shared build
                """
            ),
            .topicLinks(
                title: "See Also",
                articleIDs: ["projects-run-configs", "readiness-probes", "dag-canvas"]
            )
        ]
    )

    private static let readinessProbesArticle = DocArticle(
        id: "readiness-probes",
        sectionID: "projects-configs",
        title: "Readiness Probes & Healthchecks",
        summary: "Control exactly when a starting server transitions to Running, opens the browser, and unlocks dependent services in a DAG group.",
        kind: .guide,
        symbolName: "heart.text.square",
        keywords: ["readiness probe", "healthcheck", "tcpPort", "http", "logRegex", "starting", "running", "DAG"],
        blocks: [
            .paragraph("A process having a PID does not always mean the server is ready to accept traffic. Khairun keeps newly spawned services in the **Starting** state until their configured **Readiness Probe** passes."),
            .heading(id: "probe-strategies", level: 2, text: "Available Probe Strategies"),
            .table(
                headers: ["Strategy", "How It Works", "When to Use"],
                rows: [
                    ["**TCP Port (Default)**", "Polls until the configured or auto-detected TCP port is actively listening (or transitions immediately if no port is configured).", "Standard web servers, Vite, Next.js, Go, Rails, and FastAPI services."],
                    ["**HTTP Healthcheck**", "Sends HTTP `GET` requests to a relative path (e.g. `/health`) or full URL (`http://localhost:{PORT}/ready`) until the status code falls within `[expectedStatusMin, expectedStatusMax]` (default `200–399`).", "APIs that bind their socket early while still warming up database pools or caches."],
                    ["**Log Pattern (Regex)**", "Evaluates a regular expression against each incoming plain-text log line (after stripping ANSI codes) and marks the service ready on the first match.", "Workers, CLI watchers, Docker Compose stacks, or compilers without a dedicated HTTP port."]
                ]
            ),
            .heading(id: "why-readiness-matters", level: 2, text: "What Readiness Unlocks"),
            .bulletList([
                "**DAG Group Orchestration:** Downstream services connected in a Project Group wait for upstream dependencies to reach **Running** before starting.",
                "**Open Browser on Ready:** Prevents browser \"Connection Refused\" tabs by waiting until the server actually answers.",
                "**Accurate Status Badges:** Menu Bar and sidebar indicators clearly distinguish warming-up processes (**Starting**) from healthy ones (**Running**)."
            ]),
            .codeBlock(
                language: "regex",
                title: "Useful Log Regex Readiness Patterns",
                code: """
                # Vite / Next.js / Astro
                (ready in|Local:\\s+http)

                # Webpack / NestJS
                Nest application successfully started

                # Background queue worker
                Worker listening for jobs
                """
            ),
            .topicLinks(
                title: "See Also",
                articleIDs: ["dag-canvas", "auto-restart", "khairun-json"]
            )
        ]
    )

    private static let autoRestartArticle = DocArticle(
        id: "auto-restart",
        sectionID: "projects-configs",
        title: "Auto-Restart Policy & Crash Recovery",
        summary: "Automatically recover from unexpected crashes with exponential backoff, macOS crash alerts, and orphan process detection.",
        kind: .guide,
        symbolName: "arrow.clockwise.circle",
        keywords: ["auto restart", "exponential backoff", "crash", "notifications", "orphan processes", "re-attach", "PIDRegistry"],
        blocks: [
            .paragraph("Local dev servers occasionally crash due to transient database disconnects, out-of-memory spikes, or broken hot-reload states. Khairun provides configurable self-healing without risking infinite tight crash loops."),
            .heading(id: "exponential-backoff", level: 2, text: "Auto-Restart with Exponential Backoff"),
            .paragraph("When **Auto-Restart on Crash** is enabled for a project and the process exits unexpectedly with a non-zero code (not stopped manually by you):"),
            .keyValueList([
                DocKeyValue(key: "Max Retries (`1–20`)", value: "Maximum consecutive restart attempts before leaving the project in the **Crashed** state (default: `3`)."),
                DocKeyValue(key: "Base Delay (`0.5s–30s`)", value: "Initial wait before attempt #1 (default: `2.0s`). Subsequent attempts double exponentially (`base × 2^(attempt-1)`), capped at `30s`."),
                DocKeyValue(key: "Stable Reset Window (`≥ 5s`)", value: "Once the server stays healthy continuously for this duration (default: `60s`), the retry counter resets back to `0`.")
            ]),
            .heading(id: "crash-notifications", level: 2, text: "macOS Crash Notifications"),
            .paragraph("Whenever a managed process terminates with a non-zero exit status, Khairun posts a native macOS notification (`UserNotifications`) showing the project name and exit code—so you know immediately even when working fullscreen in your editor or browser."),
            .heading(id: "orphan-recovery", level: 2, text: "Orphan Process Recovery on Launch"),
            .paragraph("Khairun persists active PIDs and process group IDs (`PGID`) in `running_pids.json`. If Khairun itself is force-quit or your Mac loses power, the next launch verifies whether any previously tracked processes are still alive (validating PID start times to avoid PID-reuse false positives) and offers an inline recovery banner:"),
            .bulletList([
                "**Re-attach:** Reconnects monitoring to the still-running process.",
                "**Stop All:** Cleanly terminates leftover process groups (`SIGTERM` → `SIGKILL` fallback).",
                "**Dismiss:** Clears stale entries without touching the processes."
            ]),
            .topicLinks(
                title: "See Also",
                articleIDs: ["readiness-probes", "troubleshooting"]
            )
        ]
    )

    // MARK: - 3. Groups, DAG & Monitoring

    private static let groupsAndDAGSection = DocSection(
        id: "groups-dag",
        title: "Groups, DAG & Monitoring",
        symbolName: "point.3.connected.trianglepath.dotted",
        articles: [
            projectGroupsArticle,
            dagCanvasArticle,
            groupLogsMetricsArticle
        ]
    )

    private static let projectGroupsArticle = DocArticle(
        id: "project-groups",
        sectionID: "groups-dag",
        title: "Project Groups & Profiles",
        summary: "Bundle full-stack workspaces into reusable profiles that start and stop together with a single click.",
        kind: .guide,
        symbolName: "folder",
        keywords: ["groups", "profiles", "multi-project", "start delay", "full stack", "microservices"],
        blocks: [
            .paragraph("A **Project Group** (or Profile) lets you combine multiple projects—for example `Auth API`, `Core Backend`, `Worker`, and `Web Dashboard`—into one logical unit."),
            .heading(id: "creating-a-group", level: 2, text: "Creating & Running a Group"),
            .numberedSteps([
                DocStep(
                    title: "Click Add Group in the Toolbar",
                    detail: "Click the folder-plus button in the main window toolbar (available once you have at least one project)."
                ),
                DocStep(
                    title: "Select Member Projects & Start Delay",
                    detail: "Give the profile a clear name (such as `Full Stack E-Commerce`), check the projects to include, and optionally set a **Start Delay (seconds)** between launch waves."
                ),
                DocStep(
                    title: "Start or Stop the Entire Stack",
                    detail: "Select the group under **Groups / Profiles** in the sidebar and press `⌘R` to start all members, or `⌘.` to stop them. You can also control groups from the Menu Bar, Quick Switcher, or Apple Shortcuts."
                )
            ]),
            .callout(
                kind: .tip,
                title: "Shared Projects Across Multiple Profiles",
                body: "A single project (such as a shared `Auth Service` or `Docker Infrastructure` project) can belong to multiple groups at once. If a member project is already running when you start a group, Khairun recognizes it as active and proceeds smoothly."
            ),
            .topicLinks(
                title: "See Also",
                articleIDs: ["dag-canvas", "group-logs-metrics", "url-scheme-shortcuts"]
            )
        ]
    )

    private static let dagCanvasArticle = DocArticle(
        id: "dag-canvas",
        sectionID: "groups-dag",
        title: "Visual Dependency Graph (DAG)",
        summary: "Design directed dependency graphs on an interactive canvas so services boot in topological waves as upstream dependencies become ready.",
        kind: .guide,
        symbolName: "arrow.triangle.branch",
        keywords: ["DAG", "dependency graph", "canvas", "nodes", "connections", "edges", "topological", "cycle detection", "auto-layout"],
        blocks: [
            .paragraph("Inside every Group Detail view, Khairun provides an interactive **Dependency Graph Canvas** (`GroupGraphCanvasView`) for visually modeling startup dependencies between services."),
            .heading(id: "working-with-canvas", level: 2, text: "Building Your Dependency Graph"),
            .bulletList([
                "**Position Nodes:** Drag project cards anywhere on the canvas; coordinates are saved automatically per group.",
                "**Connect Dependencies (`A → B`):** Drag from the output port on the right edge of an upstream project (for example `Postgres / Docker`) to the input port on the left edge of a dependent project (for example `API Server`).",
                "**Automatic Cycle Prevention:** Khairun validates every proposed edge using breadth-first graph traversal (`wouldCreateCycle`) and blocks self-loops, duplicate edges, or any connection that would create a circular dependency.",
                "**Delete Connections:** Click or right-click an edge between two nodes to remove the dependency.",
                "**Auto-Layout:** Click **Auto Layout** to automatically arrange all nodes neatly into left-to-right topological columns."
            ]),
            .heading(id: "topological-execution", level: 2, text: "How Topological Waves Execute"),
            .paragraph("When you start a group:"),
            .numberedSteps([
                DocStep(
                    title: "Wave Computation",
                    detail: "Khairun computes topological execution levels (`executionLevels()`) using Kahn's in-degree algorithm. If no edges exist, projects run sequentially in their group order."
                ),
                DocStep(
                    title: "Parallel Root Launch",
                    detail: "All root nodes (in-degree `0`, i.e., services with no upstream prerequisites) start first."
                ),
                DocStep(
                    title: "Readiness-Gated Downstream Waves",
                    detail: "Dependent nodes wait until their upstream parent projects transition to **Running** (passing their Readiness Probes) plus any configured `startDelaySeconds` before launching."
                )
            ]),
            .topicLinks(
                title: "See Also",
                articleIDs: ["project-groups", "readiness-probes", "group-logs-metrics"]
            )
        ]
    )

    private static let groupLogsMetricsArticle = DocArticle(
        id: "group-logs-metrics",
        sectionID: "groups-dag",
        title: "Combined Logs & Resource Metrics",
        summary: "Inspect interleaved logs across an entire microservice group and monitor live CPU, RAM, and Git branch indicators.",
        kind: .guide,
        symbolName: "waveform.path.ecg",
        keywords: ["combined logs", "interleaved logs", "metrics", "CPU", "RAM", "memory", "Git branch", "monitoring"],
        blocks: [
            .heading(id: "combined-group-logs", level: 2, text: "Combined Group Log Stream"),
            .paragraph("Switching to the **Combined Logs** view inside a Project Group merges real-time log output from every member project into a single chronological console:"),
            .bulletList([
                "Each line is prefixed with a color-coded `[Project Name]` badge so you can trace cross-service requests from frontend to backend in one view.",
                "Filter the stream to a specific member service or by log severity level (**All**, **Errors**, **Warnings**).",
                "Supports full text/Regex search (`⌘F`) and one-click clear (`⌘K`)."
            ]),
            .heading(id: "live-resource-metrics", level: 2, text: "CPU & Memory Process Metrics"),
            .paragraph("While a project is active, `ProcessMetricsMonitor` samples the entire process group tree (`pgid`) so child workers are accounted for accurately:"),
            .bulletList([
                "**CPU Usage (`%`):** Aggregated CPU utilization across the shell and all spawned child processes.",
                "**Memory Footprint (RAM):** Resident memory (`RSS`) formatted in MB or GB so runaway memory leaks in `node` or compiler watchers stand out immediately."
            ]),
            .heading(id: "git-branch-watcher", level: 2, text: "Live Git Branch Badges"),
            .paragraph("`GitRepositoryWatcher` monitors `.git/HEAD` for each registered project (including Git worktrees and monorepo subdirectories) and displays the active branch name directly in the sidebar, project header, and Quick Switcher—updating automatically whenever you `git checkout` or `git switch`."),
            .topicLinks(
                title: "See Also",
                articleIDs: ["project-groups", "log-viewer-pty", "log-search-filtering"]
            )
        ]
    )

    // MARK: - 4. Interactive Logs & Terminal

    private static let logsAndTerminalSection = DocSection(
        id: "logs-terminal",
        title: "Interactive Logs & Terminal",
        symbolName: "apple.terminal",
        articles: [
            logViewerPTYArticle,
            logSearchFilteringArticle
        ]
    )

    private static let logViewerPTYArticle = DocArticle(
        id: "log-viewer-pty",
        sectionID: "logs-terminal",
        title: "Real-Time Logs & Interactive PTY",
        summary: "Stream ANSI-colored logs at high speed and send raw interactive keystrokes or stdin commands directly to running tools.",
        kind: .guide,
        symbolName: "text.alignleft",
        keywords: ["PTY", "pseudo-terminal", "interactive", "stdin", "ANSI", "colors", "Ctrl+C", "SIGINT", "Expo", "Vite", "ring buffer"],
        blocks: [
            .paragraph("Unlike basic process wrappers that pipe read-only stdout, Khairun attaches processes to a real **pseudo-terminal (PTY)**. Tools like Vite, Next.js, Expo / Metro, Cargo, and Docker detect a true TTY—preserving rich ANSI color output and interactive keyboard shortcuts."),
            .heading(id: "high-performance-rendering", level: 2, text: "High-Performance Log Engine"),
            .bulletList([
                "**5,000-Line Ring Buffer:** Keeps memory usage constant and UI responsiveness crisp even during heavy build bursts or verbose request logging.",
                "**Full ANSI SGR Styling:** Preserves 16-color, 256-color, TrueColor RGB, bold, dim, and underline terminal formatting.",
                "**Smart Auto-Scroll:** Automatically follows new output at the bottom, pauses the moment you scroll up to inspect a stack trace, and provides a one-click **Resume Auto-Scroll** button to jump back to live tailing.",
                "**Dynamic PTY Resize (`TIOCSWINSZ`):** Automatically updates terminal column/row dimensions as you resize the window so CLI tables and progress bars wrap cleanly."
            ]),
            .heading(id: "interactive-input", level: 2, text: "Sending Interactive Input"),
            .paragraph("When a project is active, you have two ways to interact with its terminal:"),
            .numberedSteps([
                DocStep(
                    title: "Direct Raw Keystrokes (Click Terminal Canvas)",
                    detail: "Click directly inside the log view—the status pill highlights green (**Interactive**). Single-key shortcuts like `r` (reload in Expo/Vite), `i` (open iOS simulator), `a` (open Android), `u` (show URLs), arrow keys, or `y/n` prompts are sent straight to the PTY."
                ),
                DocStep(
                    title: "Line Input Bar & Ctrl+C",
                    detail: "Use the bottom input field to type a full line command and press **Return** (or click **Send**), or click **Ctrl+C** to send `SIGINT` directly to the foreground terminal session."
                )
            ]),
            .topicLinks(
                title: "See Also",
                articleIDs: ["log-search-filtering", "group-logs-metrics"]
            )
        ]
    )

    private static let logSearchFilteringArticle = DocArticle(
        id: "log-search-filtering",
        sectionID: "logs-terminal",
        title: "Search, Regex & Level Filtering",
        summary: "Pinpoint errors and trace requests across thousands of log lines using instant search, regular expressions, and severity filters.",
        kind: .guide,
        symbolName: "magnifyingglass",
        keywords: ["search logs", "regex", "filter", "errors", "warnings", "Cmd+F", "Cmd+G", "Cmd+K", "clear", "copy"],
        blocks: [
            .heading(id: "finding-in-logs", level: 2, text: "Searching & Navigating Matches"),
            .paragraph("Press `⌘F` (or click the magnifying glass button in the log toolbar) to open the inline search bar:"),
            .bulletList([
                "**Instant Highlighting:** Every match is highlighted across the buffer with the active match emphasized and scrolled into view.",
                "**Next / Previous Match:** Press `⌘G` for next match and `⇧⌘G` for previous match.",
                "**Regular Expressions (`.*`):** Toggle Regex mode to match complex patterns such as HTTP status codes (`\\b5\\d{2}\\b`), UUIDs, or timestamps. Invalid regex syntax displays a helpful inline indicator.",
                "**Only Matching Lines:** Enable the filter toggle to temporarily hide non-matching lines and view a condensed summary of hits.",
                "**Dismiss Search:** Press `Esc` to close the search bar and restore full view."
            ]),
            .heading(id: "level-filters-actions", level: 2, text: "Severity Filters, Copy & Clear"),
            .table(
                headers: ["Control / Shortcut", "Action"],
                rows: [
                    ["**Level Picker (`All` / `Errors` / `Warnings`)**", "Filters log entries by detected severity patterns without discarding buffered lines."],
                    ["**Copy Logs**", "Copies all currently visible (or filtered) plain-text log lines to the macOS clipboard."],
                    ["**Clear Logs (`⌘K`)**", "Clears the current session's in-memory log buffer for a fresh screen."]
                ]
            ),
            .topicLinks(
                title: "See Also",
                articleIDs: ["log-viewer-pty", "keyboard-shortcuts"]
            )
        ]
    )

    // MARK: - 5. Portable Repository Config

    private static let portableConfigSection = DocSection(
        id: "portable-config",
        title: "Portable Repository Config",
        symbolName: "curlybraces",
        articles: [
            khairunJSONArticle
        ]
    )

    private static let khairunJSONArticle = DocArticle(
        id: "khairun-json",
        sectionID: "portable-config",
        title: "khairun.json Schema Reference",
        summary: "Commit portable, team-wide run configurations directly into your repository using `khairun.json` (Schema v1).",
        kind: .reference,
        symbolName: "doc.badge.gearshape",
        keywords: ["khairun.json", ".khairun.json", "schema", "schemaVersion", "portable config", "import", "export", "trusted folders", "team"],
        blocks: [
            .paragraph("`khairun.json` (or hidden `.khairun.json`) lets teams check standardized run configurations into version control so every developer can import ready-to-run services—complete with ports, healthchecks, `.env` file links, and before-launch hooks—in seconds."),
            .heading(id: "file-limits-discovery", level: 2, text: "File Discovery & Constraints"),
            .bulletList([
                "**Supported Filenames:** `khairun.json` (primary) and `.khairun.json` (fallback).",
                "**Schema Version:** `schemaVersion: 1`.",
                "**Safety Limits:** Maximum file size `256 KB` and up to `20` configurations per file.",
                "**Working Directory Sandboxing:** Relative `cwd` paths are validated to stay inside the repository root containing `khairun.json` (directory traversal outside the root is rejected)."
            ]),
            .heading(id: "example-file", level: 2, text: "Complete `khairun.json` Example"),
            .codeBlock(
                language: "json",
                title: "khairun.json",
                code: """
                {
                  "schemaVersion": 1,
                  "configurations": [
                    {
                      "name": "Web App",
                      "type": "nodeScript",
                      "cwd": "apps/web",
                      "node": {
                        "packageManager": "pnpm",
                        "command": "run",
                        "script": "dev",
                        "options": "--max-old-space-size=4096"
                      },
                      "arguments": "--port 3000",
                      "port": 3000,
                      "env": {
                        "NEXT_TELEMETRY_DISABLED": "1"
                      },
                      "envFiles": [".env", ".env.local"],
                      "browser": {
                        "url": "http://localhost:{PORT}",
                        "openOnReady": true
                      },
                      "healthcheck": {
                        "kind": "http",
                        "httpPathOrURL": "/api/health",
                        "expectedStatusMin": 200,
                        "expectedStatusMax": 299,
                        "logPattern": ""
                      }
                    },
                    {
                      "name": "Core API",
                      "type": "custom",
                      "cwd": "services/api",
                      "command": "go run ./cmd/server",
                      "port": 8080,
                      "beforeLaunch": [
                        {
                          "title": "Start Postgres & Redis",
                          "command": "docker compose up -d postgres redis"
                        }
                      ],
                      "autoRestart": {
                        "isEnabled": true,
                        "maxRetries": 3,
                        "baseDelaySeconds": 2.0,
                        "stableResetSeconds": 60.0
                      }
                    }
                  ]
                }
                """
            ),
            .heading(id: "field-reference", level: 2, text: "Configuration Entry Field Reference"),
            .table(
                headers: ["Field", "Type", "Description"],
                rows: [
                    ["`name`", "`String` (Required)", "Unique display name of the run configuration entry within the file."],
                    ["`type`", "`\"nodeScript\" | \"custom\"`", "Selects structured Node package manager execution or custom shell command mode."],
                    ["`cwd`", "`String?` (Default `\".\"`)", "Working directory relative to the folder containing `khairun.json`."],
                    ["`command`", "`String?`", "Shell command executed when `type` is `\"custom\"`."],
                    ["`node`", "`Object?`", "Node options when `type` is `\"nodeScript\"`: `packageManager`, `command` (`\"run\"`), `script`, and `options` (`NODE_OPTIONS`)."],
                    ["`arguments`", "`String?`", "Extra CLI arguments appended to the script or command."],
                    ["`port`", "`Int?`", "Expected TCP port (`1–65535`)."],
                    ["`env`", "`[String: String]?`", "Non-sensitive portable environment variables. Merged with local overrides on import."],
                    ["`envFiles`", "`[String]?`", "Relative `.env` file paths (absolute `/` or `~` paths are stripped on export)."],
                    ["`browser`", "`Object?`", "`url` (supports `{PORT}`) and `openOnReady` (`Bool`)."],
                    ["`beforeLaunch`", "`[Object]?`", "Ordered array of `{ title?, command, enabled? }` pre-launch tasks."],
                    ["`autoRestart`", "`Object?`", "`{ isEnabled, maxRetries, baseDelaySeconds, stableResetSeconds }`."],
                    ["`healthcheck`", "`Object?`", "Readiness probe `{ kind: \"tcpPort\" | \"http\" | \"logRegex\", httpPathOrURL, expectedStatusMin, expectedStatusMax, logPattern }`."]
                ]
            ),
            .heading(id: "import-export-security", level: 2, text: "Import, Export & Trusted Folders"),
            .bulletList([
                "**Import:** Click **Import from Folder** in the main toolbar (or use **Scan Workspace**) to preview entries and merge them while preserving local-only overrides (`autoStart`, `isPinned`, `tags`, `nodeRuntimePath`, and local secret env keys).",
                "**Sanitized Export:** Exporting from a project strips machine-specific fields and automatically excludes sensitive environment keys.",
                "**Trusted Config Folders:** Writing or syncing back to `khairun.json` asks for confirmation unless you grant permanent write permission for that repository folder (revocable anytime in **Settings → General → Repository Config Permissions**)."
            ]),
            .topicLinks(
                title: "See Also",
                articleIDs: ["workspace-scanner", "env-variables", "settings-preferences"]
            )
        ]
    )

    // MARK: - 6. Navigation & Automation

    private static let navigationAndAutomationSection = DocSection(
        id: "navigation-automation",
        title: "Navigation & Automation",
        symbolName: "command",
        articles: [
            menuBarDockArticle,
            quickSwitcherArticle,
            tailscaleFunnelArticle,
            urlSchemeShortcutsArticle
        ]
    )

    private static let menuBarDockArticle = DocArticle(
        id: "menubar-dock",
        sectionID: "navigation-automation",
        title: "Menu Bar & Smart Dock Modes",
        summary: "Control servers from the macOS Menu Bar popover and customize whether Khairun lives in the Dock, Menu Bar, or Smart mode.",
        kind: .guide,
        symbolName: "menubar.rectangle",
        keywords: ["menu bar", "popover", "dock", "smart dock", "menuBarOnly", "accessory", "background"],
        blocks: [
            .paragraph("Khairun always places a lightweight status icon in the macOS Menu Bar so your servers remain one click away even when all windows are closed."),
            .heading(id: "menubar-controls", level: 2, text: "Menu Bar Popover Controls"),
            .bulletList([
                "View at a glance which projects and groups are **Running**, **Starting**, or **Crashed**.",
                "**Start**, **Stop**, or **Open in Browser** for individual projects directly from the popover.",
                "Trigger **Stop All** to shut down every active dev server immediately.",
                "Open the Main Window or quit Khairun cleanly (automatically stopping all managed process groups before exit)."
            ]),
            .heading(id: "dock-visibility-modes", level: 2, text: "Dock Visibility Modes"),
            .paragraph("In **Settings → General → Appearance & Quick Switcher**, choose how Khairun appears in macOS `⌘Tab` and the Dock:"),
            .table(
                headers: ["Mode", "Behavior"],
                rows: [
                    ["**Dock & Menu Bar**", "Standard macOS app behavior—always visible in both the Dock/`⌘Tab` switcher and the Menu Bar."],
                    ["**Smart**", "Shows the Dock icon and menu bar whenever a regular window (Main Window, Settings, or Documentation) is open, and automatically hides the Dock icon when all windows are closed."],
                    ["**Menu Bar Only**", "Runs purely as a background Menu Bar utility (`NSApplication.ActivationPolicy.accessory`) with no Dock icon."]
                ]
            ),
            .topicLinks(
                title: "See Also",
                articleIDs: ["quick-switcher", "settings-preferences"]
            )
        ]
    )

    private static let quickSwitcherArticle = DocArticle(
        id: "quick-switcher",
        sectionID: "navigation-automation",
        title: "Quick Switcher Command Palette",
        summary: "Toggle a floating Spotlight-style command palette from anywhere in macOS to start, restart, or open projects without leaving your keyboard.",
        kind: .guide,
        symbolName: "bolt.horizontal.circle",
        keywords: ["quick switcher", "command palette", "spotlight", "global hotkey", "Ctrl+Option+Space", "Cmd+Shift+K", "fuzzy search"],
        blocks: [
            .paragraph("The **Quick Switcher** is a floating, non-intrusive command palette (`NSPanel`) that appears over any fullscreen or desktop Space when you press your global hotkey (default `⌃⌥Space`)."),
            .heading(id: "hotkey-presets", level: 2, text: "Global Hotkey Presets"),
            .paragraph("You can enable, disable, or change the global shortcut in **Settings → General**:"),
            .bulletList([
                "`⌃⌥Space` (Control + Option + Space) — **Default**",
                "`⌘⇧K` (Command + Shift + K)",
                "`⌥Space` (Option + Space)",
                "`⌃⌘R` (Control + Command + R)"
            ]),
            .heading(id: "in-palette-shortcuts", level: 2, text: "In-Palette Keyboard Actions"),
            .paragraph("Type to filter projects and groups by name, tag, port, Git branch, or status, then trigger instant actions on the highlighted row:"),
            .table(
                headers: ["Key", "Action on Selected Item"],
                rows: [
                    ["`↑` / `↓`", "Move selection up or down through matching projects and groups."],
                    ["`Return` (`↩`)", "Toggle **Start** or **Stop** on the selected project or group."],
                    ["`⌘R`", "**Restart** the selected project or group."],
                    ["`⌘B`", "**Open in Browser** (for projects with an active or configured URL)."],
                    ["`⌘L`", "Jump directly to the project or group **Logs** in the Main Window."],
                    ["`⌘E`", "**Open in Preferred Editor**."],
                    ["`Esc` (`⎋`)", "Dismiss the Quick Switcher."]
                ]
            ),
            .topicLinks(
                title: "See Also",
                articleIDs: ["keyboard-shortcuts", "url-scheme-shortcuts", "menubar-dock"]
            )
        ]
    )

    private static let urlSchemeShortcutsArticle = DocArticle(
        id: "url-scheme-shortcuts",
        sectionID: "navigation-automation",
        title: "URL Scheme (khairun://) & Apple Shortcuts",
        summary: "Automate Khairun from shell scripts, Raycast, Alfred, Stream Deck, Siri, and macOS Shortcuts.",
        kind: .reference,
        symbolName: "link",
        keywords: ["khairun://", "url scheme", "automation", "Apple Shortcuts", "Siri", "AppIntents", "Raycast", "CLI"],
        blocks: [
            .paragraph("Khairun registers both the `khairun://` custom URL scheme and native macOS **App Intents**, allowing external tools, shell aliases, and Apple Shortcuts workflows to control your dev servers."),
            .heading(id: "url-endpoints", level: 2, text: "`khairun://` URL Endpoints"),
            .paragraph("Project and group names are matched case-insensitively. Remember to URL-encode spaces (for example `%20`) in query parameters:"),
            .table(
                headers: ["URL Pattern", "Behavior"],
                rows: [
                    ["`khairun://start?name=<Name>`", "Starts the matching project or project group (following its DAG order)."],
                    ["`khairun://stop?name=<Name>`", "Stops the matching project or project group."],
                    ["`khairun://restart?name=<Name>`", "Restarts the matching project or project group."],
                    ["`khairun://stop-all`", "Stops every running project managed by Khairun (alias: `khairun://stopall`)."],
                    ["`khairun://open`", "Opens and focuses the Khairun Main Window."],
                    ["`khairun://open?name=<Name>`", "Opens the Main Window and selects the named project or group."]
                ]
            ),
            .codeBlock(
                language: "zsh",
                title: "Triggering Khairun from Terminal or Scripts",
                code: """
                # Start a single project
                open "khairun://start?name=Web%20App"

                # Start an entire microservice group
                open "khairun://start?name=Full%20Stack"

                # Stop everything at the end of the workday
                open "khairun://stop-all"
                """
            ),
            .heading(id: "apple-shortcuts", level: 2, text: "Apple Shortcuts & Spotlight Integration"),
            .paragraph("Open the macOS **Shortcuts** app and search for **Khairun** to chain dev server actions with window layouts, VPN connections, or Focus modes. Built-in actions include:"),
            .bulletList([
                "**Start Project** — Pick any registered project from a dynamic dropdown.",
                "**Stop Project** — Stop a specific project.",
                "**Restart Project** — Restart a specific project.",
                "**Start Project Group** — Launch a group using its topological DAG waves.",
                "**Stop Project Group** — Stop all services in a group.",
                "**Stop All Projects** — Shut down every active dev server."
            ]),
            .topicLinks(
                title: "See Also",
                articleIDs: ["quick-switcher", "project-groups"]
            )
        ]
    )

    private static let tailscaleFunnelArticle = DocArticle(
        id: "tailscale-funnel",
        sectionID: "navigation-automation",
        title: "Tailscale Funnel (Public Sharing)",
        summary: "Expose any running local dev server to the public internet over HTTPS using your Tailscale *.ts.net domain.",
        kind: .guide,
        symbolName: "globe",
        keywords: ["tailscale", "funnel", "https", "public", "internet", "tunnel", "expose", "share", "443", "8443", "10000"],
        blocks: [
            .paragraph("Khairun integrates with your local **Tailscale CLI** to publish running dev servers over **HTTPS** using **Tailscale Funnel**—ideal for testing webhooks, sharing work-in-progress previews, or checking apps from mobile devices outside your network."),
            .heading(id: "tailscale-prerequisites", level: 2, text: "Prerequisites"),
            .bulletList([
                "Install and sign in to **Tailscale for macOS** (or provide a custom CLI path in **Settings → Tailscale**).",
                "Enable **MagicDNS** and **HTTPS Certificates** in the Tailscale Admin Console.",
                "Enable **Funnel** in your tailnet ACL policy."
            ]),
            .heading(id: "funnel-port-allocation", level: 2, text: "HTTPS Port Allocation"),
            .paragraph("Tailscale Funnel supports three public HTTPS ports. By default, Khairun automatically picks the first free port—checking both its own active exposures and external Funnel rules:"),
            .table(
                headers: ["Funnel Port", "Public URL Format", "Notes"],
                rows: [
                    ["`443`", "`https://<machine>.<tailnet>.ts.net`", "Preferred default HTTPS port (no port suffix)."],
                    ["`8443`", "`https://<machine>.<tailnet>.ts.net:8443`", "Auto-assigned when port 443 is already in use."],
                    ["`10000`", "`https://<machine>.<tailnet>.ts.net:10000`", "Auto-assigned when 443 and 8443 are in use."]
                ]
            ),
            .heading(id: "auto-expose-and-lifecycle", level: 2, text: "Auto-Expose & Automatic Cleanup"),
            .bulletList([
                "**One-Click Expose:** Start a project with a configured or detected port, then click **Expose** in the Project Detail action bar.",
                "**Auto-Expose on Start:** In **Edit Project → Browser / Live Edit → Tailscale Funnel**, enable automatic exposure and optionally pin a preferred port (`443`, `8443`, or `10000`).",
                "**Automatic Teardown:** Khairun turns off only the exact Funnel port it created whenever the project stops, crashes, is deleted, or when Khairun quits—external Funnel rules remain untouched.",
                "**Local-Only Settings:** Tailscale preferences are stored in local `projects.json` and are never exported to portable `khairun.json` files."
            ]),
            .topicLinks(
                title: "See Also",
                articleIDs: ["settings-preferences", "menubar-dock", "khairun-json"]
            )
        ]
    )

    // MARK: - 7. Reference & Support

    private static let referenceAndSupportSection = DocSection(
        id: "reference-support",
        title: "Reference & Support",
        symbolName: "book.closed",
        articles: [
            settingsPreferencesArticle,
            keyboardShortcutsArticle,
            troubleshootingArticle
        ]
    )

    private static let settingsPreferencesArticle = DocArticle(
        id: "settings-preferences",
        sectionID: "reference-support",
        title: "Settings & Preferences",
        summary: "Reference for supported code editors, terminal emulators, Launch at Login, and repository config write permissions.",
        kind: .reference,
        symbolName: "slider.horizontal.3",
        keywords: ["settings", "preferences", "editor", "terminal", "VS Code", "Cursor", "Zed", "Windsurf", "Antigravity", "Ghostty", "Warp", "iTerm2", "Launch at Login"],
        blocks: [
            .paragraph("Open **Settings** anytime by pressing `⌘,` or clicking the gear icon in the main window toolbar."),
            .heading(id: "supported-editors", level: 2, text: "Supported Code Editors"),
            .paragraph("Selecting a **Preferred Editor** configures the **Open in Editor** button and Quick Switcher `⌘E` shortcut:"),
            .table(
                headers: ["Editor", "macOS Bundle Identifier"],
                rows: [
                    ["Visual Studio Code (Default)", "`com.microsoft.VSCode`"],
                    ["Cursor", "`com.todesktop.230313mzl4w4u92`"],
                    ["Zed", "`dev.zed.Zed`"],
                    ["Windsurf", "`com.exafunction.windsurf`"],
                    ["Antigravity", "`com.google.antigravity`"],
                    ["WebStorm", "`com.jetbrains.WebStorm`"],
                    ["IntelliJ IDEA", "`com.jetbrains.intellij`"],
                    ["Xcode", "`com.apple.dt.Xcode`"]
                ]
            ),
            .heading(id: "supported-terminals", level: 2, text: "Supported Terminal Applications"),
            .paragraph("Selecting a **Preferred Terminal** configures the **Open in Terminal** workspace action:"),
            .table(
                headers: ["Terminal", "macOS Bundle Identifier"],
                rows: [
                    ["Apple Terminal (Default)", "`com.apple.Terminal`"],
                    ["iTerm2", "`com.googlecode.iterm2`"],
                    ["Ghostty", "`com.mitchellh.ghostty`"],
                    ["Warp", "`dev.warp.Warp-Stable`"],
                    ["Kitty", "`net.kovidgoyal.kitty`"]
                ]
            ),
            .heading(id: "system-and-permissions", level: 2, text: "System & Repository Config Permissions"),
            .bulletList([
                "**Launch Khairun at Login:** Registers Khairun with macOS `SMAppService`. Combine with per-project **Auto-Start** and **Smart / Menu Bar Only** Dock mode for an always-on local dev environment.",
                "**Repository Config Permissions:** Lists every folder granted permanent write permission for `khairun.json`. Click **Revoke** next to any path to require confirmation again before future writes."
            ]),
            .topicLinks(
                title: "See Also",
                articleIDs: ["menubar-dock", "khairun-json", "keyboard-shortcuts"]
            )
        ]
    )

    private static let keyboardShortcutsArticle = DocArticle(
        id: "keyboard-shortcuts",
        sectionID: "reference-support",
        title: "Keyboard Shortcuts Reference",
        summary: "Complete cheat sheet of keyboard shortcuts across the Main Window, Log Viewer, Quick Switcher, and Documentation window.",
        kind: .reference,
        symbolName: "keyboard",
        keywords: ["shortcuts", "hotkeys", "keybindings", "cheat sheet", "Cmd+N", "Cmd+R", "Cmd+.", "Cmd+F", "Shift+Cmd+0"],
        blocks: [
            .heading(id: "app-and-window-shortcuts", level: 2, text: "Application & Main Window"),
            .table(
                headers: ["Shortcut", "Action"],
                rows: [
                    ["`⌘N`", "Add New Project"],
                    ["`⌘,`", "Open Settings"],
                    ["`⇧⌘0`", "Open Khairun Documentation (**Help → Documentation**)"],
                    ["`⌃⌥Space` (Configurable)", "Toggle Global Quick Switcher Command Palette"]
                ]
            ),
            .heading(id: "project-and-group-shortcuts", level: 2, text: "Selected Project or Group"),
            .table(
                headers: ["Shortcut", "Action"],
                rows: [
                    ["`⌘R`", "Start or Restart selected Project / Start selected Group"],
                    ["`⌘.`", "Stop selected Project or Group"],
                    ["`⌘O`", "Open selected Project in Browser"]
                ]
            ),
            .heading(id: "log-viewer-shortcuts", level: 2, text: "Log Viewer (Project & Combined Group Logs)"),
            .table(
                headers: ["Shortcut", "Action"],
                rows: [
                    ["`⌘F`", "Show / Focus Log Search Bar"],
                    ["`⌘G`", "Jump to Next Search Match"],
                    ["`⇧⌘G`", "Jump to Previous Search Match"],
                    ["`⎋` (`Esc`)", "Close Log Search Bar"],
                    ["`⌘K`", "Clear Log Buffer"]
                ]
            ),
            .heading(id: "quick-switcher-shortcuts", level: 2, text: "Quick Switcher Command Palette"),
            .table(
                headers: ["Shortcut", "Action"],
                rows: [
                    ["`↑` / `↓`", "Navigate items"],
                    ["`↩` (`Return`)", "Start or Stop highlighted Project / Group"],
                    ["`⌘R`", "Restart highlighted Project / Group"],
                    ["`⌘B`", "Open highlighted Project in Browser"],
                    ["`⌘L`", "Open Logs in Main Window"],
                    ["`⌘E`", "Open Project in Preferred Editor"],
                    ["`⎋` (`Esc`)", "Dismiss Quick Switcher"]
                ]
            ),
            .heading(id: "documentation-window-shortcuts", level: 2, text: "Documentation Window"),
            .table(
                headers: ["Shortcut", "Action"],
                rows: [
                    ["`⌘[`", "Navigate Back in Documentation History"],
                    ["`⌘]`", "Navigate Forward in Documentation History"],
                    ["`⌘F`", "Focus Documentation Search Filter"]
                ]
            ),
            .topicLinks(
                title: "See Also",
                articleIDs: ["quick-switcher", "log-search-filtering"]
            )
        ]
    )

    private static let troubleshootingArticle = DocArticle(
        id: "troubleshooting",
        sectionID: "reference-support",
        title: "Troubleshooting & FAQ",
        summary: "Resolve `command not found` PATH issues (`nvm`, `asdf`, `mise`, Homebrew), port conflicts, Gatekeeper prompts, and orphan processes.",
        kind: .troubleshooting,
        symbolName: "wrench.and.screwdriver",
        keywords: ["troubleshooting", "FAQ", "PATH", "command not found", "nvm", "fnm", "asdf", "mise", "homebrew", "port conflict", "EADDRINUSE", "Gatekeeper", "kill process"],
        blocks: [
            .heading(id: "fixing-path-issues", level: 2, text: "Fixing `command not found` (`node`, `pnpm`, `go`, `cargo`)"),
            .paragraph("macOS GUI applications launched from Finder or Login Items do not automatically inherit an existing Terminal window's environment. To bridge this, Khairun executes every command inside an interactive login zsh shell:"),
            .codeBlock(
                language: "zsh",
                title: "Shell Invocation Used by Khairun",
                code: "/bin/zsh -l -i -c \"<your command>\""
            ),
            .paragraph("If a tool managed by `nvm`, `fnm`, `asdf`, `mise`, `volta`, or Homebrew is still reported as `command not found`:"),
            .numberedSteps([
                DocStep(
                    title: "Check `~/.zprofile` and `~/.zshrc`",
                    detail: "Ensure your version manager initialization (for example `eval \"$(/opt/homebrew/bin/brew shellenv)\"`, `mise activate zsh`, or `nvm.sh`) runs unconditionally in `~/.zprofile` or `~/.zshrc`."
                ),
                DocStep(
                    title: "Verify in Terminal",
                    detail: "Run the exact command below in Terminal. If it prints the binary path, Khairun will find it too:",
                    code: "/bin/zsh -l -i -c \"which node pnpm go cargo\""
                ),
                DocStep(
                    title: "Per-Project Override (Optional)",
                    detail: "For Node projects, you can explicitly select or paste a **Node Runtime Path** in the project editor, or set a custom `PATH` entry under **Environment Variables**."
                )
            ]),
            .heading(id: "port-conflicts", level: 2, text: "Resolving Port Conflicts (`Address already in use`)"),
            .paragraph("Before starting a project with a configured port, `PortChecker` inspects listening TCP sockets:"),
            .bulletList([
                "If another process outside Khairun is already occupying that port, an inline **Port Conflict Banner** displays the conflicting process name and PID.",
                "Click **Kill Process** (with confirmation) to terminate the conflicting listener and start your project cleanly, or change your project's port."
            ]),
            .heading(id: "gatekeeper-first-launch", level: 2, text: "macOS Gatekeeper Warning on Unsigned Builds"),
            .paragraph("If you built or downloaded an ad-hoc signed `.dmg` without Apple Developer ID notarization and macOS blocks first launch:"),
            .bulletList([
                "Right-click **Khairun.app** in `/Applications` → choose **Open** → click **Open** in the confirmation dialog, or",
                "Open **System Settings → Privacy & Security** and click **Open Anyway**."
            ]),
            .callout(
                kind: .warning,
                title: "Backing Up or Resetting Configuration",
                body: "To back up or reset your projects and groups, quit Khairun first and copy or remove `projects.json` and `groups.json` inside `~/Library/Application Support/Khairun/`."
            ),
            .topicLinks(
                title: "See Also",
                articleIDs: ["overview", "env-variables", "auto-restart"]
            )
        ]
    )
}
