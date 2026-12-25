import AppKit
import SwiftUI

struct ProjectDetailView: View {
    let project: Project
    @ObservedObject var session: RunnerSession

    @EnvironmentObject private var projectStore: ProjectStore
    @EnvironmentObject private var groupStore: GroupStore
    @EnvironmentObject private var processManager: ProcessManager
    @EnvironmentObject private var gitWatcher: GitRepositoryWatcher
    @EnvironmentObject private var tailscaleService: TailscaleService
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @AppStorage(AppSettings.preferredEditorKey) private var preferredEditorRaw = PreferredEditor.vscode.rawValue
    @AppStorage(AppSettings.preferredTerminalKey) private var preferredTerminalRaw = PreferredTerminal.terminal.rawValue
    @State private var isShowingEditSheet = false
    @State private var isShowingIconPicker = false
    @State private var isShowingBranchPopover = false
    @State private var isConfirmingDelete = false
    @State private var isConfirmingExternalKill = false
    @State private var launchError: String?
    @State private var didCopyFunnelURL = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerView

            if let conflict = session.portConflict {
                portConflictBanner(conflict)
            }

            if let switchedBranch = gitWatcher.branchChangedNoticeByProjectID[project.id], session.state.isActive {
                branchChangedBanner(branch: switchedBranch)
            }

            if let errorMsg = session.lastError ?? launchError {
                errorBanner(errorMsg)
            }

            tailscaleBanner

