import SwiftUI

struct GroupDetailView: View {
    let group: ProjectGroup
    let onSelectProject: (UUID) -> Void
    let onDeleted: () -> Void

    @EnvironmentObject private var projectStore: ProjectStore
    @EnvironmentObject private var groupStore: GroupStore
    @EnvironmentObject private var processManager: ProcessManager
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    enum GroupTab: String, CaseIterable, Identifiable {
        case canvas = "Diagram"
        case combinedLogs = "Combined Logs"

        var id: String { rawValue }
    }

    @State private var activeTab: GroupTab = .canvas
    @State private var isShowingEditSheet = false
    @State private var isShowingIconPicker = false
    @State private var isConfirmingDelete = false
    @State private var confirmingExternalKillItem: ProcessManager.GroupPortConflict?
    @State private var selectedConnectionID: UUID?
    @State private var selectedNodeID: UUID?
    @State private var zoomScale: CGFloat = 1.0

    private var currentGroup: ProjectGroup {
        groupStore.groups.first(where: { $0.id == group.id }) ?? group
    }

    private var resolvedProjects: [Project] {
        let projectMap = Dictionary(uniqueKeysWithValues: projectStore.projects.map { ($0.id, $0) })
        var seen = Set<UUID>()
        return currentGroup.projectIDs.compactMap { id in
            guard seen.insert(id).inserted else { return nil }
            return projectMap[id]
        }
    }

    private var validConnections: [GroupConnection] {
        currentGroup.validConnections()
    }

    private var executionLevels: [[UUID]] {
        currentGroup.executionLevels()
    }

    private var isGroupRunning: Bool {
        processManager.isGroupRunning(currentGroup, projects: projectStore.projects)
    }

    private var runningCount: Int {
        processManager.groupRunningCount(currentGroup, projects: projectStore.projects)
    }

    private var groupConflicts: [ProcessManager.GroupPortConflict] {
        processManager.groupPortConflicts(for: currentGroup, projects: projectStore.projects)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                headerView

                ForEach(groupConflicts) { item in
                    groupPortConflictBanner(item)
                }

                actionBar
            }
            .padding(16)

            Divider()

            if resolvedProjects.isEmpty {
                emptyProjectsState
            } else if activeTab == .canvas {
                GroupGraphCanvasView(
                    group: currentGroup,
                    projects: resolvedProjects,
                    selectedConnectionID: $selectedConnectionID,
                    selectedNodeID: $selectedNodeID,
                    zoomScale: zoomScale,
                    onSelectProject: onSelectProject
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GroupCombinedLogView(
                    group: currentGroup,
                    projects: resolvedProjects
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if activeTab == .canvas {
                Divider()
                executionWaveFooter
            }
        }
        .sheet(isPresented: $isShowingEditSheet) {
            GroupFormView(existingGroup: currentGroup, availableProjects: projectStore.projects) { updated in
                groupStore.update(updated)
            }
        }
        .confirmationDialog(
            "Delete group \"\(currentGroup.name)\"?",
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                groupStore.delete(currentGroup)
                onDeleted()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Projects in this group will not be deleted.")
        }
        .alert(
            "Stop External Process?",
            isPresented: Binding(
                get: { confirmingExternalKillItem != nil },
                set: { if !$0 { confirmingExternalKillItem = nil } }
            ),
            presenting: confirmingExternalKillItem
        ) { target in
            Button("Kill Process", role: .destructive) {
                target.session.killConflictingProcessAndStart()
                confirmingExternalKillItem = nil
            }
            Button("Cancel", role: .cancel) {
                confirmingExternalKillItem = nil
            }
        } message: { target in
            Text("Port \(String(target.conflict.port)) is in use by \"\(target.conflict.processName)\" (PID \(String(target.conflict.pid))), which is not owned by Khairun. Are you sure you want to terminate it?")
        }
        .onChange(of: currentGroup.id) { _ in
            selectedConnectionID = nil
            selectedNodeID = nil
        }
        .onChange(of: validConnections) { connections in
            if let selectedID = selectedConnectionID,
               !connections.contains(where: { $0.id == selectedID }) {
                selectedConnectionID = nil
            }
        }
    }

    // MARK: - Header

    private var headerView: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                isShowingIconPicker = true
            } label: {
                GroupIconView(
                    group: currentGroup,
                    style: .badge(size: 38),
                    isRunning: isGroupRunning
                )
            }
            .buttonStyle(.plain)
            .help("Click to change group icon")
            .accessibilityLabel("Change icon for group \(currentGroup.name)")
            .padding(.top, 2)
            .popover(isPresented: $isShowingIconPicker, arrowEdge: .bottom) {
                IconPickerView(
                    selection: Binding(
                        get: { currentGroup.customIcon },
                        set: { newIcon in
                            var updated = currentGroup
                            updated.customIcon = newIcon
                            groupStore.update(updated)
                        }
                    ),
                    target: .group
                )
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(currentGroup.name)
                        .font(.title2.bold())
                    statusBadge
                }

