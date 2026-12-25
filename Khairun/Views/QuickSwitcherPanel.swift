import AppKit
import Combine
import SwiftUI

/// Bridges AppKit local keyDown events from the floating `NSPanel` into `QuickSwitcherView`
/// so arrow keys and command shortcuts work reliably even while `NSTextField` holds focus.
private final class QuickSwitcherKeyBridge: ObservableObject {
    enum Action {
        case moveUp
        case moveDown
        case submit
        case dismiss
        case restart
        case openBrowser
        case openLogs
        case openEditor
    }

    let actionPublisher = PassthroughSubject<Action, Never>()
}

/// Manages the floating Spotlight-style Quick Switcher `NSPanel`.
final class QuickSwitcherPanelController: NSObject, NSWindowDelegate {
    static let shared = QuickSwitcherPanelController()

    private var panel: NSPanel?
    private var keyMonitor: Any?
    private var keyBridge = QuickSwitcherKeyBridge()

    func toggle(
        projectStore: ProjectStore,
        groupStore: GroupStore,
        processManager: ProcessManager,
        gitWatcher: GitRepositoryWatcher,
        onOpenMainWindow: @escaping (UUID?, UUID?) -> Void
    ) {
        if let panel, panel.isVisible {
            hide()
            return
        }
        show(
            projectStore: projectStore,
            groupStore: groupStore,
            processManager: processManager,
            gitWatcher: gitWatcher,
            onOpenMainWindow: onOpenMainWindow
        )
    }

    func show(
        projectStore: ProjectStore,
        groupStore: GroupStore,
        processManager: ProcessManager,
        gitWatcher: GitRepositoryWatcher,
        onOpenMainWindow: @escaping (UUID?, UUID?) -> Void
    ) {
        keyBridge = QuickSwitcherKeyBridge()

        let rootView = QuickSwitcherView(
            keyBridge: keyBridge,
            onDismiss: { [weak self] in
                self?.hide()
            },
            onOpenProjectInMainWindow: { [weak self] projectID in
                self?.hide()
                onOpenMainWindow(projectID, nil)
            },
            onOpenGroupInMainWindow: { [weak self] groupID in
                self?.hide()
                onOpenMainWindow(nil, groupID)
            }
        )
        .environmentObject(projectStore)
        .environmentObject(groupStore)
        .environmentObject(processManager)
        .environmentObject(gitWatcher)

        let hosting = NSHostingController(rootView: rootView)

        if panel == nil {
            let newPanel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 620, height: 400),
                styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            newPanel.titleVisibility = .hidden
            newPanel.titlebarAppearsTransparent = true
            newPanel.isFloatingPanel = true
            newPanel.level = .floating
            newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            newPanel.isMovableByWindowBackground = true
            newPanel.backgroundColor = .clear
            newPanel.hasShadow = true
            newPanel.standardWindowButton(.closeButton)?.isHidden = true
            newPanel.standardWindowButton(.miniaturizeButton)?.isHidden = true
            newPanel.standardWindowButton(.zoomButton)?.isHidden = true
            newPanel.delegate = self
            panel = newPanel
        }

        guard let panel else { return }
        panel.contentViewController = hosting
        panel.setContentSize(NSSize(width: 620, height: 400))

        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let visibleFrame = screen.visibleFrame
            let x = visibleFrame.midX - panel.frame.width / 2
            let y = visibleFrame.midY - panel.frame.height / 2 + 80
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }

        installKeyMonitor()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() {
        removeKeyMonitor()
        panel?.orderOut(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        hide()
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let panel = self.panel, panel.isVisible, event.window === panel else {
                return event
            }

            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

            if flags.isEmpty {
                switch event.keyCode {
                case 126: // Up arrow
                    self.keyBridge.actionPublisher.send(.moveUp)
                    return nil
                case 125: // Down arrow
                    self.keyBridge.actionPublisher.send(.moveDown)
                    return nil
                case 53: // Escape
                    self.keyBridge.actionPublisher.send(.dismiss)
                    return nil
                case 36, 76: // Return / Keypad Enter
                    self.keyBridge.actionPublisher.send(.submit)
                    return nil
                default:
                    return event
                }
            }

            if flags == .command, let key = event.charactersIgnoringModifiers?.lowercased() {
                switch key {
                case "r":
                    self.keyBridge.actionPublisher.send(.restart)
                    return nil
                case "b":
                    self.keyBridge.actionPublisher.send(.openBrowser)
                    return nil
                case "l":
                    self.keyBridge.actionPublisher.send(.openLogs)
                    return nil
                case "e":
                    self.keyBridge.actionPublisher.send(.openEditor)
                    return nil
                default:
                    return event
                }
            }

            return event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }
}

private struct QuickSwitcherView: View {
    enum Item: Identifiable, Equatable {
        case project(Project)
        case group(ProjectGroup)