            actionBar
            Divider()
            LogView(session: session)
        }
        .padding(16)
        .onAppear {
            processManager.beginMetricsObservation()
        }
        .onDisappear {
            processManager.endMetricsObservation()
        }
        .sheet(isPresented: $isShowingEditSheet) {
            ProjectFormView(existingProject: project) { updated in
                projectStore.update(updated)
                _ = processManager.session(for: updated)
            }
        }
        .confirmationDialog(
            "Delete project \"\(project.name)\"?",
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                processManager.removeSession(for: project.id)
                groupStore.removeProjectReferences(projectID: project.id)
                projectStore.delete(project)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("If the project is currently running, its process will be stopped first.")
        }
        .alert(
            "Stop External Process?",
            isPresented: $isConfirmingExternalKill
        ) {
            Button("Kill Process", role: .destructive) {
                session.killConflictingProcessAndStart()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if let conflict = session.portConflict {
                Text("Port \(String(conflict.port)) is in use by \"\(conflict.processName)\" (PID \(String(conflict.pid))), which is not owned by Khairun. Are you sure you want to terminate it?")
            }
        }
    }

    private func portConflictBanner(_ conflict: PortConflict) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
                .font(.title3)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Port \(String(conflict.port)) is already in use")
                    .font(.subheadline.weight(.semibold))
                Text("Used by \(conflict.processName) (PID \(String(conflict.pid)))\(conflict.isOwnedByKhairun ? " — Khairun process" : " — external process").")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button("Kill Process") {
                if conflict.isOwnedByKhairun {
                    session.killConflictingProcessAndStart()
                } else {
                    isConfirmingExternalKill = true
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)

            Button("Dismiss") {
                session.dismissPortConflict()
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

    private func branchChangedBanner(branch: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.triangle.branch")
                .foregroundColor(.accentColor)
                .font(.subheadline)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text("Git branch switched to \(branch)")
                    .font(.subheadline.weight(.semibold))
                Text("Restart this server if dependencies or code changed across branches.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button("Restart") {
                gitWatcher.dismissBranchChangedNotice(for: project.id)
                session.restart()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            Button("Dismiss") {
                gitWatcher.dismissBranchChangedNotice(for: project.id)
            }
            .controlSize(.small)
        }
        .padding(10)
        .background(Color.accentColor.opacity(colorSchemeContrast == .increased ? 0.2 : 0.1))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.accentColor.opacity(colorSchemeContrast == .increased ? 0.65 : 0.35), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var tailscaleBanner: some View {
        switch tailscaleService.state(for: project.id) {
        case .active(let exposure):
            HStack(spacing: 10) {
                Image(systemName: "globe")
                    .foregroundColor(.teal)
                    .font(.title3)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Public via Tailscale Funnel (:\(String(exposure.funnelPort.rawValue)))")
                        .font(.subheadline.weight(.semibold))
                    HStack(spacing: 4) {
                        Text(exposure.publicURL.absoluteString)
                            .font(.caption.monospaced())
                            .foregroundColor(.primary)
                            .textSelection(.enabled)
                        Text("→ localhost:\(String(exposure.localPort))")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()

                Button(didCopyFunnelURL ? "Copied!" : "Copy URL") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(exposure.publicURL.absoluteString, forType: .string)
                    didCopyFunnelURL = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        didCopyFunnelURL = false
                    }
                }
                .controlSize(.small)

                Button("Open") {
                    WorkspaceLauncher.openInBrowser(url: exposure.publicURL)
                }
                .controlSize(.small)

                Button("Stop") {
                    tailscaleService.unexpose(projectID: project.id)
                }
                .buttonStyle(.borderedProminent)
                .tint(.teal)
                .controlSize(.small)
            }
            .padding(10)
            .background(Color.teal.opacity(colorSchemeContrast == .increased ? 0.22 : 0.12))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.teal.opacity(colorSchemeContrast == .increased ? 0.7 : 0.4), lineWidth: 1)
            )

        case .error(let message, let actionURL):
            HStack(spacing: 10) {
                Image(systemName: "globe.badge.chevron.backward")
                    .foregroundColor(.orange)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tailscale Funnel Error")
                        .font(.subheadline.weight(.semibold))
                    Text(message)
                        .font(.caption)
                        .foregroundColor(.primary)
                }
                Spacer()
                if let actionURL {
                    Button("Open Tailscale") {
                        WorkspaceLauncher.openInBrowser(url: actionURL)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .controlSize(.small)
                }
                Button("Dismiss") {
                    tailscaleService.dismissError(for: project.id)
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

        case .inactive, .starting, .stopping:
            EmptyView()
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "xmark.octagon.fill")
                .foregroundColor(.red)
                .accessibilityHidden(true)
            Text(message)
                .font(.caption)
                .foregroundColor(.primary)
            Spacer()
            Button("Dismiss") {
                session.dismissError()
                launchError = nil
            }
            .controlSize(.small)
        }
        .padding(10)
        .background(Color.red.opacity(colorSchemeContrast == .increased ? 0.22 : 0.12))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.red.opacity(colorSchemeContrast == .increased ? 0.7 : 0.4), lineWidth: 1)
        )
    }

    private var techStack: ProjectTechStack {
        ProjectTechStack.detect(for: project)
    }

    private var headerView: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                isShowingIconPicker = true
            } label: {
                ProjectIconView(project: project, size: 38)
            }
            .buttonStyle(.plain)
            .help("Click to change project icon")
            .accessibilityLabel("Change icon for \(project.name)")
            .padding(.top, 2)
            .popover(isPresented: $isShowingIconPicker, arrowEdge: .bottom) {
                IconPickerView(
                    selection: Binding(
                        get: {
                            (projectStore.projects.first(where: { $0.id == project.id }) ?? project).customIcon
                        },
                        set: { newIcon in
                            var updated = projectStore.projects.first(where: { $0.id == project.id }) ?? project
                            updated.customIcon = newIcon
                            projectStore.update(updated)
                            _ = processManager.session(for: updated)
                        }
                    ),
                    target: .project(fallbackStack: techStack)
                )
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(project.name)
                        .font(.title2.bold())
                    statusBadge
                    techStackBadge
                    if let branch = gitWatcher.branchByProjectID[project.id] {
                        Button {
                            isShowingBranchPopover = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.triangle.branch")
                                    .accessibilityHidden(true)
                                Text(branch)
                                    .lineLimit(1)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 8, weight: .semibold))
                                    .accessibilityHidden(true)
                            }
                            .font(.caption2.monospaced().weight(.medium))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.secondary.opacity(0.12))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .help("Switch local Git branch")
                        .accessibilityLabel("Git branch \(branch), click to switch branch")
                        .popover(isPresented: $isShowingBranchPopover, arrowEdge: .bottom) {
                            LocalBranchSwitcherPopover(
                                project: project,
                                currentBranch: branch,
                                onSwitched: {
                                    isShowingBranchPopover = false
                                },
                                onError: { message in
                                    launchError = message
                                }
                            )
                        }
                    }
                }
                Text(project.path)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
                HStack(spacing: 12) {
                    Label(project.effectiveCommandTemplate, systemImage: "terminal")
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    if let detected = session.detectedPort, detected != project.port {
                        HStack(spacing: 6) {
                            let portText = project.port.map { "Port \(detected) (shifted from \($0))" } ?? "Port \(detected) (detected)"
                            Label(portText, systemImage: "network")
                                .font(.caption.weight(.medium))
                                .foregroundColor(.accentColor)

                            Button("Save Port") {
                                var updated = project
                                updated.port = detected
                                projectStore.update(updated)
                                _ = processManager.session(for: updated)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .help("Save port \(detected) as this project's default port")
                        }
                    } else if let port = project.port {
                        Label("Port \(String(port))", systemImage: "network")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    if let metrics = processManager.metrics(for: project.id), metrics.processCount > 0 {
                        Label("\(metrics.formattedCPU) • \(metrics.formattedMemory)", systemImage: "cpu")
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.1))
                            .clipShape(Capsule())
                            .help("Aggregated across \(metrics.processCount) \(metrics.processCount == 1 ? "process" : "processes") in this process group")
                    }
                }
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

    private var techStackBadge: some View {
        Text(techStack.displayName)
            .font(.caption2.weight(.medium))
            .foregroundColor(techStack.foregroundColor)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(techStack.backgroundColor)
            .clipShape(Capsule())
    }

    private var statusBadge: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(session.state.statusColor)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            Text(session.state.displayText)
                .font(.caption.weight(.medium))
                .foregroundColor(.primary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .background(Color.secondary.opacity(colorSchemeContrast == .increased ? 0.22 : 0.12))
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(session.state.statusColor.opacity(colorSchemeContrast == .increased ? 0.85 : 0.5), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Status: \(session.state.displayText)")
    }

    private var actionBar: some View {
        HStack(spacing: 8) {
            if session.state.isActive {
                Button {
                    session.stop()
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(".", modifiers: .command)

                Button {
                    session.restart()
                } label: {
                    Label("Restart", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .keyboardShortcut("r", modifiers: .command)
            } else {
                Button {
                    session.start()
                } label: {
                    Label("Start", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut("r", modifiers: .command)
            }

            if let url = session.effectiveBrowserURL {
                Button {
                    WorkspaceLauncher.openInBrowser(url: url)
                } label: {
                    Label("Open in Browser", systemImage: "safari")
                }
                .disabled(session.state != .running)
                .keyboardShortcut("o", modifiers: .command)
            }

            if let activePort = session.effectiveActivePort {
                let tsState = tailscaleService.state(for: project.id)
                switch tsState {
                case .active:
                    Button {
                        tailscaleService.unexpose(projectID: project.id)
                    } label: {
                        Label("Stop Funnel", systemImage: "globe")
                    }
                    .buttonStyle(.bordered)
                    .tint(.teal)
                    .help("Stop public Tailscale Funnel exposure")
                case .starting, .stopping:
                    Button {} label: {
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.small)
                            Text(tsState == .starting ? "Exposing…" : "Stopping…")
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(true)
                case .inactive, .error:
                    Button {
                        tailscaleService.expose(project: project, localPort: activePort)
                    } label: {
                        Label("Expose", systemImage: "globe")
                    }
                    .buttonStyle(.bordered)
                    .disabled(session.state != .running)
                    .help("Expose localhost:\(activePort) to the public internet via Tailscale Funnel")
                }
            }

            Menu {
                Button {
                    WorkspaceLauncher.openInFinder(path: project.path)
                } label: {
                    Label("Finder", systemImage: "folder")
                }

                Button {
                    let editor = PreferredEditor(rawValue: preferredEditorRaw) ?? .vscode
                    launchError = WorkspaceLauncher.openInEditor(path: project.path, editor: editor)
                } label: {
                    let editor = PreferredEditor(rawValue: preferredEditorRaw) ?? .vscode
                    Label(editor.displayName, systemImage: "chevron.left.forwardslash.chevron.right")
                }

                Button {
                    let terminal = PreferredTerminal(rawValue: preferredTerminalRaw) ?? .terminal
                    launchError = WorkspaceLauncher.openInTerminal(path: project.path, terminal: terminal)
                } label: {
                    let terminal = PreferredTerminal(rawValue: preferredTerminalRaw) ?? .terminal
                    Label(terminal.displayName, systemImage: "terminal")
                }
            } label: {
                Label("Open In", systemImage: "arrow.up.forward.app")
            }
            .fixedSize()

            Spacer()
        }
    }
}

private struct LocalBranchSwitcherPopover: View {
    let project: Project
    let currentBranch: String
    let onSwitched: () -> Void
    let onError: (String) -> Void

    @EnvironmentObject private var gitWatcher: GitRepositoryWatcher

    @State private var branches: [String] = []
    @State private var filterText = ""
    @State private var isLoading = true
    @State private var switchingBranch: String?

    private var filteredBranches: [String] {
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matches = branches.filter { branch in
            trimmed.isEmpty || branch.lowercased().contains(trimmed)
        }
        var ordered: [String] = []
        if matches.contains(currentBranch) {
            ordered.append(currentBranch)
        }
        ordered.append(contentsOf: matches.filter { $0 != currentBranch })
        return ordered
    }

    private var branchListHeight: CGFloat {
        let rowHeight: CGFloat = 26
        let estimated = CGFloat(filteredBranches.count) * rowHeight + 4
        return min(max(estimated, 36), 280)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Switch Local Branch")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                Spacer()
                if isLoading || switchingBranch != nil {
                    ProgressView()
                        .controlSize(.mini)
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .accessibilityHidden(true)
                TextField("Filter branches…", text: $filterText)
                    .textFieldStyle(.plain)
                    .font(.caption)
                if !filterText.isEmpty {
                    Button {
                        filterText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
            )

            if isLoading {
                Text("Loading local branches…")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 120, alignment: .topLeading)
                    .padding(.vertical, 8)
            } else if filteredBranches.isEmpty {
                Text(branches.isEmpty ? "No local branches found." : "No matching local branches.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(filteredBranches, id: \.self) { branch in
                            let isCurrent = branch == currentBranch
                            Button {
                                if isCurrent {
                                    onSwitched()
                                } else {
                                    switchTo(branch)
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "checkmark")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundColor(.accentColor)
                                        .opacity(isCurrent ? 1 : 0)
                                        .frame(width: 12)
                                        .accessibilityHidden(true)
                                    Text(branch)
                                        .font(.caption.monospaced().weight(isCurrent ? .semibold : .regular))
                                        .foregroundColor(.primary)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(isCurrent ? Color.accentColor.opacity(0.12) : Color.clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(switchingBranch != nil)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(height: branchListHeight)
            }
        }
        .padding(10)
        .frame(width: 280)
        .onAppear {
            loadBranches()
        }
    }

    private func loadBranches() {
        let projectPath = project.path
        isLoading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let loaded = GitRepositoryWatcher.listLocalBranches(at: projectPath)
            DispatchQueue.main.async {
                branches = loaded
                isLoading = false
            }
        }
    }

    private func switchTo(_ branch: String) {
        switchingBranch = branch
        gitWatcher.switchBranch(to: branch, for: project) { result in
            switchingBranch = nil
            onSwitched()
            if case .failure(let error) = result {
                onError(error.localizedDescription)
            }
        }
    }
}
