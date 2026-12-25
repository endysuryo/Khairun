import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ProjectFormView: View {
    private enum FormTab: Int, CaseIterable, Identifiable {
        case configuration = 0
        case browser = 1
        case reliability = 2

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .configuration:
                return "Configuration"
            case .browser:
                return "Browser / Live Edit"
            case .reliability:
                return "Reliability & Health"
            }
        }
    }

    fileprivate struct EnvEntry: Identifiable, Equatable {
        let id: UUID
        var key: String
        var value: String

        init(id: UUID = UUID(), key: String = "", value: String = "") {
            self.id = id
            self.key = key
            self.value = value
        }
    }

    private static let nodeSubCommands = ["run", "start", "test", "exec", "install"]
    private let labelWidth: CGFloat = 135

    let existingProject: Project?
    let onSave: (Project) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: FormTab = .configuration
    @State private var name: String
    @State private var customIcon: CustomIcon?
    @State private var isShowingIconPicker = false
    @State private var autoStart: Bool
    @State private var runnerType: RunnerType

    // Paths & commands
    @State private var path: String
    @State private var packageJSONDisplayPath: String
    @State private var customCommand: String
    @State private var packageManager: String
    @State private var scriptCommand: String
    @State private var scriptName: String
    @State private var arguments: String
    @State private var nodeRuntimePath: String
    @State private var nodeOptions: String

    // Browser / Port
    @State private var portText: String
    @State private var browserURL: String
    @State private var openBrowserOnReady: Bool
    @State private var tailscaleAutoExpose: Bool
    @State private var tailscalePreferredPort: TailscaleFunnelPort?

    // Reliability & Healthcheck
    @State private var autoRestartEnabled: Bool
    @State private var autoRestartMaxRetries: Int
    @State private var autoRestartBaseDelay: Double
    @State private var probeKind: ReadinessProbeKind
    @State private var probeHTTPPathOrURL: String
    @State private var probeStatusMin: Int
    @State private var probeStatusMax: Int
    @State private var probeLogPattern: String

    // Environment & Before launch
    @State private var envEntries: [EnvEntry]
    @State private var envFiles: [String]
    @State private var tagsText: String
    @State private var isShowingEnvSheet = false
    @State private var beforeLaunchTasks: [BeforeLaunchTask]
    @State private var selectedTaskID: UUID?
    @State private var isBeforeLaunchExpanded = true
    @State private var editingTask: BeforeLaunchTask?
    @State private var isAddingTask = false

    // Discovered runtimes & scripts (loaded asynchronously)
    @State private var discoveredNodeRuntimes: [DetectedRuntime] = []
    @State private var discoveredPackageManagers: [DetectedRuntime] = []
    @State private var availableScripts: [(name: String, command: String)] = []
    @State private var detectedKind: String?
    @State private var errorMessage: String?
    @State private var scriptDebounceWorkItem: DispatchWorkItem?

    // Repository config (`khairun.json`)
    @State private var saveToRepoConfig: Bool
    @State private var includeEnvInRepoConfig: Bool = false
    @State private var detectedConfigFileURL: URL?
    @State private var detectedConfigEntries: [ProjectConfigEntry] = []
    @State private var loadedFromConfigName: String?
    @State private var isShowingConfigPicker = false
    @State private var pendingPermissionProject: Project?
    @State private var pendingPermissionFileURL: URL?
    @State private var pendingPermissionEntry: ProjectConfigEntry?
    @State private var pendingExcludedEnvKeys: [String] = []
    @State private var isShowingWritePermissionAlert = false

    init(existingProject: Project?, onSave: @escaping (Project) -> Void) {
        self.existingProject = existingProject
        self.onSave = onSave

        _name = State(initialValue: existingProject?.name ?? "")
        _customIcon = State(initialValue: existingProject?.customIcon)
        _autoStart = State(initialValue: existingProject?.autoStart ?? false)
        _runnerType = State(initialValue: existingProject?.runnerType ?? .nodeScript)

        let initPath = existingProject?.path ?? ""
        _path = State(initialValue: initPath)
        let initPkgPath = initPath.isEmpty
            ? ""
            : RuntimeInspector.packageJSONURL(from: initPath).path
        _packageJSONDisplayPath = State(initialValue: initPkgPath)

        _customCommand = State(initialValue: existingProject?.command ?? "")
        _packageManager = State(initialValue: existingProject?.packageManager ?? "yarn")
        _scriptCommand = State(initialValue: existingProject?.scriptCommand ?? "run")
        _scriptName = State(initialValue: existingProject?.scriptName ?? "dev")
        _arguments = State(initialValue: existingProject?.arguments ?? "")
        _nodeRuntimePath = State(initialValue: existingProject?.nodeRuntimePath ?? "")
        _nodeOptions = State(initialValue: existingProject?.nodeOptions ?? "")

        _portText = State(initialValue: existingProject?.port.map(String.init) ?? "")
        _browserURL = State(initialValue: existingProject?.browserURL ?? "")
        _openBrowserOnReady = State(initialValue: existingProject?.openBrowserOnReady ?? false)
        _tailscaleAutoExpose = State(initialValue: existingProject?.tailscale.autoExposeOnStart ?? false)
        _tailscalePreferredPort = State(initialValue: existingProject?.tailscale.preferredFunnelPort)

        let restart = existingProject?.autoRestart ?? .disabled
        _autoRestartEnabled = State(initialValue: restart.isEnabled)
        _autoRestartMaxRetries = State(initialValue: restart.maxRetries)
        _autoRestartBaseDelay = State(initialValue: restart.baseDelaySeconds)

        let probe = existingProject?.readinessProbe ?? .default
        _probeKind = State(initialValue: probe.kind)
        _probeHTTPPathOrURL = State(initialValue: probe.httpPathOrURL)
        _probeStatusMin = State(initialValue: probe.expectedStatusMin)
        _probeStatusMax = State(initialValue: probe.expectedStatusMax)
        _probeLogPattern = State(initialValue: probe.logPattern)

        let sortedEnv = (existingProject?.env ?? [:])
            .sorted { $0.key < $1.key }
            .map { EnvEntry(key: $0.key, value: $0.value) }
        _envEntries = State(initialValue: sortedEnv)
        _envFiles = State(initialValue: existingProject?.envFiles ?? [])
        _tagsText = State(initialValue: (existingProject?.tags ?? []).joined(separator: ", "))
        _beforeLaunchTasks = State(initialValue: existingProject?.beforeLaunchTasks ?? [])

        _saveToRepoConfig = State(initialValue: true)
        _detectedConfigFileURL = State(initialValue: existingProject?.configFilePath.map { URL(fileURLWithPath: $0) })
        _loadedFromConfigName = State(initialValue: existingProject?.configEntryName)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            topHeaderBar

            VStack(spacing: 10) {
                Picker("Configuration Section", selection: $selectedTab) {
                    ForEach(FormTab.allCases) { tab in
                        Text(tab.title).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .accessibilityLabel("Configuration Section")

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if selectedTab == .configuration {
                            HStack {
                                Text("Runner Type:")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                Picker("Runner Type", selection: $runnerType) {
                                    ForEach(RunnerType.allCases) { type in
                                        Text(type.displayName).tag(type)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .labelsHidden()
                                .fixedSize()
                                .accessibilityLabel("Runner Type")
                                Spacer()
                            }

                            configurationCard
                            beforeLaunchSection
                            repositoryConfigSection
                        } else if selectedTab == .browser {
                            browserCard
                            tailscaleFunnelCard
                        } else {
                            reliabilityCard
                        }
                    }
                    .padding(14)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.42))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
                )
            }

            Divider()
            footerBar
        }
        .padding(18)
        .frame(minWidth: 620, idealWidth: 720, maxWidth: 860, minHeight: 520, idealHeight: 620, maxHeight: 760)
        .onAppear {
            loadDiscoveredRuntimesAsync()
            if !path.isEmpty {
                refreshPackageScriptsAsync(from: path)
            }
        }
        .onDisappear {
            scriptDebounceWorkItem?.cancel()
        }
        .sheet(isPresented: $isShowingEnvSheet) {
            EnvironmentVariablesSheet(
                entries: $envEntries,
                envFiles: $envFiles,
                projectPath: path
            )
        }
        .sheet(isPresented: $isAddingTask) {
            BeforeLaunchTaskSheet(existingTask: nil) { newTask in
                beforeLaunchTasks.append(newTask)
                selectedTaskID = newTask.id
            }
        }
        .sheet(item: $editingTask) { task in
            BeforeLaunchTaskSheet(existingTask: task) { updated in
                if let idx = beforeLaunchTasks.firstIndex(where: { $0.id == updated.id }) {
                    beforeLaunchTasks[idx] = updated
                }
            }
        }
        .sheet(isPresented: $isShowingConfigPicker) {
            if let fileURL = detectedConfigFileURL {
                ConfigEntryPickerSheet(
                    fileURL: fileURL,
                    entries: detectedConfigEntries
                ) { selectedEntry in
                    applyConfigEntry(selectedEntry, from: fileURL)
                }
            }
        }
        .alert(
            "Allow Writing \(pendingPermissionFileURL?.lastPathComponent ?? ProjectConfigFile.primaryFileName)?",
            isPresented: $isShowingWritePermissionAlert
        ) {
            Button("Allow Once") {
                performPendingRepoConfigSave(trustFolder: false)
            }
            Button("Always Allow for This Folder") {
                performPendingRepoConfigSave(trustFolder: true)
            }
            Button("Save Locally Only") {
                saveLocallyOnlyFromPending()
            }
            Button("Cancel", role: .cancel) {
                clearPendingPermissionState()
            }
        } message: {
            Text(writePermissionAlertMessage)
        }
    }

    // MARK: - Top Header

    private var draftTechStack: ProjectTechStack {
        ProjectTechStack.detect(
            for: buildDraftProject(
                parsedPort: Int(portText.trimmingCharacters(in: .whitespacesAndNewlines)),
                env: [:]
            )
        )
    }

    private var topHeaderBar: some View {
        HStack(spacing: 12) {
            Button {
                isShowingIconPicker = true
            } label: {
                ZStack(alignment: .bottomTrailing) {
                    ProjectIconView(
                        customIcon: customIcon,
                        fallbackStack: draftTechStack,
                        size: 30
                    )
                    Image(systemName: "pencil.circle.fill")
                        .font(.system(size: 11))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.accentColor)
                        .offset(x: 3, y: 3)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
            .help("Change Project Icon (SF Symbol or Emoji)")
            .accessibilityLabel("Change project icon")
            .popover(isPresented: $isShowingIconPicker, arrowEdge: .bottom) {
                IconPickerView(
                    selection: $customIcon,
                    target: .project(fallbackStack: draftTechStack)
                )
            }

            Text("Name:")
                .font(.subheadline.weight(.medium))
            TextField("e.g. Survey Renderer Dev", text: $name)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 340)

            Spacer()

            Toggle("Auto-start when Khairun opens", isOn: $autoStart)
                .toggleStyle(.checkbox)
        }
    }

    // MARK: - Configuration Tab

    private var configurationCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            if runnerType == .nodeScript {
                nodeConfigurationFields
            } else {
                customConfigurationFields
            }

            // Accessible keyboard-focusable Environment row
            configRow(label: "Environment:") {
                HStack(spacing: 6) {
                    Button {
                        isShowingEnvSheet = true
                    } label: {
                        HStack {
                            Text(environmentSummary.isEmpty ? "No custom variables (click to edit)" : environmentSummary)
                                .font(.callout.monospaced())
                                .foregroundColor(environmentSummary.isEmpty ? .secondary : .primary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer()
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color(nsColor: .textBackgroundColor))
                        .cornerRadius(5)
                        .overlay(
                            RoundedRectangle(cornerRadius: 5)
                                .stroke(Color.secondary.opacity(0.28), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit Environment Variables")
                    .accessibilityValue(environmentSummary.isEmpty ? "None" : environmentSummary)

                    Button {
                        isShowingEnvSheet = true
                    } label: {
                        Text("$")
                            .font(.callout.weight(.bold).monospaced())
                            .frame(width: 24)
                    }
                    .buttonStyle(.bordered)
                    .help("Edit Environment Variables")
                    .accessibilityLabel("Edit Environment Variables")
                }
            }

            configRow(label: "Tags:") {
                TextField("e.g. frontend, api, core (comma-separated)", text: $tagsText)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout)
            }

            Divider()

            // Live command preview
            HStack(spacing: 8) {
                Text("Preview:")
                    .font(.caption.weight(.medium))
                    .foregroundColor(.secondary)
                    .frame(width: labelWidth, alignment: .leading)
                Text(liveCommandPreview)
                    .font(.caption.monospaced())
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                Spacer()
                if let detectedKind {
                    Text("Detected: \(detectedKind)")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.14))
                        .foregroundColor(.primary)
                        .clipShape(Capsule())
                }
            }
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var nodeConfigurationFields: some View {
        configRow(label: "package.json:") {
            HStack(spacing: 6) {
                TextField("~/Projects/my-app/package.json", text: $packageJSONDisplayPath)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.monospaced())
                    .onChange(of: packageJSONDisplayPath) { newValue in
                        let expanded = (newValue as NSString).expandingTildeInPath
                        let url = URL(fileURLWithPath: expanded)
                        path = (url.lastPathComponent == "package.json")
                            ? url.deletingLastPathComponent().path
                            : expanded
                        schedulePackageScriptsRefresh(from: path)
                    }

                Button("...") {
                    pickProjectOrPackageJSON()
                }
                .buttonStyle(.bordered)
                .help("Choose folder or package.json")
                .accessibilityLabel("Browse folder or package.json")
            }
        }

        configRow(label: "Command:") {
            Picker("Package Manager Command", selection: $scriptCommand) {
                ForEach(Self.nodeSubCommands, id: \.self) { cmd in
                    Text(cmd).tag(cmd)
                }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        configRow(label: "Scripts:") {
            if availableScripts.isEmpty {
                TextField("dev", text: $scriptName)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.monospaced())
            } else {
                Picker("Package Script", selection: $scriptName) {
                    if !availableScripts.contains(where: { $0.name == scriptName }) && !scriptName.isEmpty {
                        Text(scriptName).tag(scriptName)
                    }
                    ForEach(availableScripts, id: \.name) { item in
                        Text("\(item.name)  —  \(item.command)")
                            .tag(item.name)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        configRow(label: "Arguments:") {
            TextField("e.g. --port 5174", text: $arguments)
                .textFieldStyle(.roundedBorder)
                .font(.callout.monospaced())
                .onChange(of: arguments) { newArgs in
                    if let extracted = RuntimeInspector.extractPort(from: newArgs) {
                        portText = String(extracted)
                    }
                }
        }

        Divider()
            .padding(.vertical, 2)

        configRow(label: "Node runtime:") {
            HStack(spacing: 6) {
                Picker("Node Runtime", selection: $nodeRuntimePath) {
                    Text("System default (login shell)").tag("")
                    if !nodeRuntimePath.isEmpty && !discoveredNodeRuntimes.contains(where: { $0.path == nodeRuntimePath }) {
                        Text(shortenHome(nodeRuntimePath)).tag(nodeRuntimePath)
                    }
                    ForEach(discoveredNodeRuntimes) { rt in
                        let suffix = rt.version.map { " (\($0))" } ?? ""
                        Text("\(rt.displayPath)\(suffix)").tag(rt.path)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                .onChange(of: nodeRuntimePath) { newNode in
                    refreshPackageManagersAsync(near: newNode.isEmpty ? nil : newNode)
                }

                Button("...") {
                    pickBinaryFile(title: "Select Node Runtime") { selected in
                        nodeRuntimePath = selected
                    }
                }
                .buttonStyle(.bordered)
                .help("Browse Node binary")
                .accessibilityLabel("Browse Node runtime binary")
            }
        }

        configRow(label: "Node options:") {
            TextField("e.g. --max-old-space-size=4096", text: $nodeOptions)
                .textFieldStyle(.roundedBorder)
                .font(.callout.monospaced())
        }

        configRow(label: "Package manager:") {
            HStack(spacing: 6) {
                Picker("Package Manager", selection: $packageManager) {
                    if !packageManager.isEmpty && !discoveredPackageManagers.contains(where: { $0.path == packageManager }) {
                        Text(shortenHome(packageManager)).tag(packageManager)
                    }
                    ForEach(discoveredPackageManagers) { pm in
                        Text("\(pm.label)  (\(pm.displayPath))").tag(pm.path)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)

                Button("...") {
                    pickBinaryFile(title: "Select Package Manager") { selected in
                        packageManager = selected
                    }
                }
                .buttonStyle(.bordered)
                .help("Browse package manager binary")
                .accessibilityLabel("Browse package manager binary")
            }
        }
    }

    @ViewBuilder
    private var customConfigurationFields: some View {
        configRow(label: "Working directory:") {
            HStack(spacing: 6) {
                TextField("/path/to/project", text: $path)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.monospaced())

                Button("...") {
                    pickFolder()
                }
                .buttonStyle(.bordered)
                .help("Choose folder")
                .accessibilityLabel("Browse working directory")

                Button("Detect") {
                    runAutoDetect(overwriteExisting: true)
                }
                .buttonStyle(.bordered)
                .disabled(path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }

        configRow(label: "Command:") {
            TextField("e.g. go run . or python3 manage.py runserver", text: $customCommand)
                .textFieldStyle(.roundedBorder)
                .font(.callout.monospaced())
        }

        configRow(label: "Arguments:") {
            TextField("Optional arguments (supports {PORT})", text: $arguments)
                .textFieldStyle(.roundedBorder)
                .font(.callout.monospaced())
                .onChange(of: arguments) { newArgs in
                    if let extracted = RuntimeInspector.extractPort(from: newArgs) {
                        portText = String(extracted)
                    }
                }
        }
    }

    // MARK: - Before Launch Section

    private var beforeLaunchSection: some View {
        DisclosureGroup(isExpanded: $isBeforeLaunchExpanded) {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Button {
                        isAddingTask = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(.borderless)
                    .help("Add before-launch task")
                    .accessibilityLabel("Add before-launch task")

                    Button {
                        removeSelectedTask()
                    } label: {
                        Image(systemName: "minus")
                    }
                    .buttonStyle(.borderless)
                    .disabled(selectedTaskID == nil)
                    .help("Remove selected task")
                    .accessibilityLabel("Remove selected before-launch task")

                    Button {
                        if let id = selectedTaskID,
                           let task = beforeLaunchTasks.first(where: { $0.id == id }) {
                            editingTask = task
                        }
                    } label: {
                        Image(systemName: "pencil")
                    }
                    .buttonStyle(.borderless)
                    .disabled(selectedTaskID == nil)
                    .help("Edit selected task")
                    .accessibilityLabel("Edit selected before-launch task")

                    Button {
                        moveSelectedTask(offset: -1)
                    } label: {
                        Image(systemName: "arrow.up")
                    }
                    .buttonStyle(.borderless)
                    .disabled(!canMoveSelectedTask(offset: -1))
                    .help("Move up")
                    .accessibilityLabel("Move selected task up")

                    Button {
                        moveSelectedTask(offset: 1)
                    } label: {
                        Image(systemName: "arrow.down")
                    }
                    .buttonStyle(.borderless)
                    .disabled(!canMoveSelectedTask(offset: 1))
                    .help("Move down")
                    .accessibilityLabel("Move selected task down")

                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.secondary.opacity(0.08))

                Divider()

                if beforeLaunchTasks.isEmpty {
                    Text("There are no tasks to run before launch")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 74, alignment: .center)
                } else {
                    List(selection: $selectedTaskID) {
                        ForEach($beforeLaunchTasks) { $task in
                            HStack(spacing: 8) {
                                Toggle("Enable \(task.title)", isOn: $task.isEnabled)
                                    .toggleStyle(.checkbox)
                                    .labelsHidden()

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(task.title)
                                        .font(.caption.weight(.medium))
                                    if task.title != task.command {
                                        Text(task.command)
                                            .font(.caption2.monospaced())
                                            .foregroundColor(.secondary)
                                    }
                                }
                                Spacer()
                            }
                            .tag(task.id)
                        }
                    }
                    .listStyle(.plain)
                    .frame(minHeight: 80, maxHeight: 150)
                    .onDeleteCommand {
                        removeSelectedTask()
                    }
                }
            }
            .background(Color(nsColor: .textBackgroundColor))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
            )
            .padding(.top, 6)
        } label: {
            Text("Before launch")
                .font(.subheadline.weight(.medium))
        }
    }

    private var repositoryConfigSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Save to repository config (\(ProjectConfigFile.primaryFileName))", isOn: $saveToRepoConfig)
                .toggleStyle(.checkbox)
                .font(.subheadline.weight(.medium))

            if saveToRepoConfig {
                VStack(alignment: .leading, spacing: 6) {
                    if let targetURL = currentTargetConfigURL {
                        HStack(spacing: 6) {
                            Text("Target:")
                                .font(.caption.weight(.medium))
                                .foregroundColor(.secondary)
                            Text(shortenHome(targetURL.path))
                                .font(.caption.monospaced())
                                .foregroundColor(.primary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .textSelection(.enabled)
                            Spacer()
                            let folderPath = targetURL.deletingLastPathComponent().path
                            if AppSettings.isConfigWriteTrusted(for: folderPath) {
                                Label("Trusted", systemImage: "checkmark.shield.fill")
                                    .font(.caption2.weight(.medium))
                                    .foregroundColor(.green)
                            } else {
                                Label("Permission required", systemImage: "lock.shield")
                                    .font(.caption2.weight(.medium))
                                    .foregroundColor(.orange)
                            }
                        }
                    } else {
                        Text("Select a project folder to determine the target \(ProjectConfigFile.primaryFileName) path.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Text("Portable format only: auto-start and local Node runtime path are never exported.")
                        .font(.caption2)
                        .foregroundColor(.secondary)

                    if !nonEmptyEnvEntries.isEmpty {
                        Toggle("Include non-sensitive environment variables", isOn: $includeEnvInRepoConfig)
                            .toggleStyle(.checkbox)
                            .font(.caption)

                        if includeEnvInRepoConfig {
                            let envPreview = currentEnvDictionaryForPreview
                            let filtered = ProjectConfigService.filterSafeEnv(envPreview)
                            if !filtered.excludedKeys.isEmpty {
                                Text("Sensitive keys excluded automatically: \(filtered.excludedKeys.joined(separator: ", "))")
                                    .font(.caption2)
                                    .foregroundColor(.orange)
                            }
                        }
                    }
                }
                .padding(.leading, 20)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
        )
    }

    // MARK: - Browser / Live Edit Tab

    private var browserCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            configRow(label: "Port:") {
                VStack(alignment: .leading, spacing: 4) {
                    TextField("Optional (1–65535, e.g. 5174)", text: $portText)
                        .textFieldStyle(.roundedBorder)
                        .font(.callout.monospaced())
                    Text("Used for readiness checks, port conflict detection, PORT env var, and {PORT} placeholder.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            configRow(label: "Browser URL:") {
                VStack(alignment: .leading, spacing: 4) {
                    TextField(defaultURLPlaceholder, text: $browserURL)
                        .textFieldStyle(.roundedBorder)
                        .font(.callout.monospaced())
                    Text("Leave empty to default to http://localhost:<port>. Supports {PORT}.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            configRow(label: "") {
                Toggle("After launch, open browser automatically", isOn: $openBrowserOnReady)
                    .toggleStyle(.checkbox)
            }
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
        )
    }

    private var tailscaleFunnelCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Tailscale Funnel (Public Internet)", systemImage: "globe")
                .font(.subheadline.weight(.semibold))

            configRow(label: "Auto-Expose:") {
                Toggle("Automatically expose to public internet when project is ready", isOn: $tailscaleAutoExpose)
                    .toggleStyle(.checkbox)
            }

            configRow(label: "Funnel Port:") {
                Picker("Funnel Port", selection: $tailscalePreferredPort) {
                    Text("Auto (443 → 8443 → 10000)").tag(TailscaleFunnelPort?.none)
                    ForEach(TailscaleFunnelPort.allCases) { port in
                        Text(port.displayName).tag(TailscaleFunnelPort?.some(port))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 260, alignment: .leading)
            }

            configRow(label: "") {
                Text("Creates an HTTPS URL on your *.ts.net domain using your project's active port, and automatically turns off when the project stops or Khairun quits. Stored locally (never exported to khairun.json).")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
        )
    }

    // MARK: - Reliability & Healthcheck Card

    private var reliabilityCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Readiness Probe")
                    .font(.subheadline.weight(.semibold))

                configRow(label: "Probe Type:") {
                    Picker("Probe Type", selection: $probeKind) {
                        ForEach(ReadinessProbeKind.allCases) { kind in
                            Text(kind.displayName).tag(kind)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 240, alignment: .leading)
                }

                switch probeKind {
                case .tcpPort:
                    configRow(label: "") {
                        Text("Marks project Running when its configured TCP port starts listening (or after 1s if no port is configured).")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }

                case .http:
                    configRow(label: "Health URL / Path:") {
                        VStack(alignment: .leading, spacing: 4) {
                            TextField("/health or http://localhost:{PORT}/health", text: $probeHTTPPathOrURL)
                                .textFieldStyle(.roundedBorder)
                                .font(.callout.monospaced())
                            Text("Relative paths resolve against http://localhost:<port>. DAG dependents wait until HTTP status is within range.")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }

                    configRow(label: "Expected Status:") {
                        HStack(spacing: 8) {
                            Stepper("\(probeStatusMin)", value: $probeStatusMin, in: 100...599)
                                .font(.callout.monospacedDigit())
                            Text("to")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Stepper("\(probeStatusMax)", value: $probeStatusMax, in: probeStatusMin...599)
                                .font(.callout.monospacedDigit())
                        }
                    }

                case .logRegex:
                    configRow(label: "Log Regex:") {
                        VStack(alignment: .leading, spacing: 4) {
                            TextField("e.g. Ready in|Worker connected", text: $probeLogPattern)
                                .textFieldStyle(.roundedBorder)
                                .font(.callout.monospaced())
                            Text("Marks project Running as soon as a log line matches this regular expression.")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                Text("Auto-Restart on Crash")
                    .font(.subheadline.weight(.semibold))

                configRow(label: "") {
                    Toggle("Automatically restart when process exits with non-zero code", isOn: $autoRestartEnabled)
                        .toggleStyle(.checkbox)
                }

                if autoRestartEnabled {
                    configRow(label: "Max Retries:") {
                        Stepper("\(autoRestartMaxRetries) \(autoRestartMaxRetries == 1 ? "attempt" : "attempts")", value: $autoRestartMaxRetries, in: 1...10)
                            .font(.callout.monospacedDigit())
                    }

                    configRow(label: "Base Backoff:") {
                        VStack(alignment: .leading, spacing: 4) {
                            Stepper(String(format: "%.1fs (exponential up to 30s)", autoRestartBaseDelay), value: $autoRestartBaseDelay, in: 1.0...10.0, step: 0.5)
                                .font(.callout.monospacedDigit())
                            Text("Retry counter resets after 60s of stable running. DAG groups wait during retry attempts before cancelling downstream nodes.")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
        )
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack {
            if let errorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                        .accessibilityHidden(true)
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundColor(.red)
                        .lineLimit(2)
                }
            }

            Spacer()

            Button("Cancel") {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)

            Button("Save") {
                save()
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
        }
    }

    // MARK: - Helpers

    private func configRow<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Text(label)
                .font(.subheadline)
                .foregroundColor(.primary)
                .frame(width: labelWidth, alignment: .leading)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var environmentSummary: String {
        var parts: [String] = []
        let activeFiles = envFiles.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if !activeFiles.isEmpty {
            parts.append(activeFiles.joined(separator: ", "))
        }
        let valid = envEntries.filter { !$0.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if !valid.isEmpty {
            parts.append(valid.map { "\($0.key)=\($0.value)" }.joined(separator: "; "))
        }
        return parts.joined(separator: " • ")
    }

    private var defaultURLPlaceholder: String {
        let trimmed = portText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "http://localhost:3000" : "http://localhost:\(trimmed)"
    }

    private var liveCommandPreview: String {
        let draft = buildDraftProject(parsedPort: Int(portText.trimmingCharacters(in: .whitespacesAndNewlines)), env: [:])
        let tpl = draft.effectiveCommandTemplate
        if let port = draft.port {
            return tpl.replacingOccurrences(of: "{PORT}", with: String(port))
        }
        return tpl.isEmpty ? "(no command)" : tpl
    }

    private func loadDiscoveredRuntimesAsync() {
        let initialNode = nodeRuntimePath
        let isNew = (existingProject == nil)
        let currentPM = packageManager

        DispatchQueue.global(qos: .userInitiated).async {
            let runtimes = RuntimeInspector.discoverNodeRuntimes()
            let selectedNode = (isNew && initialNode.isEmpty) ? (runtimes.first?.path ?? "") : initialNode
            let managers = RuntimeInspector.discoverPackageManagers(
                near: selectedNode.isEmpty ? nil : selectedNode
            )
            DispatchQueue.main.async {
                discoveredNodeRuntimes = runtimes
                if isNew && nodeRuntimePath.isEmpty, let first = runtimes.first {
                    nodeRuntimePath = first.path
                }
                discoveredPackageManagers = managers
                if isNew, let match = managers.first(where: { $0.label == currentPM }) {
                    packageManager = match.path
                }
            }
        }
    }

    private func refreshPackageManagersAsync(near nodePath: String?) {
        DispatchQueue.global(qos: .userInitiated).async {
            let managers = RuntimeInspector.discoverPackageManagers(near: nodePath)
            DispatchQueue.main.async {
                discoveredPackageManagers = managers
            }
        }
    }

    private func schedulePackageScriptsRefresh(from folderPath: String) {
        scriptDebounceWorkItem?.cancel()
        let workItem = DispatchWorkItem {
            refreshPackageScriptsAsync(from: folderPath)
        }
        scriptDebounceWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: workItem)
    }

    private func refreshPackageScriptsAsync(from folderPath: String) {
        let preserveLoadedScript = (loadedFromConfigName != nil)
        DispatchQueue.global(qos: .userInitiated).async {
            let scripts = RuntimeInspector.readPackageScripts(at: folderPath)
            DispatchQueue.main.async {
                availableScripts = scripts
                if !preserveLoadedScript && !scripts.isEmpty && !scripts.contains(where: { $0.name == scriptName }) {
                    if let preferred = ["dev", "start", "serve"].first(where: { name in scripts.contains { $0.name == name } }) {
                        scriptName = preferred
                    } else if let first = scripts.first {
                        scriptName = first.name
                    }
                }
            }
        }
    }

    private func pickProjectOrPackageJSON() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        if panel.runModal() == .OK, let url = panel.url {
            let folderURL = (url.lastPathComponent == "package.json")
                ? url.deletingLastPathComponent()
                : url
            path = folderURL.path
            packageJSONDisplayPath = shortenHome(RuntimeInspector.packageJSONURL(from: folderURL.path).path)
            if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                name = folderURL.lastPathComponent
            }
            runAutoDetect(overwriteExisting: existingProject == nil)
        }
    }

    private func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        if panel.runModal() == .OK, let url = panel.url {
            path = url.path
            packageJSONDisplayPath = shortenHome(RuntimeInspector.packageJSONURL(from: url.path).path)
            if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                name = url.lastPathComponent
            }
            runAutoDetect(overwriteExisting: existingProject == nil)
        }
    }

    private func pickBinaryFile(title: String, onSelect: (String) -> Void) {
        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.showsHiddenFiles = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Select"
        if panel.runModal() == .OK, let url = panel.url {
            onSelect(url.path)
        }
    }

    private func runAutoDetect(overwriteExisting: Bool) {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if let configURL = ProjectConfigService.findConfigFile(in: trimmed) {
            do {
                let configFile = try ProjectConfigService.load(from: configURL)
                errorMessage = nil
                detectedConfigFileURL = configURL
                detectedConfigEntries = configFile.configurations

                if configFile.configurations.count == 1, let single = configFile.configurations.first {
                    applyConfigEntry(single, from: configURL)
                    return
                } else if configFile.configurations.count > 1 {
                    isShowingConfigPicker = true
                    return
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }

        let pkgURL = RuntimeInspector.packageJSONURL(from: trimmed)
        let hasPackageJSON = FileManager.default.fileExists(atPath: pkgURL.path)

        if hasPackageJSON {
            runnerType = .nodeScript
            packageJSONDisplayPath = shortenHome(pkgURL.path)
            refreshPackageScriptsAsync(from: trimmed)

            let lockPM = RuntimeInspector.detectLockfilePackageManager(in: trimmed)
            if let foundPM = discoveredPackageManagers.first(where: { $0.label == lockPM }) {
                packageManager = foundPM.path
            } else {
                packageManager = lockPM
            }
            scriptCommand = "run"
        }

        guard let detected = ProjectDetector.detect(at: trimmed) else {
            detectedKind = nil
            return
        }

        detectedKind = detected.detectedKind
        if !hasPackageJSON {
            runnerType = .custom
            if overwriteExisting || customCommand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                customCommand = detected.command
            }
        }
        if overwriteExisting || portText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let port = detected.suggestedPort {
                portText = String(port)
            }
        }
    }

    private func removeSelectedTask() {
        if let id = selectedTaskID {
            beforeLaunchTasks.removeAll { $0.id == id }
            selectedTaskID = nil
        }
    }

    private func canMoveSelectedTask(offset: Int) -> Bool {
        guard let id = selectedTaskID,
              let idx = beforeLaunchTasks.firstIndex(where: { $0.id == id }) else {
            return false
        }
        let target = idx + offset
        return target >= 0 && target < beforeLaunchTasks.count
    }

    private func moveSelectedTask(offset: Int) {
        guard let id = selectedTaskID,
              let idx = beforeLaunchTasks.firstIndex(where: { $0.id == id }) else {
            return
        }
        let target = idx + offset
        guard target >= 0 && target < beforeLaunchTasks.count else { return }
        beforeLaunchTasks.swapAt(idx, target)
    }

    private func shortenHome(_ fullPath: String) -> String {
        let home = NSHomeDirectory()
        if fullPath.hasPrefix(home) {
            return "~" + fullPath.dropFirst(home.count)
        }
        return fullPath
    }

    private func buildDraftProject(parsedPort: Int?, env: [String: String]) -> Project {
        let expandedPath = (path.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).expandingTildeInPath
        let trimmedArgs = arguments.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCustomCmd = customCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNodePath = nodeRuntimePath.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBrowserURL = browserURL.trimmingCharacters(in: .whitespacesAndNewlines)

        var draft = Project(
            id: existingProject?.id ?? UUID(),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            path: expandedPath,
            command: trimmedCustomCmd,
            port: parsedPort,
            env: env,
            envFiles: envFiles
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty },
            autoStart: autoStart,
            isPinned: existingProject?.isPinned ?? false,
            tags: parsedTags,
            runnerType: runnerType,
            packageManager: runnerType == .nodeScript ? packageManager : nil,
            scriptCommand: runnerType == .nodeScript ? scriptCommand : nil,
            scriptName: runnerType == .nodeScript ? scriptName.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
            arguments: trimmedArgs,
            nodeRuntimePath: trimmedNodePath.isEmpty ? nil : trimmedNodePath,
            nodeOptions: nodeOptions.trimmingCharacters(in: .whitespacesAndNewlines),
            beforeLaunchTasks: beforeLaunchTasks,
            browserURL: trimmedBrowserURL.isEmpty ? nil : trimmedBrowserURL,
            openBrowserOnReady: openBrowserOnReady,
            autoRestart: AutoRestartPolicy(
                isEnabled: autoRestartEnabled,
                maxRetries: autoRestartMaxRetries,
                baseDelaySeconds: autoRestartBaseDelay
            ),
            readinessProbe: ReadinessProbe(
                kind: probeKind,
                httpPathOrURL: probeHTTPPathOrURL.trimmingCharacters(in: .whitespacesAndNewlines),
                expectedStatusMin: probeStatusMin,
                expectedStatusMax: max(probeStatusMin, probeStatusMax),
                logPattern: probeLogPattern.trimmingCharacters(in: .whitespacesAndNewlines)
            ),
            configFilePath: existingProject?.configFilePath ?? detectedConfigFileURL?.path,
            configEntryName: existingProject?.configEntryName ?? loadedFromConfigName,
            customIcon: customIcon,
            tailscale: TailscaleProjectConfig(
                autoExposeOnStart: tailscaleAutoExpose,
                preferredFunnelPort: tailscalePreferredPort
            )
        )
        if runnerType == .nodeScript {
            draft.command = draft.effectiveCommandTemplate
        }
        return draft
    }

    private var parsedTags: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in tagsText.split(separator: ",") {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            if seen.insert(key).inserted {
                result.append(trimmed)
            }
        }
        return result
    }

    private var nonEmptyEnvEntries: [EnvEntry] {
        envEntries.filter { !$0.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private var currentEnvDictionaryForPreview: [String: String] {
        var dict: [String: String] = [:]
        for entry in nonEmptyEnvEntries {
            let key = entry.key.trimmingCharacters(in: .whitespacesAndNewlines)
            dict[key] = entry.value
        }
        return dict
    }

    private var currentTargetConfigURL: URL? {
        if let existingPath = existingProject?.configFilePath, !existingPath.isEmpty {
            return URL(fileURLWithPath: existingPath)
        }
        if let detectedConfigFileURL {
            return detectedConfigFileURL
        }
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let expanded = (trimmed as NSString).expandingTildeInPath
        return ProjectConfigService.defaultConfigFileURL(for: expanded)
    }

    private var writePermissionAlertMessage: String {
        let targetPath = pendingPermissionFileURL.map { shortenHome($0.path) } ?? ProjectConfigFile.primaryFileName
        var lines = [
            "Khairun will write portable run configuration to:",
            targetPath,
            "",
            "Auto-start and local Node runtime paths are excluded."
        ]
        if !pendingExcludedEnvKeys.isEmpty {
            lines.append("Sensitive environment keys excluded: \(pendingExcludedEnvKeys.joined(separator: ", ")).")
        }
        return lines.joined(separator: "\n")
    }

    private func applyConfigEntry(_ entry: ProjectConfigEntry, from fileURL: URL) {
        let resolved = entry.toProject(configFileURL: fileURL, existingLocal: existingProject)
        loadedFromConfigName = entry.name
        detectedConfigFileURL = fileURL
        saveToRepoConfig = true
        detectedKind = fileURL.lastPathComponent

        name = resolved.name
        path = resolved.path
        runnerType = resolved.runnerType
        packageJSONDisplayPath = shortenHome(RuntimeInspector.packageJSONURL(from: resolved.path).path)

        if resolved.runnerType == .nodeScript {
            let pmLabel = resolved.packageManager ?? "npm"
            if let foundPM = discoveredPackageManagers.first(where: { $0.label == pmLabel || $0.path == pmLabel }) {
                packageManager = foundPM.path
            } else {
                packageManager = pmLabel
            }
            scriptCommand = resolved.scriptCommand ?? "run"
            scriptName = resolved.scriptName ?? "dev"
            nodeOptions = resolved.nodeOptions
            refreshPackageScriptsAsync(from: resolved.path)
        } else {
            customCommand = resolved.command
        }

        arguments = resolved.arguments
        portText = resolved.port.map(String.init) ?? ""
        browserURL = resolved.browserURL ?? ""
        openBrowserOnReady = resolved.openBrowserOnReady
        beforeLaunchTasks = resolved.beforeLaunchTasks
        envFiles = resolved.envFiles
        autoRestartEnabled = resolved.autoRestart.isEnabled
        autoRestartMaxRetries = resolved.autoRestart.maxRetries
        autoRestartBaseDelay = resolved.autoRestart.baseDelaySeconds
        probeKind = resolved.readinessProbe.kind
        probeHTTPPathOrURL = resolved.readinessProbe.httpPathOrURL
        probeStatusMin = resolved.readinessProbe.expectedStatusMin
        probeStatusMax = resolved.readinessProbe.expectedStatusMax
        probeLogPattern = resolved.readinessProbe.logPattern

        if let entryEnv = entry.env, !entryEnv.isEmpty {
            includeEnvInRepoConfig = true
            envEntries = resolved.env
                .sorted { $0.key < $1.key }
                .map { EnvEntry(key: $0.key, value: $0.value) }
        }
    }

    private func save() {
        let trimmedPort = portText.trimmingCharacters(in: .whitespacesAndNewlines)
        var parsedPort: Int?
        if !trimmedPort.isEmpty {
            guard let port = Int(trimmedPort) else {
                errorMessage = ProjectValidationError.invalidPort.localizedDescription
                return
            }
            parsedPort = port
        }

        var envDict: [String: String] = [:]
        for entry in envEntries {
            let key = entry.key.trimmingCharacters(in: .whitespacesAndNewlines)
            if key.isEmpty && entry.value.isEmpty {
                continue
            }
            guard !key.isEmpty else {
                errorMessage = "Environment variable key cannot be empty."
                return
            }
            if envDict[key] != nil {
                errorMessage = ProjectValidationError.duplicateEnvKey(key).localizedDescription
                return
            }
            envDict[key] = entry.value
        }

        let candidate = buildDraftProject(parsedPort: parsedPort, env: envDict)

        do {
            try ProjectStore.validate(candidate)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        guard saveToRepoConfig else {
            onSave(candidate)
            dismiss()
            return
        }

        let targetURL = currentTargetConfigURL ?? ProjectConfigService.defaultConfigFileURL(for: candidate.path)
        let configRootURL = targetURL.deletingLastPathComponent()
        let conversion = ProjectConfigEntry.from(
            project: candidate,
            configRootURL: configRootURL,
            includeEnv: includeEnvInRepoConfig
        )

        if AppSettings.isConfigWriteTrusted(for: configRootURL.path) {
            commitRepoConfigAndSave(candidate: candidate, entry: conversion.entry, targetURL: targetURL)
        } else {
            pendingPermissionProject = candidate
            pendingPermissionFileURL = targetURL
            pendingPermissionEntry = conversion.entry
            pendingExcludedEnvKeys = conversion.excludedEnvKeys
            isShowingWritePermissionAlert = true
        }
    }

    private func commitRepoConfigAndSave(candidate: Project, entry: ProjectConfigEntry, targetURL: URL) {
        let previousName = existingProject?.configEntryName ?? loadedFromConfigName
        do {
            try ProjectConfigService.upsert(entry: entry, previousName: previousName, into: targetURL)
            var saved = candidate
            saved.configFilePath = targetURL.standardizedFileURL.path
            saved.configEntryName = entry.name
            errorMessage = nil
            clearPendingPermissionState()
            onSave(saved)
            dismiss()
        } catch {
            clearPendingPermissionState()
            errorMessage = error.localizedDescription
        }
    }

    private func performPendingRepoConfigSave(trustFolder: Bool) {
        guard let candidate = pendingPermissionProject,
              let targetURL = pendingPermissionFileURL,
              let entry = pendingPermissionEntry else {
            clearPendingPermissionState()
            return
        }
        if trustFolder {
            AppSettings.trustConfigWrite(for: targetURL.deletingLastPathComponent().path)
        }
        commitRepoConfigAndSave(candidate: candidate, entry: entry, targetURL: targetURL)
    }

    private func saveLocallyOnlyFromPending() {
        guard let candidate = pendingPermissionProject else {
            clearPendingPermissionState()
            return
        }
        clearPendingPermissionState()
        onSave(candidate)
        dismiss()
    }

    private func clearPendingPermissionState() {
        pendingPermissionProject = nil
        pendingPermissionFileURL = nil
        pendingPermissionEntry = nil
        pendingExcludedEnvKeys = []
    }
}

// MARK: - Environment Variables Sheet

private struct EnvironmentVariablesSheet: View {
    private enum EnvTab: String, CaseIterable, Identifiable {
        case files = ".env Files"
        case overrides = "Inline Overrides"
        case preview = "Effective Preview"

        var id: String { rawValue }
    }

    @Binding var entries: [ProjectFormView.EnvEntry]
    @Binding var envFiles: [String]
    let projectPath: String

    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: EnvTab = .files
    @State private var newEnvFilePath = ""
    @State private var discoveredFiles: [String] = []
    @State private var cachedDotEnvResult = DotEnvParser.LoadResult(values: [:], sources: [:], warnings: [])
    @State private var revealSensitiveValues = false

    private var mergedPreview: (rows: [(key: String, value: String, source: String)], warnings: [String]) {
        var values = cachedDotEnvResult.values
        var sources = cachedDotEnvResult.sources

        for entry in entries {
            let key = entry.key.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { continue }
            values[key] = entry.value
            sources[key] = "Inline Override"
        }

        let rows = values.keys.sorted().map { key in
            (key: key, value: values[key] ?? "", source: sources[key] ?? "Inline")
        }
        return (rows, cachedDotEnvResult.warnings)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Environment Configuration")
                    .font(.headline)
                Spacer()
                Picker("Section", selection: $selectedTab) {
                    ForEach(EnvTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 330)
            }

            switch selectedTab {
            case .files:
                envFilesTab
            case .overrides:
                inlineOverridesTab
            case .preview:
                effectivePreviewTab
            }

            HStack {
                Text("Precedence: Shell Env < .env Files (top → bottom) < Inline Overrides < PORT")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .frame(minWidth: 540, idealWidth: 620, minHeight: 360, idealHeight: 430)
        .onAppear {
            loadEnvDiscoveryAndPreviewAsync()
        }
        .onChange(of: envFiles) { _ in
            refreshDotEnvPreviewAsync()
        }
    }

    private var envFilesTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Linked .env files are read fresh from disk every time the project starts. Relative paths (e.g. .env, .env.local) are safely stored in khairun.json without exposing secrets.")
                .font(.caption)
                .foregroundColor(.secondary)

            if !discoveredFiles.isEmpty {
                HStack(spacing: 6) {
                    Text("Detected:")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(discoveredFiles, id: \.self) { file in
                                let isLinked = envFiles.contains(file)
                                Button {
                                    if isLinked {
                                        envFiles.removeAll { $0 == file }
                                    } else {
                                        envFiles.append(file)
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: isLinked ? "checkmark.circle.fill" : "plus.circle")
                                            .font(.caption2)
                                        Text(file)
                                            .font(.caption.monospaced())
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(isLinked ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.1))
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                TextField(".env.local or relative path", text: $newEnvFilePath)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.monospaced())
                    .onSubmit {
                        addManualEnvFile()
                    }

                Button("Add") {
                    addManualEnvFile()
                }
                .disabled(newEnvFilePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button("Browse…") {
                    browseEnvFile()
                }
            }

            if envFiles.isEmpty {
                Text("No .env files linked yet.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                List {
                    ForEach(Array(envFiles.enumerated()), id: \.offset) { idx, file in
                        let resolvedURL = DotEnvParser.resolveFileURL(for: file, projectPath: projectPath)
                        let exists = resolvedURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
                        HStack(spacing: 8) {
                            Text("\(idx + 1).")
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                                .frame(width: 18, alignment: .trailing)

                            Image(systemName: exists ? "doc.text.fill" : "exclamationmark.triangle.fill")
                                .foregroundColor(exists ? .accentColor : .orange)
                                .font(.caption)

                            Text(file)
                                .font(.callout.monospaced())
                                .lineLimit(1)
                                .truncationMode(.middle)

                            Spacer()

                            if !exists {
                                Text("Missing")
                                    .font(.caption2)
                                    .foregroundColor(.orange)
                            }

                            Button {
                                if idx > 0 { envFiles.swapAt(idx, idx - 1) }
                            } label: {
                                Image(systemName: "arrow.up")
                            }
                            .buttonStyle(.borderless)
                            .disabled(idx == 0)
                            .accessibilityLabel("Move \(file) up")

                            Button {
                                if idx < envFiles.count - 1 { envFiles.swapAt(idx, idx + 1) }
                            } label: {
                                Image(systemName: "arrow.down")
                            }
                            .buttonStyle(.borderless)
                            .disabled(idx >= envFiles.count - 1)
                            .accessibilityLabel("Move \(file) down")

                            Button {
                                envFiles.remove(at: idx)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundColor(.red)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Remove \(file)")
                        }
                    }
                }
            }
        }
    }

    private var inlineOverridesTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Inline key-value pairs override any matching keys from linked .env files.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Button {
                    entries.append(ProjectFormView.EnvEntry())
                } label: {
                    Label("Add Variable", systemImage: "plus")
                }
                .controlSize(.small)
            }

            if entries.isEmpty {
                Text("No custom inline environment variables yet. PORT is injected automatically when a port is configured.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                List {
                    ForEach($entries) { $entry in
                        HStack(spacing: 8) {
                            TextField("KEY", text: $entry.key)
                                .font(.callout.monospaced())
                                .frame(minWidth: 160, idealWidth: 210, maxWidth: 280)
                            Text("=")
                                .foregroundColor(.secondary)
                            TextField("VALUE", text: $entry.value)
                                .font(.callout.monospaced())
                            Button {
                                entries.removeAll { $0.id == entry.id }
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundColor(.red)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Remove environment variable \(entry.key)")
                        }
                    }
                }
            }
        }
    }

    private var effectivePreviewTab: some View {
        let preview = mergedPreview
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(preview.rows.count) effective \(preview.rows.count == 1 ? "variable" : "variables")")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Toggle("Reveal sensitive values", isOn: $revealSensitiveValues)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
            }

            if !preview.warnings.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(preview.warnings, id: \.self) { warning in
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundColor(.orange)
                    }
                }
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.1))
                .cornerRadius(6)
            }

            if preview.rows.isEmpty {
                Text("No variables configured in .env files or inline overrides.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                List(preview.rows, id: \.key) { row in
                    let isSecret = DotEnvParser.isSensitiveKey(row.key)
                    HStack(spacing: 8) {
                        Text(row.key)
                            .font(.caption.monospaced().weight(.semibold))
                            .frame(minWidth: 160, idealWidth: 210, maxWidth: 280, alignment: .leading)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Text((isSecret && !revealSensitiveValues) ? "••••••••" : row.value)
                            .font(.caption.monospaced())
                            .foregroundColor((isSecret && !revealSensitiveValues) ? .secondary : .primary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)

                        Spacer()

                        Text(row.source)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.1))
                            .clipShape(Capsule())
                    }
                }
            }
        }
    }

    private func loadEnvDiscoveryAndPreviewAsync() {
        let pathSnapshot = projectPath
        let filesSnapshot = envFiles
        let hasInlineEntries = !entries.isEmpty
        DispatchQueue.global(qos: .userInitiated).async {
            let discovered = DotEnvParser.discoverDotEnvFiles(in: pathSnapshot)
            let loaded = DotEnvParser.loadMerged(envFiles: filesSnapshot, projectPath: pathSnapshot)
            DispatchQueue.main.async {
                discoveredFiles = discovered
                cachedDotEnvResult = loaded
                if filesSnapshot.isEmpty && hasInlineEntries && discovered.isEmpty {
                    selectedTab = .overrides
                }
            }
        }
    }

    private func refreshDotEnvPreviewAsync() {
        let pathSnapshot = projectPath
        let filesSnapshot = envFiles
        DispatchQueue.global(qos: .userInitiated).async {
            let loaded = DotEnvParser.loadMerged(envFiles: filesSnapshot, projectPath: pathSnapshot)
            DispatchQueue.main.async {
                cachedDotEnvResult = loaded
            }
        }
    }

    private func addManualEnvFile() {
        let trimmed = newEnvFilePath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !envFiles.contains(trimmed) {
            envFiles.append(trimmed)
        }
        newEnvFilePath = ""
    }

    private func browseEnvFile() {
        let panel = NSOpenPanel()
        panel.title = "Select .env File"
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.showsHiddenFiles = true
        panel.allowsMultipleSelection = false
        if !projectPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: projectPath, isDirectory: true)
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let chosenPath = relativePathIfInsideProject(fileURL: url)
        if !envFiles.contains(chosenPath) {
            envFiles.append(chosenPath)
        }
    }

    private func relativePathIfInsideProject(fileURL: URL) -> String {
        let canonicalFile = fileURL.resolvingSymlinksInPath().standardizedFileURL.path
        let trimmedBase = projectPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBase.isEmpty else { return canonicalFile }
        let canonicalBase = URL(fileURLWithPath: trimmedBase, isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
        let prefix = canonicalBase.hasSuffix("/") ? canonicalBase : canonicalBase + "/"
        if canonicalFile.hasPrefix(prefix) {
            return String(canonicalFile.dropFirst(prefix.count))
        }
        return canonicalFile
    }
}

// MARK: - Before Launch Task Sheet

private struct BeforeLaunchTaskSheet: View {
    let existingTask: BeforeLaunchTask?
    let onSave: (BeforeLaunchTask) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var command: String
    @State private var errorMessage: String?

    init(existingTask: BeforeLaunchTask?, onSave: @escaping (BeforeLaunchTask) -> Void) {
        self.existingTask = existingTask
        self.onSave = onSave
        _title = State(initialValue: existingTask?.title ?? "")
        _command = State(initialValue: existingTask?.command ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(existingTask == nil ? "Add Before Launch Task" : "Edit Before Launch Task")
                .font(.headline)

            Form {
                TextField("Title (optional)", text: $title)
                TextField("Shell command (e.g. yarn install)", text: $command)
                    .font(.callout.monospaced())
            }
            .formStyle(.grouped)

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundColor(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Save") {
                    let trimmedCmd = command.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmedCmd.isEmpty else {
                        errorMessage = "Command cannot be empty."
                        return
                    }
                    let task = BeforeLaunchTask(
                        id: existingTask?.id ?? UUID(),
                        title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                        command: trimmedCmd,
                        isEnabled: existingTask?.isEnabled ?? true
                    )
                    onSave(task)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .frame(minWidth: 400, idealWidth: 440, minHeight: 200, idealHeight: 220)
    }
}

// MARK: - Repository Config Entry Picker Sheet

private struct ConfigEntryPickerSheet: View {
    let fileURL: URL
    let entries: [ProjectConfigEntry]
    let onSelect: (ProjectConfigEntry) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedName: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Multiple Configurations Found")
                .font(.headline)

            Text("Select a configuration from \(fileURL.lastPathComponent) to load into this form:")
                .font(.caption)
                .foregroundColor(.secondary)

            List(entries, selection: $selectedName) { entry in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(entry.name)
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        if let port = entry.port {
                            Text("Port \(String(port))")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    Text(entry.previewCommand(configFileURL: fileURL))
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .padding(.vertical, 2)
                .tag(entry.name)
            }
            .listStyle(.inset)
            .frame(minHeight: 160, maxHeight: 260)

            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Load Configuration") {
                    if let selectedName,
                       let chosen = entries.first(where: { $0.name == selectedName }) {
                        onSelect(chosen)
                        dismiss()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(selectedName == nil)
            }
        }
        .padding(16)
        .frame(minWidth: 440, idealWidth: 500, minHeight: 280, idealHeight: 340)
        .onAppear {
            if selectedName == nil {
                selectedName = entries.first?.name
            }
        }
    }
}
