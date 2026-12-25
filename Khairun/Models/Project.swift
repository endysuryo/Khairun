import Foundation

/// Configuration mode for a project run configuration.
enum RunnerType: String, Codable, CaseIterable, Identifiable {
    case custom = "custom"
    case nodeScript = "nodeScript"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .nodeScript:
            return "Node / Package Script"
        case .custom:
            return "Shell Command"
        }
    }
}

/// Representation of a local project run configuration managed by Khairun.
struct Project: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var path: String
    var command: String
    var port: Int?
    var env: [String: String]
    var envFiles: [String]
    var autoStart: Bool
    var isPinned: Bool
    var tags: [String]

    // JetBrains-style run configuration fields (backward compatible with defaults)
    var runnerType: RunnerType
    var packageManager: String?
    var scriptCommand: String?
    var scriptName: String?
    var arguments: String
    var nodeRuntimePath: String?
    var nodeOptions: String
    var beforeLaunchTasks: [BeforeLaunchTask]
    var browserURL: String?
    var openBrowserOnReady: Bool
    var autoRestart: AutoRestartPolicy
    var readinessProbe: ReadinessProbe

    // Optional link to portable repository config (`khairun.json`)
    var configFilePath: String?
    var configEntryName: String?

    // Optional local custom icon override (SF Symbol or Emoji)
    var customIcon: CustomIcon?

    // Optional local Tailscale Funnel settings (never exported to `khairun.json`)
    var tailscale: TailscaleProjectConfig

    init(
        id: UUID = UUID(),
        name: String,
        path: String,
        command: String,
        port: Int? = nil,
        env: [String: String] = [:],
        envFiles: [String] = [],
        autoStart: Bool = false,
        isPinned: Bool = false,
        tags: [String] = [],
        runnerType: RunnerType = .custom,
        packageManager: String? = nil,
        scriptCommand: String? = nil,
        scriptName: String? = nil,
        arguments: String = "",
        nodeRuntimePath: String? = nil,
        nodeOptions: String = "",
        beforeLaunchTasks: [BeforeLaunchTask] = [],
        browserURL: String? = nil,
        openBrowserOnReady: Bool = false,
        autoRestart: AutoRestartPolicy = .disabled,
        readinessProbe: ReadinessProbe = .default,
        configFilePath: String? = nil,
        configEntryName: String? = nil,
        customIcon: CustomIcon? = nil,
        tailscale: TailscaleProjectConfig = TailscaleProjectConfig()
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.command = command
        self.port = port
        self.env = env
        self.envFiles = envFiles
        self.autoStart = autoStart
        self.isPinned = isPinned
        self.tags = tags
        self.runnerType = runnerType
        self.packageManager = packageManager
        self.scriptCommand = scriptCommand
        self.scriptName = scriptName
        self.arguments = arguments
        self.nodeRuntimePath = nodeRuntimePath
        self.nodeOptions = nodeOptions
        self.beforeLaunchTasks = beforeLaunchTasks
        self.browserURL = browserURL
        self.openBrowserOnReady = openBrowserOnReady
        self.autoRestart = autoRestart
        self.readinessProbe = readinessProbe
        self.configFilePath = configFilePath
        self.configEntryName = configEntryName
        self.customIcon = customIcon
        self.tailscale = tailscale
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case path
        case command
        case port
        case env
        case envFiles
        case autoStart
        case isPinned
        case tags
        case runnerType
        case packageManager
        case scriptCommand
        case scriptName
        case arguments
        case nodeRuntimePath
        case nodeOptions
        case beforeLaunchTasks
        case browserURL
        case openBrowserOnReady
        case autoRestart
        case readinessProbe
        case configFilePath
        case configEntryName
        case customIcon
        case tailscale
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decode(String.self, forKey: .name)
        path = try container.decode(String.self, forKey: .path)
        command = try container.decode(String.self, forKey: .command)
        port = try container.decodeIfPresent(Int.self, forKey: .port)
        env = try container.decodeIfPresent([String: String].self, forKey: .env) ?? [:]
        envFiles = try container.decodeIfPresent([String].self, forKey: .envFiles) ?? []
        autoStart = try container.decodeIfPresent(Bool.self, forKey: .autoStart) ?? false
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        runnerType = try container.decodeIfPresent(RunnerType.self, forKey: .runnerType) ?? .custom
        packageManager = try container.decodeIfPresent(String.self, forKey: .packageManager)
        scriptCommand = try container.decodeIfPresent(String.self, forKey: .scriptCommand)
        scriptName = try container.decodeIfPresent(String.self, forKey: .scriptName)
        arguments = try container.decodeIfPresent(String.self, forKey: .arguments) ?? ""
        nodeRuntimePath = try container.decodeIfPresent(String.self, forKey: .nodeRuntimePath)
        nodeOptions = try container.decodeIfPresent(String.self, forKey: .nodeOptions) ?? ""
        beforeLaunchTasks = try container.decodeIfPresent([BeforeLaunchTask].self, forKey: .beforeLaunchTasks) ?? []
        browserURL = try container.decodeIfPresent(String.self, forKey: .browserURL)
        openBrowserOnReady = try container.decodeIfPresent(Bool.self, forKey: .openBrowserOnReady) ?? false
        autoRestart = try container.decodeIfPresent(AutoRestartPolicy.self, forKey: .autoRestart) ?? .disabled
        readinessProbe = try container.decodeIfPresent(ReadinessProbe.self, forKey: .readinessProbe) ?? .default
        configFilePath = try container.decodeIfPresent(String.self, forKey: .configFilePath)
        configEntryName = try container.decodeIfPresent(String.self, forKey: .configEntryName)
        customIcon = try container.decodeIfPresent(CustomIcon.self, forKey: .customIcon)
        tailscale = try container.decodeIfPresent(TailscaleProjectConfig.self, forKey: .tailscale) ?? TailscaleProjectConfig()
    }

    /// Computes the effective shell command from structured configuration fields.
    var effectiveCommandTemplate: String {
        switch runnerType {
        case .nodeScript:
            let pm = Self.shellQuoteIfNeeded(packageManager?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? "npm")
            let subCmd = scriptCommand?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? "run"
            let script = scriptName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let args = arguments.trimmingCharacters(in: .whitespacesAndNewlines)

            var parts: [String] = [pm]
            if subCmd == "run" {
                parts.append("run")
                if !script.isEmpty {
                    parts.append(script)
                }
            } else {
                parts.append(subCmd)
                if !script.isEmpty && subCmd != script {
                    parts.append(script)
                }
            }
            if !args.isEmpty {
                let pmBasename = URL(fileURLWithPath: packageManager ?? "npm").lastPathComponent
                if pmBasename == "npm" && subCmd == "run" && !args.hasPrefix("--") {
                    parts.append("--")
                } else if pmBasename == "npm" && subCmd == "run" && !args.hasPrefix("-- ") {
                    parts.append("--")
                }
                parts.append(args)
            }
            return parts.joined(separator: " ")

        case .custom:
            let base = command.trimmingCharacters(in: .whitespacesAndNewlines)
            let args = arguments.trimmingCharacters(in: .whitespacesAndNewlines)
            if args.isEmpty || base.hasSuffix(args) {
                return base
            }
            return "\(base) \(args)"
        }
    }

    /// Resolved URL for "Open in Browser".
    var resolvedBrowserURL: URL? {
        if let custom = browserURL?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            let expanded = port.map { custom.replacingOccurrences(of: "{PORT}", with: String($0)) } ?? custom
            return URL(string: expanded)
        }
        guard let port else { return nil }
        return URL(string: "http://localhost:\(port)")
    }

    private static func shellQuoteIfNeeded(_ value: String) -> String {
        if value.contains(" ") {
            return "\"\(value)\""
        }
        return value
    }
}

private extension String {
    var nonEmpty: String? {
        isEmpty ? nil : self
    }
}