        var id: String {
            switch self {
            case .project(let p): return "p-\(p.id.uuidString)"
            case .group(let g): return "g-\(g.id.uuidString)"
            }
        }
    }

    @ObservedObject var keyBridge: QuickSwitcherKeyBridge
    let onDismiss: () -> Void
    let onOpenProjectInMainWindow: (UUID) -> Void
    let onOpenGroupInMainWindow: (UUID) -> Void

    @EnvironmentObject private var projectStore: ProjectStore
    @EnvironmentObject private var groupStore: GroupStore
    @EnvironmentObject private var processManager: ProcessManager
    @EnvironmentObject private var gitWatcher: GitRepositoryWatcher

    @State private var query = ""
    @State private var selectedIndex = 0
    @FocusState private var isSearchFocused: Bool

    private var items: [Item] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let matchingGroups = groupStore.groups.filter { group in
            q.isEmpty || group.name.lowercased().contains(q)
        }

        let matchingProjects = projectStore.projects.filter { project in
            guard !q.isEmpty else { return true }
            if project.name.lowercased().contains(q) { return true }
            if project.path.lowercased().contains(q) { return true }
            if project.effectiveCommandTemplate.lowercased().contains(q) { return true }
            if project.tags.contains(where: { $0.lowercased().contains(q) }) { return true }
            if let branch = gitWatcher.branchByProjectID[project.id], branch.lowercased().contains(q) { return true }
            if let port = processManager.session(for: project).effectiveActivePort, String(port).contains(q) { return true }
            return false
        }

        let pinned = matchingProjects.filter(\.isPinned)
        let unpinned = matchingProjects.filter { !$0.isPinned }

