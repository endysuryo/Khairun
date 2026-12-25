import Foundation

/// Standardized, portable repository run configuration file (`khairun.json`).
struct ProjectConfigFile: Codable, Equatable {
    static let currentSchemaVersion = 1
    static let primaryFileName = "khairun.json"
    static let fallbackFileNames = [".khairun.json"]
    static let supportedFileNames = [primaryFileName] + fallbackFileNames
    static let maxFileSizeBytes = 256 * 1024
    static let maxConfigurations = 20

    var schemaVersion: Int
    var configurations: [ProjectConfigEntry]

    init(
        schemaVersion: Int = ProjectConfigFile.currentSchemaVersion,
        configurations: [ProjectConfigEntry]
    ) {
        self.schemaVersion = schemaVersion
        self.configurations = configurations
    }
}

/// One portable run configuration entry stored inside `khairun.json`.
struct ProjectConfigEntry: Codable, Equatable, Identifiable {
    struct NodeConfig: Codable, Equatable {
        var packageManager: String?
        var command: String?
        var script: String?
        var options: String?

        enum CodingKeys: String, CodingKey {
            case packageManager
            case command
            case script
            case options
        }

        init(
            packageManager: String? = nil,
            command: String? = nil,
            script: String? = nil,
            options: String? = nil
        ) {
            self.packageManager = packageManager
            self.command = command
            self.script = script
            self.options = options
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            if let pm = packageManager?.trimmingCharacters(in: .whitespacesAndNewlines), !pm.isEmpty {
                try container.encode(pm, forKey: .packageManager)
            }
            if let cmd = command?.trimmingCharacters(in: .whitespacesAndNewlines), !cmd.isEmpty {
                try container.encode(cmd, forKey: .command)
            }
            if let script = script?.trimmingCharacters(in: .whitespacesAndNewlines), !script.isEmpty {
                try container.encode(script, forKey: .script)
            }
            if let opts = options?.trimmingCharacters(in: .whitespacesAndNewlines), !opts.isEmpty {
                try container.encode(opts, forKey: .options)
            }
        }
    }

    struct BrowserConfig: Codable, Equatable {
        var url: String?
        var openOnReady: Bool?

        enum CodingKeys: String, CodingKey {
            case url
            case openOnReady
        }

        init(url: String? = nil, openOnReady: Bool? = nil) {
            self.url = url
            self.openOnReady = openOnReady
        }

        var isDefaultEmpty: Bool {
            let trimmedURL = url?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmedURL.isEmpty && (openOnReady ?? false) == false
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            if let url = url?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty {
                try container.encode(url, forKey: .url)
            }
            if let openOnReady, openOnReady {
                try container.encode(true, forKey: .openOnReady)
            }
        }
    }

    struct BeforeLaunchConfig: Codable, Equatable {
        var title: String?
        var command: String
        var enabled: Bool?

        enum CodingKeys: String, CodingKey {
            case title
            case command
            case enabled
        }

        init(title: String? = nil, command: String, enabled: Bool? = nil) {
            self.title = title
            self.command = command
            self.enabled = enabled
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            let trimmedCmd = command.trimmingCharacters(in: .whitespacesAndNewlines)
            if let title = title?.trimmingCharacters(in: .whitespacesAndNewlines),
               !title.isEmpty,
               title != trimmedCmd {
                try container.encode(title, forKey: .title)
            }
            try container.encode(trimmedCmd, forKey: .command)
            if let enabled, enabled == false {
                try container.encode(false, forKey: .enabled)
            }
        }
    }

    var id: String { name }

    var name: String
    var type: RunnerType
    var cwd: String?
    var command: String?
    var node: NodeConfig?
    var arguments: String?
    var port: Int?
    var env: [String: String]?
    var envFiles: [String]?
    var browser: BrowserConfig?
    var beforeLaunch: [BeforeLaunchConfig]?
    var autoRestart: AutoRestartPolicy?
    var healthcheck: ReadinessProbe?

    enum CodingKeys: String, CodingKey {
        case name
        case type
        case cwd
        case command
        case node
        case arguments
        case port
        case env
        case envFiles
        case browser
        case beforeLaunch
        case autoRestart
        case healthcheck
    }