                HStack(spacing: 12) {
                    Label(
                        "\(resolvedProjects.count) \(resolvedProjects.count == 1 ? "project" : "projects")",
                        systemImage: "shippingbox"
                    )
                    Label(
                        "\(validConnections.count) \(validConnections.count == 1 ? "link" : "links")",
                        systemImage: "point.topleft.down.curvedto.point.bottomright.up"
                    )
                    Label(
                        String(format: "%.1fs wave delay", currentGroup.startDelaySeconds),
                        systemImage: "timer"
                    )
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }

            Spacer()

            HStack(spacing: 6) {
                Button("Edit") {
                    isShowingEditSheet = true
                }
                Button("Delete", role: .destructive) {
                    isConfirmingDelete = true
                }
            }
        }
    }

    private var statusBadge: some View {
        let active = isGroupRunning
        let dotColor: Color = active ? .green : .secondary
        let label = active ? "\(runningCount)/\(resolvedProjects.count) Running" : "Stopped"

        return HStack(spacing: 5) {
            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundColor(.primary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .background(Color.secondary.opacity(colorSchemeContrast == .increased ? 0.22 : 0.12))
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(dotColor.opacity(colorSchemeContrast == .increased ? 0.85 : 0.5), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Group status: \(label)")
    }

    private func groupPortConflictBanner(_ item: ProcessManager.GroupPortConflict) -> some View {
        let conflict = item.conflict
        return HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
                .font(.title3)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(item.project.name): Port \(String(conflict.port)) is already in use")
                    .font(.subheadline.weight(.semibold))
                Text("Used by \(conflict.processName) (PID \(String(conflict.pid)))\(conflict.isOwnedByKhairun ? " — Khairun process" : " — external process").")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button("Kill & Start") {
                if conflict.isOwnedByKhairun {
                    item.session.killConflictingProcessAndStart()
                } else {
                    confirmingExternalKillItem = item
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)

            Button("Open Project") {
                onSelectProject(item.project.id)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button("Dismiss") {
                item.session.dismissPortConflict()
            }
            .controlSize(.small)
        }
        .padding(10)
        .background(Color.orange.opacity(colorSchemeContrast == .increased ? 0.22 : 0.12))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.orange.opacity(colorSchemeContrast == .increased ? 0.7 : 0.4), lineWidth: 1)
        )
    }

    // MARK: - Action Bar

    private var actionBar: some View {
        HStack(spacing: 8) {
            if isGroupRunning {
                Button {
                    processManager.stopGroup(currentGroup, projects: projectStore.projects)
                } label: {
                    Label("Stop Group", systemImage: "stop.fill")
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(".", modifiers: .command)

                Button {
                    processManager.stopGroup(currentGroup, projects: projectStore.projects)
                    let groupSnapshot = currentGroup
                    let projectsSnapshot = projectStore.projects
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        processManager.startGroup(groupSnapshot, projects: projectsSnapshot)
                    }
                } label: {
                    Label("Restart", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
            } else {
                Button {
                    processManager.startGroup(currentGroup, projects: projectStore.projects)
                } label: {
                    Label("Start Group", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(resolvedProjects.isEmpty)
                .keyboardShortcut("r", modifiers: .command)
            }

            Divider()
                .frame(height: 18)
                .padding(.horizontal, 2)

            Picker("Group View", selection: $activeTab) {
                ForEach(GroupTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            if activeTab == .canvas {
                Divider()
                    .frame(height: 18)
                    .padding(.horizontal, 4)

                Menu {
                    Button {
                        groupStore.applyAutoLayout(groupID: currentGroup.id)
                    } label: {
                        Label("Auto Layout", systemImage: "rectangle.3.group")
                    }
                    .disabled(resolvedProjects.isEmpty)

                    Button {
                        groupStore.chainConnectionsInOrder(groupID: currentGroup.id)
                        groupStore.applyAutoLayout(groupID: currentGroup.id)
                    } label: {
                        Label("Chain in Execution Order", systemImage: "link")
                    }
                    .disabled(resolvedProjects.count < 2)

                    Divider()

                    Button(role: .destructive) {
                        selectedConnectionID = nil
                        groupStore.clearConnections(groupID: currentGroup.id)
                    } label: {
                        Label("Clear All Links", systemImage: "xmark.circle")
                    }
                    .disabled(validConnections.isEmpty)
                } label: {
                    Label("Graph", systemImage: "slider.horizontal.3")
                }
                .fixedSize()
                .help("Arrange nodes or manage dependency links")

                if let selectedConnectionID {
                    Button(role: .destructive) {
                        groupStore.removeConnection(groupID: currentGroup.id, connectionID: selectedConnectionID)
                        self.selectedConnectionID = nil
                    } label: {
                        Label("Delete Link", systemImage: "trash")
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                }
            }

            Spacer()

            if activeTab == .canvas {
                HStack(spacing: 4) {
                    Button {
                        zoomScale = max(0.6, (zoomScale - 0.1).rounded(toPlaces: 2))
                    } label: {
                        Image(systemName: "minus.magnifyingglass")
                    }
                    .buttonStyle(.borderless)
                    .disabled(zoomScale <= 0.61)
                    .help("Zoom Out")
                    .accessibilityLabel("Zoom Out")

                    Button("\(Int((zoomScale * 100).rounded()))%") {
                        zoomScale = 1.0
                    }
                    .buttonStyle(.borderless)
                    .font(.caption.monospacedDigit())
                    .frame(minWidth: 40)
                    .help("Reset Zoom to 100%")
                    .accessibilityLabel("Reset zoom to 100 percent")

                    Button {
                        zoomScale = min(1.6, (zoomScale + 0.1).rounded(toPlaces: 2))
                    } label: {
                        Image(systemName: "plus.magnifyingglass")
                    }
                    .buttonStyle(.borderless)
                    .disabled(zoomScale >= 1.59)
                    .help("Zoom In")
                    .accessibilityLabel("Zoom In")
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.secondary.opacity(0.09))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
        }
    }

    // MARK: - Empty State

    private var emptyProjectsState: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.stack.3d.up.slash")
                .font(.largeTitle)
                .foregroundColor(.secondary)
                .accessibilityHidden(true)
            Text("No projects in this group")
                .font(.headline)
                .foregroundColor(.secondary)
            Text("Edit this group to add projects and configure their dependency graph.")
                .font(.caption)
                .foregroundColor(.secondary)
            Button("Edit Group") {
                isShowingEditSheet = true
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer

    private var executionWaveFooter: some View {
        let projectMap = Dictionary(uniqueKeysWithValues: resolvedProjects.map { ($0.id, $0) })

        return HStack(spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if executionLevels.isEmpty {
                        Text("No execution waves")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(Array(executionLevels.enumerated()), id: \.offset) { waveIdx, ids in
                            if waveIdx > 0 {
                                Image(systemName: "arrow.right")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            let names = ids.compactMap { projectMap[$0]?.name }.joined(separator: ", ")
                            let delayBadge = waveIdx > 0 && currentGroup.startDelaySeconds > 0
                                ? String(format: " (+%.1fs)", Double(waveIdx) * currentGroup.startDelaySeconds)
                                : ""
                            Text("Wave \(waveIdx + 1)\(delayBadge): \(names)")
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.secondary.opacity(0.11))
                                .clipShape(Capsule())
                        }
                    }
                }
            }

            Spacer(minLength: 8)

            Text("Drag nodes • Drag right port → left port to link • Double-click node for logs")
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private extension CGFloat {
    func rounded(toPlaces places: Int) -> CGFloat {
        let divisor = pow(10.0, CGFloat(places))
        return (self * divisor).rounded() / divisor
    }
}