        return matchingGroups.map(Item.group) + (pinned + unpinned).map(Item.project)
    }

    private var selectedItem: Item? {
        guard !items.isEmpty else { return nil }
        let safeIdx = min(max(0, selectedIndex), items.count - 1)
        return items[safeIdx]
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.title3)
                    .foregroundColor(.secondary)
                    .accessibilityHidden(true)

                TextField("Search projects, groups, ports, tags, or git branches…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($isSearchFocused)
                    .accessibilityLabel("Search projects and groups")

                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search query")
                }

                Text("Esc")
                    .font(.caption2.monospaced())
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.14))
                    .cornerRadius(4)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            Divider()

            if items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "sparkle.magnifyingglass")
                        .font(.title2)
                        .foregroundColor(.secondary)
                        .accessibilityHidden(true)
                    Text("No matching projects or groups")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                                rowView(for: item, index: idx, isSelected: idx == selectedIndex)
                                    .id(item.id)
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: selectedIndex) { newIdx in
                        if newIdx >= 0 && newIdx < items.count {
                            proxy.scrollTo(items[newIdx].id, anchor: .center)
                        }
                    }
                }
            }

            Divider()

            HStack(spacing: 14) {
                shortcutHint(keys: "⏎", label: "Start/Stop")
                shortcutHint(keys: "⌘R", label: "Restart")
                shortcutHint(keys: "⌘B", label: "Browser")
                shortcutHint(keys: "⌘L", label: "Logs")
                shortcutHint(keys: "⌘E", label: "Editor")
                Spacer()
                Button("Stop All") {
                    processManager.stopAll()
                    onDismiss()
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
        }
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.secondary.opacity(0.28), lineWidth: 1)
        )
        .onAppear {
            selectedIndex = 0
            isSearchFocused = true
        }
        .onChange(of: query) { _ in
            selectedIndex = 0
        }
        .onReceive(keyBridge.actionPublisher) { action in
            switch action {
            case .moveUp:
                moveSelection(-1)
            case .moveDown:
                moveSelection(1)
            case .submit:
                toggleSelectedItem()
            case .dismiss:
                onDismiss()
            case .restart:
                restartSelectedItem()
            case .openBrowser:
                openSelectedInBrowser()
            case .openLogs:
                openSelectedInMainWindow()
            case .openEditor:
                openSelectedInEditor()
            }
        }
    }

    @ViewBuilder
    private func rowView(for item: Item, index: Int, isSelected: Bool) -> some View {
        switch item {
        case .group(let group):
            let running = processManager.isGroupRunning(group, projects: projectStore.projects)
            HStack(spacing: 10) {
                Button {
                    selectedIndex = index
                    toggleSelectedItem()
                } label: {
                    HStack(spacing: 10) {
                        GroupIconView(
                            group: group,
                            style: .inline(size: 16, idleColor: .accentColor),
                            isRunning: running
                        )
                        .frame(width: 22)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(group.name)
                                    .font(.subheadline.weight(.semibold))
                                Text("Group")
                                    .font(.caption2.weight(.medium))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(Color.accentColor.opacity(0.16))
                                    .clipShape(Capsule())
                            }
                            Text("\(group.projectIDs.count) projects • \(running ? "Running" : "Stopped")")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }

                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Group \(group.name), \(group.projectIDs.count) projects, \(running ? "Running" : "Stopped")")
                .accessibilityAddTraits(isSelected ? .isSelected : [])

                Button(running ? "Stop" : "Start") {
                    if running {
                        processManager.stopGroup(group, projects: projectStore.projects)
                    } else {
                        processManager.startGroup(group, projects: projectStore.projects)
                    }
                    onDismiss()
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .accessibilityLabel("\(running ? "Stop" : "Start") group \(group.name)")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(isSelected ? Color.accentColor.opacity(0.16) : Color.clear)
            .cornerRadius(7)

        case .project(let project):
            let session = processManager.session(for: project)
            HStack(spacing: 10) {
                Button {
                    selectedIndex = index
                    toggleSelectedItem()
                } label: {
                    HStack(spacing: 10) {
                        ZStack(alignment: .bottomTrailing) {
                            ProjectIconView(project: project, size: 20)
                            Circle()
                                .fill(session.state.statusColor)
                                .frame(width: 7, height: 7)
                                .overlay(
                                    Circle()
                                        .stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 1)
                                )
                                .offset(x: 2, y: 2)
                                .accessibilityHidden(true)
                        }
                        .frame(width: 22)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                if project.isPinned {
                                    Image(systemName: "pin.fill")
                                        .font(.caption2)
                                        .foregroundColor(.accentColor)
                                        .accessibilityHidden(true)
                                }
                                Text(project.name)
                                    .font(.subheadline.weight(.semibold))
                                if let port = session.effectiveActivePort {
                                    Text(":\(String(port))")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundColor(.secondary)
                                }
                                if let branch = gitWatcher.branchByProjectID[project.id] {
                                    Label(branch, systemImage: "arrow.triangle.branch")
                                        .font(.caption2.monospaced())
                                        .foregroundColor(.secondary)
                                }
                            }
                            Text("\(session.state.displayText) • \(project.effectiveCommandTemplate)")
                                .font(.caption2.monospaced())
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(project.name), \(session.state.displayText)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])

                if session.state == .running, let url = session.effectiveBrowserURL {
                    Button {
                        WorkspaceLauncher.openInBrowser(url: url)
                        onDismiss()
                    } label: {
                        Image(systemName: "safari")
                    }
                    .buttonStyle(.borderless)
                    .help("Open in Browser (⌘B)")
                    .accessibilityLabel("Open \(project.name) in Browser")
                }

                Button(session.state.isActive ? "Stop" : "Start") {
                    if session.state.isActive {
                        session.stop()
                    } else {
                        session.start()
                    }
                    onDismiss()
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .accessibilityLabel("\(session.state.isActive ? "Stop" : "Start") \(project.name)")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(isSelected ? Color.accentColor.opacity(0.16) : Color.clear)
            .cornerRadius(7)
        }
    }

    private func shortcutHint(keys: String, label: String) -> some View {
        HStack(spacing: 4) {
            Text(keys)
                .font(.caption2.monospaced().weight(.semibold))
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(Color.secondary.opacity(0.16))
                .cornerRadius(3)
            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    private func moveSelection(_ delta: Int) {
        guard !items.isEmpty else { return }
        selectedIndex = (selectedIndex + delta + items.count) % items.count
    }

    private func toggleSelectedItem() {
        guard let item = selectedItem else { return }
        switch item {
        case .project(let project):
            let session = processManager.session(for: project)
            if session.state.isActive {
                session.stop()
            } else {
                session.start()
            }
        case .group(let group):
            if processManager.isGroupRunning(group, projects: projectStore.projects) {
                processManager.stopGroup(group, projects: projectStore.projects)
            } else {
                processManager.startGroup(group, projects: projectStore.projects)
            }
        }
        onDismiss()
    }

    private func restartSelectedItem() {
        guard let item = selectedItem else { return }
        switch item {
        case .project(let project):
            processManager.session(for: project).restart()
        case .group(let group):
            processManager.stopGroup(group, projects: projectStore.projects)
            let snapshotProjects = projectStore.projects
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                processManager.startGroup(group, projects: snapshotProjects)
            }
        }
        onDismiss()
    }

    private func openSelectedInBrowser() {
        guard case .project(let project) = selectedItem,
              let url = processManager.session(for: project).effectiveBrowserURL else { return }
        WorkspaceLauncher.openInBrowser(url: url)
        onDismiss()
    }

    private func openSelectedInMainWindow() {
        guard let item = selectedItem else { return }
        switch item {
        case .project(let project):
            onOpenProjectInMainWindow(project.id)
        case .group(let group):
            onOpenGroupInMainWindow(group.id)
        }
    }

    private func openSelectedInEditor() {
        guard case .project(let project) = selectedItem else { return }
        _ = WorkspaceLauncher.openInEditor(path: project.path)
        onDismiss()
    }
}
