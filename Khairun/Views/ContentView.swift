import AppKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var projectStore: ProjectStore
    @EnvironmentObject private var groupStore: GroupStore
    @EnvironmentObject private var processManager: ProcessManager
    @EnvironmentObject private var gitWatcher: GitRepositoryWatcher
    @EnvironmentObject private var tailscaleService: TailscaleService
    @EnvironmentObject private var router: AppCommandRouter
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    enum SidebarSelection: Hashable {
        case project(UUID)
        case group(UUID)
    }

    enum SidebarProjectFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case running = "Running"
        case crashed = "Crashed"
        case pinned = "Pinned"

        var id: String { rawValue }
    }

    @State private var selection: SidebarSelection?
    @AppStorage("khairun.sidebar.projectsExpanded") private var isProjectsExpanded = true
    @AppStorage("khairun.sidebar.groupsExpanded") private var isGroupsExpanded = true
    @State private var sidebarSearchText = ""
    @State private var sidebarFilter: SidebarProjectFilter = .all
    @State private var isShowingAddSheet = false
    @State private var editingProject: Project?
    @State private var deletingProject: Project?

    @State private var isShowingAddGroupSheet = false
    @State private var editingGroup: ProjectGroup?
    @State private var iconEditingProject: Project?
    @State private var iconEditingGroup: ProjectGroup?

    @State private var importPreviewPayload: ImportedConfigPayload?
    @State private var importErrorMessage: String?
    @State private var scanFolderPayload: ScanFolderPayload?

    private struct ImportedConfigPayload: Identifiable {
        let id = UUID()
        let fileURL: URL
        let configFile: ProjectConfigFile
    }

    private struct ScanFolderPayload: Identifiable {
        let id = UUID()
        let folderURL: URL
    }

    private var isSidebarFilteringActive: Bool {
        !sidebarSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sidebarFilter != .all
    }

    private var filteredProjects: [Project] {
        let query = sidebarSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let matching = projectStore.projects.filter { project in
            let session = processManager.session(for: project)

            switch sidebarFilter {
            case .all:
                break
            case .running:
                guard session.state.isActive else { return false }
            case .crashed:
                if case .crashed = session.state {
                    break
                } else {
                    return false
                }
            case .pinned:
                guard project.isPinned else { return false }
            }

            guard !query.isEmpty else { return true }

            if project.name.lowercased().contains(query) { return true }
            if project.path.lowercased().contains(query) { return true }
            if project.effectiveCommandTemplate.lowercased().contains(query) { return true }
            if let port = session.effectiveActivePort, String(port).contains(query) { return true }
            if project.tags.contains(where: { $0.lowercased().contains(query) }) { return true }
            return false
        }

        let pinned = matching.filter(\.isPinned)
        let unpinned = matching.filter { !$0.isPinned }
        return pinned + unpinned
    }

    private var filteredGroups: [ProjectGroup] {
        let query = sidebarSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return groupStore.groups }
        return groupStore.groups.filter { $0.name.lowercased().contains(query) }
    }

    private var selectedProject: Project? {
        guard case .project(let id) = selection else { return nil }
        return projectStore.projects.first { $0.id == id }
    }

    private var selectedGroup: ProjectGroup? {
        guard case .group(let id) = selection else { return nil }
        return groupStore.groups.first { $0.id == id }
    }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                sidebarSearchHeader
                Divider()
                List(selection: $selection) {
                    Section {
                        if isProjectsExpanded {
                            ForEach(filteredProjects) { project in
                                let session = processManager.session(for: project)
                                let projectIndex = projectStore.projects.firstIndex(where: { $0.id == project.id })
                                let funnelExposure = tailscaleService.activeExposure(for: project.id)
                                ProjectSidebarRow(
                                    project: project,
                                    session: session,
                                    gitBranch: gitWatcher.branchByProjectID[project.id],
                                    funnelExposure: funnelExposure
                                )
                                    .tag(SidebarSelection.project(project.id))
                                    .contextMenu {
                                        if session.state.isActive {
                                            Button("Stop") {
                                                session.stop()
                                            }
                                            Button("Restart") {
                                                session.restart()
                                            }
                                        } else {
                                            Button("Start") {
                                                session.start()
                                            }
                                        }
                                        if session.state == .running, let activePort = session.effectiveActivePort {
                                            if let funnelExposure {
                                                Button("Copy Public Funnel URL") {
                                                    NSPasteboard.general.clearContents()
                                                    NSPasteboard.general.setString(funnelExposure.publicURL.absoluteString, forType: .string)
                                                }
                                                Button("Stop Tailscale Funnel") {
                                                    tailscaleService.unexpose(projectID: project.id)
                                                }
                                            } else {
                                                Button("Expose via Tailscale Funnel") {
                                                    tailscaleService.expose(project: project, localPort: activePort)
                                                }
                                            }
                                        }
                                        Divider()
                                        Button(project.isPinned ? "Unpin Project" : "Pin Project") {
                                            var updated = project
                                            updated.isPinned.toggle()
                                            projectStore.update(updated)
                                        }
                                        if !isSidebarFilteringActive, let idx = projectIndex {
                                            Button("Move Up") {
                                                projectStore.move(fromOffsets: IndexSet(integer: idx), toOffset: idx - 1)
                                            }
                                            .disabled(idx == 0)

                                            Button("Move Down") {
                                                projectStore.move(fromOffsets: IndexSet(integer: idx), toOffset: idx + 2)
                                            }
                                            .disabled(idx >= projectStore.projects.count - 1)
                                        }
                                        Divider()
                                        Button("Change Icon…") {
                                            iconEditingProject = project
                                        }
                                        if project.customIcon != nil {
                                            Button("Reset Icon to Default") {
                                                var updated = project
                                                updated.customIcon = nil
                                                projectStore.update(updated)
                                                _ = processManager.session(for: updated)
                                            }
                                        }
                                        Divider()
                                        Button("Edit") {
                                            editingProject = project
                                        }
                                        Button("Delete", role: .destructive) {
                                            deletingProject = project
                                        }
                                    }
                            }
                            .onMove { indices, newOffset in
                                guard !isSidebarFilteringActive else { return }
                                projectStore.move(fromOffsets: indices, toOffset: newOffset)
                            }
                        }
                    } header: {
                        CollapsibleSectionHeader(
                            title: "Projects",
                            count: filteredProjects.count,
                            isExpanded: $isProjectsExpanded
                        )
                    }

                    if !filteredGroups.isEmpty {
                        Section {
                            if isGroupsExpanded {
                                ForEach(filteredGroups) { group in
                                    GroupSidebarRow(
                                        group: group,
                                        isRunning: processManager.isGroupRunning(group, projects: projectStore.projects)
                                    )
                                    .tag(SidebarSelection.group(group.id))
                                    .contextMenu {
                                        Button("Change Icon…") {
                                            iconEditingGroup = group
                                        }
                                        if group.customIcon != nil {
                                            Button("Reset Icon to Default") {
                                                var updated = group
                                                updated.customIcon = nil
                                                groupStore.update(updated)
                                            }
                                        }
                                        Divider()
                                        Button("Edit Group") {
                                            editingGroup = group
                                        }
                                        Button("Delete Group", role: .destructive) {
                                            if selection == .group(group.id) {
                                                selection = nil
                                            }
                                            groupStore.delete(group)
                                        }
                                    }
                                }
                            }
                        } header: {
                            CollapsibleSectionHeader(
                                title: "Groups / Profiles",
                                count: filteredGroups.count,
                                isExpanded: $isGroupsExpanded
                            )
                        }
                    }
                }
            }
            .navigationTitle("Khairun")
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        isShowingAddGroupSheet = true
                    } label: {
                        Label("Add Group", systemImage: "folder.badge.plus")
                    }
                    .help("Add Group / Profile")
                    .disabled(projectStore.projects.isEmpty)

                    Button {
                        pickFolderToScanWorkspace()
                    } label: {
                        Label("Scan Workspace", systemImage: "doc.text.magnifyingglass")
                    }
                    .help("Scan Parent Workspace Folder for Projects")

                    Button {
                        importConfigFromFolder()
                    } label: {
                        Label("Import from Folder", systemImage: "square.and.arrow.down")
                    }
                    .help("Import from khairun.json")

                    Button {
                        isShowingAddSheet = true
                    } label: {
                        Label("Add Project", systemImage: "plus")
                    }
                    .help("Add Project")
                    .keyboardShortcut("n", modifiers: .command)

                    if #available(macOS 14.0, *) {
                        SettingsLink {
                            Label("Settings", systemImage: "gearshape")
                        }
                        .help("Settings (⌘,)")
                    } else {
                        Button {
                            openNativeSettings()
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }
                        .help("Settings (⌘,)")
                    }
                }
            }
        } detail: {
            VStack(spacing: 0) {
                if !processManager.detectedOrphans.isEmpty {
                    orphanBanner
                    Divider()
                }

                if let project = selectedProject {
                    ProjectDetailView(
                        project: project,
                        session: processManager.session(for: project)
                    )
                } else if let group = selectedGroup {
                    GroupDetailView(
                        group: group,
                        onSelectProject: { projectID in
                            selection = .project(projectID)
                        },
                        onDeleted: {
                            selection = nil
                        }
                    )
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "terminal")
                            .font(.largeTitle)
                            .foregroundColor(.secondary)
                            .accessibilityHidden(true)
                        Text("Select a project or group, or add a new one")
                            .font(.headline)
                            .foregroundColor(.secondary)
                        HStack(spacing: 10) {
                            Button("Add Project") {
                                isShowingAddSheet = true
                            }
                            .buttonStyle(.borderedProminent)

                            Button("Scan Workspace…") {
                                pickFolderToScanWorkspace()
                            }
                            .buttonStyle(.bordered)

                            if !projectStore.projects.isEmpty {
                                Button("Add Group") {
                                    isShowingAddGroupSheet = true
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .sheet(isPresented: $isShowingAddSheet) {
            ProjectFormView(existingProject: nil) { newProject in
                projectStore.add(newProject)
                isProjectsExpanded = true
                selection = .project(newProject.id)
            }
        }
        .sheet(item: $editingProject) { project in
            ProjectFormView(existingProject: project) { updated in
                projectStore.update(updated)
                _ = processManager.session(for: updated)
            }
        }
        .sheet(isPresented: $isShowingAddGroupSheet) {
            GroupFormView(existingGroup: nil, availableProjects: projectStore.projects) { group in
                groupStore.add(group)
                isGroupsExpanded = true
                selection = .group(group.id)
            }
        }
        .sheet(item: $editingGroup) { group in
            GroupFormView(existingGroup: group, availableProjects: projectStore.projects) { updated in
                groupStore.update(updated)
            }
        }
        .sheet(item: $iconEditingProject) { project in
            IconPickerSheet(
                itemName: project.name,
                initialIcon: project.customIcon,
                target: .project(fallbackStack: ProjectTechStack.detect(for: project))
            ) { newIcon in
                var updated = projectStore.projects.first(where: { $0.id == project.id }) ?? project
                updated.customIcon = newIcon
                projectStore.update(updated)
                _ = processManager.session(for: updated)
            }
        }
        .sheet(item: $iconEditingGroup) { group in
            IconPickerSheet(
                itemName: group.name,
                initialIcon: group.customIcon,
                target: .group
            ) { newIcon in
                var updated = groupStore.groups.first(where: { $0.id == group.id }) ?? group
                updated.customIcon = newIcon
                groupStore.update(updated)
            }
        }
        .sheet(item: $importPreviewPayload) { payload in
            ImportConfigSheet(
                fileURL: payload.fileURL,
                configFile: payload.configFile,
                existingProjects: projectStore.projects
            ) { selectedEntries in
                applyImportedEntries(selectedEntries, from: payload.fileURL)
            }
        }
        .sheet(item: $scanFolderPayload) { payload in
            WorkspaceScanSheet(
                rootFolderURL: payload.folderURL,
                existingProjects: projectStore.projects
            ) { importedProjects, optionalGroupName in
                applyScannedProjects(importedProjects, groupName: optionalGroupName)
            }
        }
        .onChange(of: router.requestedProjectID) { newID in
            if let newID {
                isProjectsExpanded = true
                selection = .project(newID)
                router.requestedProjectID = nil
            }
        }
        .onChange(of: router.requestedGroupID) { newID in
            if let newID {
                isGroupsExpanded = true
                selection = .group(newID)
                router.requestedGroupID = nil
            }
        }
        .alert(
            "Unable to Import Configuration",
            isPresented: Binding(
                get: { importErrorMessage != nil },
                set: { if !$0 { importErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                importErrorMessage = nil
            }
        } message: {
            Text(importErrorMessage ?? "")
        }
        .confirmationDialog(
            "Delete project \"\(deletingProject?.name ?? "")\"?",
            isPresented: Binding(
                get: { deletingProject != nil },
                set: { if !$0 { deletingProject = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let target = deletingProject {
                    processManager.removeSession(for: target.id)
                    groupStore.removeProjectReferences(projectID: target.id)
                    projectStore.delete(target)
                    if selection == .project(target.id) {
                        selection = nil
                    }
                    deletingProject = nil
                }
            }
            Button("Cancel", role: .cancel) {
                deletingProject = nil
            }
        } message: {
            Text("If the project is currently running, its process will be stopped first.")
        }
    }

    private var sidebarSearchHeader: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                    .font(.caption)
                    .accessibilityHidden(true)
                TextField("Search name, port, tag…", text: $sidebarSearchText)
                    .textFieldStyle(.plain)
                    .font(.caption)
                    .accessibilityLabel("Search projects and groups")
                if !sidebarSearchText.isEmpty {
                    Button {
                        sidebarSearchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
            )

            Picker("Filter Projects", selection: $sidebarFilter) {
                ForEach(SidebarProjectFilter.allCases) { filter in
                    Text(filter.rawValue).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private func pickFolderToScanWorkspace() {
        let panel = NSOpenPanel()
        panel.title = "Scan Parent Workspace Folder"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Scan Folder"

        guard panel.runModal() == .OK, let folderURL = panel.url else { return }
        scanFolderPayload = ScanFolderPayload(folderURL: folderURL)
    }

    private func applyScannedProjects(_ importedProjects: [Project], groupName: String?) {
        var addedIDs: [UUID] = []
        for project in importedProjects {
            projectStore.add(project)
            addedIDs.append(project.id)
        }

        isProjectsExpanded = true

        if let groupName, addedIDs.count >= 2 {
            var group = ProjectGroup(name: groupName, projectIDs: addedIDs)
            group.nodePositions = group.autoLayoutPositions()
            groupStore.add(group)
            isGroupsExpanded = true
            selection = .group(group.id)
        } else if let firstID = addedIDs.first {
            selection = .project(firstID)
        }
    }

    private func openNativeSettings() {
        if !NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil) {
            _ = NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
        }
    }

    private func importConfigFromFolder() {
        let panel = NSOpenPanel()
        panel.title = "Import Repository Configuration"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose Folder"

        guard panel.runModal() == .OK, let folderURL = panel.url else { return }

        guard let configURL = ProjectConfigService.findConfigFile(in: folderURL.path) else {
            importErrorMessage = "No \(ProjectConfigFile.primaryFileName) or .khairun.json file was found in \(folderURL.lastPathComponent)."
            return
        }

        do {
            let loaded = try ProjectConfigService.load(from: configURL)
            guard !loaded.configurations.isEmpty else {
                importErrorMessage = "The configuration file \(configURL.lastPathComponent) contains no entries."
                return
            }
            importPreviewPayload = ImportedConfigPayload(fileURL: configURL, configFile: loaded)
        } catch {
            importErrorMessage = error.localizedDescription
        }
    }

    private func applyImportedEntries(_ entries: [ProjectConfigEntry], from fileURL: URL) {
        var firstImportedID: UUID?

        for entry in entries {
            let candidate = entry.toProject(configFileURL: fileURL)
            let existingMatch = projectStore.projects.first { existing in
                let samePath = AppSettings.canonicalFolderPath(existing.path) == AppSettings.canonicalFolderPath(candidate.path)
                let sameName = (existing.configEntryName ?? existing.name) == entry.name
                return samePath && sameName
            }

            if let existingMatch {
                let updated = entry.toProject(configFileURL: fileURL, existingLocal: existingMatch)
                projectStore.update(updated)
                _ = processManager.session(for: updated)
                if firstImportedID == nil { firstImportedID = updated.id }
            } else {
                projectStore.add(candidate)
                if firstImportedID == nil { firstImportedID = candidate.id }
            }
        }

        if let firstImportedID {
            isProjectsExpanded = true
            selection = .project(firstImportedID)
        }
    }

    private var orphanBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.shield.fill")
                .foregroundColor(.orange)
                .font(.title3)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Found \(processManager.detectedOrphans.count) leftover \(processManager.detectedOrphans.count == 1 ? "process" : "processes") from a previous session")
                    .font(.subheadline.weight(.semibold))
                Text(processManager.detectedOrphans.map { "\($0.projectName) (PID \(String($0.pid)))" }.joined(separator: ", "))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            Button("Stop All") {
                processManager.killAllOrphans()
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)

            Button("Re-attach") {
                processManager.reattachOrphans(using: projectStore.projects)
            }
            .controlSize(.small)

            Button("Dismiss") {
                processManager.dismissOrphans()
            }
            .controlSize(.small)
        }
        .padding(12)
        .background(Color.orange.opacity(colorSchemeContrast == .increased ? 0.22 : 0.12))
    }
}

private struct CollapsibleSectionHeader: View {
    let title: String
    let count: Int
    @Binding var isExpanded: Bool

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                isExpanded.toggle()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(.secondary)
                    .frame(width: 10)
                    .accessibilityHidden(true)

                Text(title)

                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(isExpanded ? "expanded" : "collapsed"), \(count) items")
        .accessibilityHint("Double-click or press to \(isExpanded ? "collapse" : "expand")")
    }
}

private struct ProjectSidebarRow: View {
    let project: Project
    @ObservedObject var session: RunnerSession
    let gitBranch: String?
    let funnelExposure: TailscaleExposure?

    private var techStack: ProjectTechStack {
        ProjectTechStack.detect(for: project)
    }

    var body: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                ProjectIconView(project: project, size: 24)
                Circle()
                    .fill(session.state.statusColor)
                    .frame(width: 8, height: 8)
                    .overlay(
                        Circle()
                            .stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 1.5)
                    )
                    .offset(x: 2, y: 2)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if project.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundColor(.accentColor)
                            .accessibilityHidden(true)
                    }
                    Text(project.name)
                        .font(.body)
                        .lineLimit(1)
                    if let funnelExposure {
                        Image(systemName: "globe")
                            .font(.caption2)
                            .foregroundColor(.teal)
                            .help("Public via Tailscale Funnel: \(funnelExposure.publicURL.absoluteString)")
                            .accessibilityLabel("Exposed publicly via Tailscale Funnel")
                    }
                }
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)

                if !project.tags.isEmpty || gitBranch != nil {
                    HStack(spacing: 4) {
                        if let gitBranch {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.triangle.branch")
                                    .font(.caption2)
                                    .accessibilityHidden(true)
                                Text(gitBranch)
                                    .font(.caption2.monospaced().weight(.medium))
                                    .lineLimit(1)
                            }
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.1))
                            .clipShape(Capsule())
                        }
                        ForEach(project.tags.prefix(3), id: \.self) { tag in
                            Text(tag)
                                .font(.caption2.weight(.medium))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Color.secondary.opacity(0.12))
                                .clipShape(Capsule())
                        }
                    }
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(project.name), \(techStack.displayName)")
        .accessibilityValue(subtitle)
    }

    private var subtitle: String {
        if let urlString = session.effectiveBrowserURL?.absoluteString {
            return "\(session.state.displayText) • \(urlString)"
        }
        return session.state.displayText
    }
}