    init(
        name: String,
        type: RunnerType,
        cwd: String? = ".",
        command: String? = nil,
        node: NodeConfig? = nil,
        arguments: String? = nil,
        port: Int? = nil,
        env: [String: String]? = nil,
        envFiles: [String]? = nil,
        browser: BrowserConfig? = nil,
        beforeLaunch: [BeforeLaunchConfig]? = nil,
        autoRestart: AutoRestartPolicy? = nil,
        healthcheck: ReadinessProbe? = nil
    ) {
        self.name = name
        self.type = type
        self.cwd = cwd
        self.command = command
        self.node = node
        self.arguments = arguments
        self.port = port
        self.env = env
        self.envFiles = envFiles
        self.browser = browser
        self.beforeLaunch = beforeLaunch
        self.autoRestart = autoRestart
        self.healthcheck = healthcheck
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name.trimmingCharacters(in: .whitespacesAndNewlines), forKey: .name)
        try container.encode(type, forKey: .type)

        let trimmedCwd = cwd?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "."
        try container.encode(trimmedCwd.isEmpty ? "." : trimmedCwd, forKey: .cwd)

        if type == .custom,
           let cmd = command?.trimmingCharacters(in: .whitespacesAndNewlines),
           !cmd.isEmpty {
            try container.encode(cmd, forKey: .command)
        }

        if type == .nodeScript, let node {
            try container.encode(node, forKey: .node)
        }

        if let args = arguments?.trimmingCharacters(in: .whitespacesAndNewlines), !args.isEmpty {
            try container.encode(args, forKey: .arguments)
        }

        if let port {
            try container.encode(port, forKey: .port)
        }

        if let env, !env.isEmpty {
            try container.encode(env, forKey: .env)
        }

        if let envFiles {
            let cleaned = envFiles
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if !cleaned.isEmpty {
                try container.encode(cleaned, forKey: .envFiles)
            }
        }

        if let browser, !browser.isDefaultEmpty {
            try container.encode(browser, forKey: .browser)
        }

        if let beforeLaunch, !beforeLaunch.isEmpty {
            try container.encode(beforeLaunch, forKey: .beforeLaunch)
        }

        if let autoRestart, autoRestart.isEnabled {
            try container.encode(autoRestart, forKey: .autoRestart)
        }

