import AppKit
import SwiftUI

private struct MenuBarContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct MenuBarView: View {
    @EnvironmentObject private var projectStore: ProjectStore
    @EnvironmentObject private var groupStore: GroupStore
    @EnvironmentObject private var processManager: ProcessManager
    @Environment(\.openWindow) private var openWindow

    @State private var measuredContentHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Khairun")
                    .font(.headline)
                Spacer()
                let total = processManager.totalActiveMetrics
                if activeCount > 0 && total.processCount > 0 {
                    Text("\(activeCount) running • \(total.formattedCPU) • \(total.formattedMemory)")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                } else {
                    Text("\(activeCount) running")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Divider()

            if projectStore.projects.isEmpty && groupStore.groups.isEmpty {
                Text("No projects yet.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 12)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        if !groupStore.groups.isEmpty {
                            Text("Groups / Profiles")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(.secondary)
                            ForEach(groupStore.groups) { group in
                                let running = processManager.isGroupRunning(group, projects: projectStore.projects)
                                HStack(spacing: 8) {
                                    GroupIconView(
                                        group: group,
                                        style: .inline(size: 14, idleColor: .secondary),
                                        isRunning: running
                                    )
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(group.name)
                                            .font(.subheadline.weight(.medium))
                                            .lineLimit(1)
                                        Text(running ? "Running" : "Stopped")
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Button(running ? "Stop" : "Start") {
                                        if running {
                                            processManager.stopGroup(group, projects: projectStore.projects)
                                        } else {
                                            processManager.startGroup(group, projects: projectStore.projects)
                                        }
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                    .accessibilityLabel("\(running ? "Stop" : "Start") group \(group.name)")
                                }
                                .padding(.vertical, 2)
                            }
                            Divider()
                        }

                        ForEach(projectStore.projects) { project in
                            MenuBarProjectRow(
                                project: project,
                                session: processManager.session(for: project)
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        GeometryReader { proxy in
                            Color.clear.preference(
                                key: MenuBarContentHeightKey.self,
                                value: proxy.size.height
                            )
                        }
                    )
                }
                .onPreferenceChange(MenuBarContentHeightKey.self) { height in
                    if height > 0 {
                        measuredContentHeight = height
                    }
                }
                .frame(height: resolvedScrollHeight)
            }

            Divider()

            HStack(spacing: 8) {
                Button("Open Main Window") {
                    AppCommandRouter.shared.openMainWindow()
                }

                Button {
                    AppCommandRouter.shared.toggleQuickSwitcher()
                } label: {
                    Image(systemName: "magnifyingglass")
                }
                .help("Quick Switcher (\(AppSettings.globalHotKeyPreset.displayName))")
                .accessibilityLabel("Open Quick Switcher")

                Spacer()

                Button("Stop All") {
                    processManager.stopAll()
                }
                .disabled(activeCount == 0)

                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(12)
        .frame(width: 350)
        .onAppear {
            processManager.beginMetricsObservation()
        }
        .onDisappear {
            processManager.endMetricsObservation()
        }
    }

    private var estimatedContentHeight: CGFloat {
        let groupHeaderHeight: CGFloat = groupStore.groups.isEmpty ? 0 : 28
        let groupRowsHeight = CGFloat(groupStore.groups.count) * 40
        let projectRowsHeight = CGFloat(projectStore.projects.count) * 40
        return groupHeaderHeight + groupRowsHeight + projectRowsHeight
    }

    private var resolvedScrollHeight: CGFloat {
        let raw = measuredContentHeight > 0 ? measuredContentHeight : estimatedContentHeight
        return min(max(raw, 44), 280)
    }

    private var activeCount: Int {
        projectStore.projects.filter { processManager.session(for: $0).state.isActive }.count
    }
}

private struct MenuBarProjectRow: View {
    let project: Project
    @ObservedObject var session: RunnerSession
    @EnvironmentObject private var tailscaleService: TailscaleService

    var body: some View {
        HStack(spacing: 8) {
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

            VStack(alignment: .leading, spacing: 1) {
                Text(project.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if let exposure = tailscaleService.activeExposure(for: project.id) {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(exposure.publicURL.absoluteString, forType: .string)
                } label: {
                    Image(systemName: "globe")
                        .foregroundColor(.teal)
                }
                .buttonStyle(.borderless)
                .help("Copy Public Funnel URL (\(exposure.publicURL.absoluteString))")
                .accessibilityLabel("Copy Public Funnel URL for \(project.name)")
            }

            if session.state == .running, let url = session.effectiveBrowserURL {
                Button {
                    NSWorkspace.shared.open(url)
                } label: {
                    Image(systemName: "safari")
                }
                .buttonStyle(.borderless)
                .help("Open in Browser")
                .accessibilityLabel("Open \(project.name) in Browser")
            }

            Button(session.state.isActive ? "Stop" : "Start") {
                if session.state.isActive {
                    session.stop()
                } else {
                    session.start()
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .accessibilityLabel("\(session.state.isActive ? "Stop" : "Start") \(project.name)")
        }
        .padding(.vertical, 3)
    }

    private var subtitle: String {
        if let urlString = session.effectiveBrowserURL?.absoluteString {
            return "\(session.state.displayText) • \(urlString)"
        }
        return session.state.displayText
    }
}