private struct GroupSidebarRow: View {
    let group: ProjectGroup
    let isRunning: Bool

    var body: some View {
        HStack(spacing: 8) {
            GroupIconView(
                group: group,
                style: .inline(size: 16, idleColor: .secondary),
                isRunning: isRunning
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(group.name)
                    .font(.body)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()
        }
        .padding(.vertical, 2)
    }

    private var subtitle: String {
        let countLabel = "\(group.projectIDs.count) \(group.projectIDs.count == 1 ? "project" : "projects")"
        return isRunning ? "Running • \(countLabel)" : countLabel
    }
}

private struct ImportConfigSheet: View {
    let fileURL: URL
    let configFile: ProjectConfigFile
    let existingProjects: [Project]
    let onImport: ([ProjectConfigEntry]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedNames: Set<String>

    init(
        fileURL: URL,
        configFile: ProjectConfigFile,
        existingProjects: [Project],
        onImport: @escaping ([ProjectConfigEntry]) -> Void
    ) {
        self.fileURL = fileURL
        self.configFile = configFile
        self.existingProjects = existingProjects
        self.onImport = onImport
        _selectedNames = State(initialValue: Set(configFile.configurations.map(\.name)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Import from \(fileURL.lastPathComponent)")
                    .font(.headline)
                Text(shortenHome(fileURL.path))
                    .font(.caption.monospaced())
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            HStack(spacing: 8) {
                Image(systemName: "shield.lefthalf.filled")
                    .foregroundColor(.orange)
                    .accessibilityHidden(true)
                Text("Review the commands and before-launch tasks below before importing. Configurations are never executed automatically.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.orange.opacity(0.1))
            .cornerRadius(6)

            List {
                ForEach(configFile.configurations) { entry in
                    let isSelected = selectedNames.contains(entry.name)
                    let isExisting = matchingExistingProject(for: entry) != nil

                    HStack(alignment: .top, spacing: 10) {
                        Toggle(entry.name, isOn: Binding(
                            get: { isSelected },
                            set: { checked in
                                if checked {
                                    selectedNames.insert(entry.name)
                                } else {
                                    selectedNames.remove(entry.name)
                                }
                            }
                        ))
                        .toggleStyle(.checkbox)
                        .labelsHidden()
                        .padding(.top, 2)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(entry.name)
                                    .font(.subheadline.weight(.semibold))
                                if isExisting {
                                    Text("Will update existing")
                                        .font(.caption2.weight(.medium))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(Color.accentColor.opacity(0.15))
                                        .clipShape(Capsule())
                                }
                                Spacer()
                                if let port = entry.port {
                                    Text("Port \(String(port))")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                            }

                            Text(entry.previewCommand(configFileURL: fileURL))
                                .font(.caption.monospaced())
                                .foregroundColor(.primary)
                                .lineLimit(2)

                            HStack(spacing: 10) {
                                Text("cwd: \(entry.cwd ?? ".")")
                                    .font(.caption2.monospaced())
                                    .foregroundColor(.secondary)

                                if let tasks = entry.beforeLaunch, !tasks.isEmpty {
                                    Text("Before launch: \(tasks.map(\.command).joined(separator: " && "))")
                                        .font(.caption2.monospaced())
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .listStyle(.inset)
            .frame(minHeight: 180, maxHeight: 320)

            HStack {
                Button("Select All") {
                    selectedNames = Set(configFile.configurations.map(\.name))
                }
                .controlSize(.small)

                Button("Deselect All") {
                    selectedNames.removeAll()
                }
                .controlSize(.small)

                Spacer()

                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Import Selected (\(selectedNames.count))") {
                    let chosen = configFile.configurations.filter { selectedNames.contains($0.name) }
                    onImport(chosen)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(selectedNames.isEmpty)
            }
        }
        .padding(16)
        .frame(minWidth: 520, idealWidth: 580, minHeight: 360, idealHeight: 440)
    }

    private func matchingExistingProject(for entry: ProjectConfigEntry) -> Project? {
        let candidate = entry.toProject(configFileURL: fileURL)
        return existingProjects.first { existing in
            let samePath = AppSettings.canonicalFolderPath(existing.path) == AppSettings.canonicalFolderPath(candidate.path)
            let sameName = (existing.configEntryName ?? existing.name) == entry.name
            return samePath && sameName
        }
    }

    private func shortenHome(_ fullPath: String) -> String {
        let home = NSHomeDirectory()
        if fullPath.hasPrefix(home) {
            return "~" + fullPath.dropFirst(home.count)
        }
        return fullPath
    }
}
