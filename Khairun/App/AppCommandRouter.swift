import AppKit
import Combine
import Foundation

/// Parsed command from a `khairun://` URL.
enum KhairunURLCommand: Equatable {
    case start(name: String)
    case stop(name: String)
    case restart(name: String)
    case stopAll
    case open(name: String?)
}

/// Shared application runtime coordinating stores, `ProcessManager`, `GitRepositoryWatcher`,
/// Dock visibility policies, global hotkey palette, and `khairun://` / AppIntents routing.
final class AppCommandRouter: ObservableObject {
    static let shared = AppCommandRouter()

    let projectStore: ProjectStore
    let groupStore: GroupStore
    let processManager: ProcessManager
    let gitWatcher: GitRepositoryWatcher
    let tailscaleService: TailscaleService

    @Published var requestedProjectID: UUID?
    @Published var requestedGroupID: UUID?

    var onRequestOpenMainWindow: (() -> Void)?

    private var didPerformLaunchSetup = false
    private var projectsCancellable: AnyCancellable?
    private var windowObservers: [NSObjectProtocol] = []

    private init() {
        self.projectStore = ProjectStore()
        self.groupStore = GroupStore()
        self.processManager = ProcessManager.shared
        self.gitWatcher = GitRepositoryWatcher()
        self.tailscaleService = TailscaleService.shared
        self.processManager.onProjectStopped = { [weak self] projectID in
            self?.tailscaleService.unexpose(projectID: projectID)
        }
    }

    /// Runs once at app launch (independent of whether the main window opens), ensuring
    /// `autoStart`, orphan checks, global hotkey, Git watching, and Dock policy always initialize.
    func performLaunchSetupIfNeeded() {
        guard !didPerformLaunchSetup else { return }
        didPerformLaunchSetup = true

        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return
        }

        NotificationService.shared.requestAuthorizationIfNeeded()
        tailscaleService.refreshStatus()
        processManager.onProjectReady = { [weak self] project in
            guard let self else { return }
            let latestProject = self.projectStore.projects.first(where: { $0.id == project.id }) ?? project
            let session = self.processManager.session(for: latestProject)
            if latestProject.openBrowserOnReady, let url = session.effectiveBrowserURL ?? latestProject.resolvedBrowserURL {
                WorkspaceLauncher.openInBrowser(url: url)
            }
            if latestProject.tailscale.autoExposeOnStart, let activePort = session.effectiveActivePort {
                self.tailscaleService.expose(project: latestProject, localPort: activePort)
            }
        }
        processManager.checkOrphanProcesses()