        if let healthcheck, !healthcheck.isDefault {
            try container.encode(healthcheck, forKey: .healthcheck)
        }
    }

    /// Converts a local `Project` into a sanitized, portable `ProjectConfigEntry`.
    /// Strips machine-specific fields (`id`, `autoStart`, `nodeRuntimePath`, absolute paths, and sensitive env keys).
    static func from(
        project: Project,
        configRootURL: URL,
        includeEnv: Bool
    ) -> (entry: ProjectConfigEntry, excludedEnvKeys: [String]) {
        let relativeCwd = computeRelativeCwd(projectPath: project.path, configRootURL: configRootURL)

        let nodeConfig: NodeConfig?
        let customCommand: String?

        switch project.runnerType {
        case .nodeScript:
            let normalizedPM: String? = project.packageManager
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0).lastPathComponent }
            let trimmedOpts = project.nodeOptions.trimmingCharacters(in: .whitespacesAndNewlines)
            nodeConfig = NodeConfig(
                packageManager: normalizedPM ?? "npm",
                command: project.scriptCommand?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                    ? project.scriptCommand
                    : "run",
                script: project.scriptName?.trimmingCharacters(in: .whitespacesAndNewlines),
                options: trimmedOpts.isEmpty ? nil : trimmedOpts
            )
            customCommand = nil

        case .custom:
            nodeConfig = nil
            customCommand = project.command.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let trimmedArgs = project.arguments.trimmingCharacters(in: .whitespacesAndNewlines)

        let browserConfig: BrowserConfig?
        let trimmedURL = project.browserURL?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedURL = (trimmedURL?.isEmpty == false) ? trimmedURL : nil
        if normalizedURL != nil || project.openBrowserOnReady {
            browserConfig = BrowserConfig(
                url: normalizedURL,
                openOnReady: project.openBrowserOnReady ? true : nil
            )
        } else {
            browserConfig = nil
        }

        let beforeLaunchEntries: [BeforeLaunchConfig]? = project.beforeLaunchTasks.isEmpty
            ? nil
            : project.beforeLaunchTasks.map { task in
                let trimmedTitle = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let trimmedCmd = task.command.trimmingCharacters(in: .whitespacesAndNewlines)
                return BeforeLaunchConfig(
                    title: (trimmedTitle.isEmpty || trimmedTitle == trimmedCmd) ? nil : trimmedTitle,
                    command: trimmedCmd,
                    enabled: task.isEnabled ? nil : false
                )
            }

        var safeEnv: [String: String]?
        var excludedEnvKeys: [String] = []
        if includeEnv && !project.env.isEmpty {
            let filtered = ProjectConfigService.filterSafeEnv(project.env)
            if !filtered.safe.isEmpty {
                safeEnv = filtered.safe
            }
            excludedEnvKeys = filtered.excludedKeys
        }

        let portableEnvFiles: [String]? = {
            let filtered = project.envFiles
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && !$0.hasPrefix("/") && !$0.hasPrefix("~") }
            return filtered.isEmpty ? nil : filtered
        }()

        let entry = ProjectConfigEntry(
            name: project.name.trimmingCharacters(in: .whitespacesAndNewlines),
            type: project.runnerType,
            cwd: relativeCwd,
            command: customCommand,
            node: nodeConfig,
            arguments: trimmedArgs.isEmpty ? nil : trimmedArgs,
            port: project.port,
            env: safeEnv,
            envFiles: portableEnvFiles,
            browser: browserConfig,
            beforeLaunch: beforeLaunchEntries,
            autoRestart: project.autoRestart.isEnabled ? project.autoRestart : nil,
            healthcheck: project.readinessProbe.isDefault ? nil : project.readinessProbe
        )
        return (entry, excludedEnvKeys)
    }

    /// Resolves this portable config entry into a local `Project`, preserving local-only overrides if provided.
    func toProject(configFileURL: URL, existingLocal: Project? = nil) -> Project {
        let rootURL = configFileURL.deletingLastPathComponent().standardizedFileURL
        let resolvedDirURL = (try? ProjectConfigService.validateWorkingDirectory(cwd, relativeTo: rootURL))
            ?? rootURL

        var mergedEnv = existingLocal?.env ?? [:]
        if let env {
            for (key, value) in env {
                mergedEnv[key] = value
            }
        }

        let tasks: [BeforeLaunchTask] = (beforeLaunch ?? []).map { item in
            BeforeLaunchTask(
                title: item.title ?? "",
                command: item.command,
                isEnabled: item.enabled ?? true
            )
        }

        let resolvedNodePM = node?.packageManager?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedScriptCommand = node?.command?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedScriptName = node?.script?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedNodeOptions = node?.options?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let resolvedArgs = arguments?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        var project = Project(
            id: existingLocal?.id ?? UUID(),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            path: resolvedDirURL.path,
            command: type == .custom ? (command?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") : "",
            port: port,
            env: mergedEnv,
            envFiles: envFiles ?? existingLocal?.envFiles ?? [],
            autoStart: existingLocal?.autoStart ?? false,
            isPinned: existingLocal?.isPinned ?? false,
            tags: existingLocal?.tags ?? [],
            runnerType: type,
            packageManager: type == .nodeScript ? (resolvedNodePM?.isEmpty == false ? resolvedNodePM : "npm") : nil,
            scriptCommand: type == .nodeScript ? (resolvedScriptCommand?.isEmpty == false ? resolvedScriptCommand : "run") : nil,
            scriptName: type == .nodeScript ? resolvedScriptName : nil,
            arguments: resolvedArgs,
            nodeRuntimePath: existingLocal?.nodeRuntimePath,
            nodeOptions: type == .nodeScript ? resolvedNodeOptions : "",
            beforeLaunchTasks: tasks,
            browserURL: browser?.url?.trimmingCharacters(in: .whitespacesAndNewlines),
            openBrowserOnReady: browser?.openOnReady ?? false,
            autoRestart: autoRestart ?? existingLocal?.autoRestart ?? .disabled,
            readinessProbe: healthcheck ?? existingLocal?.readinessProbe ?? .default,
            configFilePath: configFileURL.standardizedFileURL.path,
            configEntryName: name.trimmingCharacters(in: .whitespacesAndNewlines),
            customIcon: existingLocal?.customIcon,
            tailscale: existingLocal?.tailscale ?? TailscaleProjectConfig()
        )

        if type == .nodeScript {
            project.command = project.effectiveCommandTemplate
        }
        return project
    }

    /// Computes a human-readable preview of the command without mutating state.
    func previewCommand(configFileURL: URL) -> String {
        toProject(configFileURL: configFileURL).effectiveCommandTemplate
    }

    private static func computeRelativeCwd(projectPath: String, configRootURL: URL) -> String {
        let canonicalProject = URL(fileURLWithPath: projectPath, isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
        let canonicalRoot = configRootURL
            .resolvingSymlinksInPath()
            .standardizedFileURL

        if canonicalProject.path == canonicalRoot.path {
            return "."
        }
        let rootPrefix = canonicalRoot.path.hasSuffix("/") ? canonicalRoot.path : canonicalRoot.path + "/"
        if canonicalProject.path.hasPrefix(rootPrefix) {
            let rel = String(canonicalProject.path.dropFirst(rootPrefix.count))
            return rel.isEmpty ? "." : rel
        }
        return "."
    }
}