        // Sync Git watcher with initial & future project lists
        syncGitWatcher()
        projectsCancellable = projectStore.$projects
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.syncGitWatcher()
            }

        // Global hotkey -> Quick Switcher Command Palette
        GlobalHotKeyService.shared.onTrigger = { [weak self] in
            self?.toggleQuickSwitcher()
        }
        GlobalHotKeyService.shared.updateFromSettings()

        // Dock visibility policy & Smart Dock window observers
        installWindowObservers()
        applyDockVisibilityPolicy()

        // Auto-start marked projects
        for project in projectStore.projects where project.autoStart {
            let session = processManager.session(for: project)
            if !session.state.isActive {
                session.start()
            }
        }
    }

    func toggleQuickSwitcher() {
        QuickSwitcherPanelController.shared.toggle(
            projectStore: projectStore,
            groupStore: groupStore,
            processManager: processManager,
            gitWatcher: gitWatcher
        ) { [weak self] projectID, groupID in
            guard let self else { return }
            self.requestedProjectID = projectID
            self.requestedGroupID = groupID
            self.openMainWindow()
        }
    }

    func openMainWindow() {
        if AppSettings.dockVisibilityMode == .smart {
            NSApp.setActivationPolicy(.regular)
        }
        NSApp.activate(ignoringOtherApps: true)
        onRequestOpenMainWindow?()
    }

    func applyDockVisibilityPolicy(excludingClosingWindow closingWindow: NSWindow? = nil) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        let mode = AppSettings.dockVisibilityMode
        let desiredPolicy: NSApplication.ActivationPolicy

        switch mode {
        case .always:
            desiredPolicy = .regular
        case .menuBarOnly:
            desiredPolicy = .accessory
        case .smart:
            let hasVisibleRegularWindow = NSApp.windows.contains { window in
                guard window !== closingWindow else { return false }
                guard window.isVisible else { return false }
                if window is NSPanel { return false }
                return window.canBecomeMain
            }
            desiredPolicy = hasVisibleRegularWindow ? .regular : .accessory
        }

        if NSApp.activationPolicy() != desiredPolicy {
            NSApp.setActivationPolicy(desiredPolicy)
        }
    }

    private func installWindowObservers() {
        guard windowObservers.isEmpty else { return }
        let nc = NotificationCenter.default
        let becameMain = nc.addObserver(
            forName: NSWindow.didBecomeMainNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.applyDockVisibilityPolicy()
        }
        let willClose = nc.addObserver(
            forName: NSWindow.willCloseNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let closingWindow = notification.object as? NSWindow
            DispatchQueue.main.async {
                self?.applyDockVisibilityPolicy(excludingClosingWindow: closingWindow)
            }
        }
        windowObservers = [becameMain, willClose]
    }

    private func syncGitWatcher() {
        gitWatcher.syncProjects(projectStore.projects) { [weak self] projectID in
            guard let self,
                  let project = self.projectStore.projects.first(where: { $0.id == projectID }) else {
                return false
            }
            return self.processManager.session(for: project).state.isActive
        }
    }

    // MARK: - URL Scheme Routing (`khairun://`)

    static func parseURL(_ url: URL) -> KhairunURLCommand? {
        guard url.scheme?.lowercased() == "khairun" else { return nil }
        let action = (url.host ?? "").lowercased()
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let nameParam = components?.queryItems?
            .first(where: { $0.name.lowercased() == "name" })?
            .value?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        switch action {
        case "start":
            guard let nameParam, !nameParam.isEmpty else { return nil }
            return .start(name: nameParam)
        case "stop":
            guard let nameParam, !nameParam.isEmpty else { return nil }
            return .stop(name: nameParam)
        case "restart":
            guard let nameParam, !nameParam.isEmpty else { return nil }
            return .restart(name: nameParam)
        case "stop-all", "stopall":
            return .stopAll
        case "open":
            let nonEmpty = (nameParam?.isEmpty == false) ? nameParam : nil
            return .open(name: nonEmpty)
        default:
            return nil
        }
    }

    @discardableResult
    func handleURL(_ url: URL) -> Bool {
        guard let command = Self.parseURL(url) else { return false }
        switch command {
        case .start(let name):
            return startByName(name)
        case .stop(let name):
            return stopByName(name)
        case .restart(let name):
            return restartByName(name)
        case .stopAll:
            processManager.stopAll()
            return true
        case .open(let name):
            if let name {
                if let project = findProject(named: name) {
                    requestedProjectID = project.id
                    requestedGroupID = nil
                } else if let group = findGroup(named: name) {
                    requestedGroupID = group.id
                    requestedProjectID = nil
                }
            }
            openMainWindow()
            return true
        }
    }

    @discardableResult
    func startByName(_ name: String) -> Bool {
        if let project = findProject(named: name) {
            processManager.session(for: project).start()
            return true
        }
        if let group = findGroup(named: name) {
            processManager.startGroup(group, projects: projectStore.projects)
            return true
        }
        return false
    }

    @discardableResult
    func stopByName(_ name: String) -> Bool {
        if let project = findProject(named: name) {
            processManager.session(for: project).stop()
            return true
        }
        if let group = findGroup(named: name) {
            processManager.stopGroup(group, projects: projectStore.projects)
            return true
        }
        return false
    }

    @discardableResult
    func restartByName(_ name: String) -> Bool {
        if let project = findProject(named: name) {
            processManager.session(for: project).restart()
            return true
        }
        if let group = findGroup(named: name) {
            processManager.stopGroup(group, projects: projectStore.projects)
            let snapshotProjects = projectStore.projects
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.processManager.startGroup(group, projects: snapshotProjects)
            }
            return true
        }
        return false
    }

    private func findProject(named name: String) -> Project? {
        let target = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return projectStore.projects.first { $0.name.lowercased() == target }
    }

    private func findGroup(named name: String) -> ProjectGroup? {
        let target = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return groupStore.groups.first { $0.name.lowercased() == target }
    }
}
