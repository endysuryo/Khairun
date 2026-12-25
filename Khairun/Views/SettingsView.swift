import AppKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var tailscaleService: TailscaleService
    @EnvironmentObject private var projectStore: ProjectStore

    @AppStorage(AppSettings.preferredEditorKey) private var preferredEditorRaw = PreferredEditor.vscode.rawValue
    @AppStorage(AppSettings.preferredTerminalKey) private var preferredTerminalRaw = PreferredTerminal.terminal.rawValue
    @AppStorage(AppSettings.dockVisibilityModeKey) private var dockVisibilityRaw = DockVisibilityMode.always.rawValue
    @AppStorage(AppSettings.globalHotKeyEnabledKey) private var globalHotKeyEnabled = true
    @AppStorage(AppSettings.globalHotKeyPresetKey) private var globalHotKeyPresetRaw = GlobalHotKeyPreset.ctrlOptionSpace.rawValue
    @AppStorage(AppSettings.tailscaleCLIPathKey) private var tailscaleCLIPath = ""
    @State private var launchAtLogin = LaunchAtLoginService.isEnabled
    @State private var loginError: String?
    @State private var trustedFolders: [String] = AppSettings.trustedConfigFolders

    var body: some View {
        TabView {
            editorAndTerminalTab
                .tabItem {
                    Label("General", systemImage: "slider.horizontal.3")
                }

            tailscaleTab
                .tabItem {
                    Label("Tailscale", systemImage: "globe")
                }

            aboutTab
                .tabItem {
                    Label("About", systemImage: "info.circle")
                }
        }
        .frame(minWidth: 500, idealWidth: 540, minHeight: 440, idealHeight: 520)
        .onAppear {
            trustedFolders = AppSettings.trustedConfigFolders
        }
        .onChange(of: dockVisibilityRaw) { _ in
            AppCommandRouter.shared.applyDockVisibilityPolicy()
        }
        .onChange(of: globalHotKeyEnabled) { _ in
            GlobalHotKeyService.shared.updateFromSettings()
        }
        .onChange(of: globalHotKeyPresetRaw) { _ in
            GlobalHotKeyService.shared.updateFromSettings()
        }
        .onChange(of: tailscaleCLIPath) { _ in
            tailscaleService.refreshStatus()
        }
    }

    private var editorAndTerminalTab: some View {
        Form {
            Section("Editor & Terminal") {
                Picker("Preferred Editor", selection: $preferredEditorRaw) {
                    ForEach(PreferredEditor.allCases) { editor in
                        Text(editor.displayName).tag(editor.rawValue)
                    }
                }

                Picker("Preferred Terminal", selection: $preferredTerminalRaw) {
                    ForEach(PreferredTerminal.allCases) { terminal in
                        Text(terminal.displayName).tag(terminal.rawValue)
                    }
                }
            }

            Section("Appearance & Quick Switcher") {
                Picker("Dock Visibility", selection: $dockVisibilityRaw) {
                    ForEach(DockVisibilityMode.allCases) { mode in
                        Text(mode.displayName).tag(mode.rawValue)
                    }
                }

                Toggle("Enable Global Hotkey for Quick Switcher", isOn: $globalHotKeyEnabled)

                if globalHotKeyEnabled {
                    Picker("Shortcut", selection: $globalHotKeyPresetRaw) {
                        ForEach(GlobalHotKeyPreset.allCases) { preset in
                            Text(preset.displayName).tag(preset.rawValue)
                        }
                    }
                }

                Text("Automation: supports Apple Shortcuts (Spotlight) & URL scheme khairun://start?name=<project>")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Section("System") {
                Toggle("Launch Khairun at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { newValue in
                        do {
                            try LaunchAtLoginService.setEnabled(newValue)
                            launchAtLogin = newValue
                            loginError = nil
                        } catch {
                            launchAtLogin = LaunchAtLoginService.isEnabled
                            loginError = "Failed to update Launch at Login: \(error.localizedDescription)"
                        }
                    }
                ))

                if let loginError {
                    Text(loginError)
                        .font(.caption)
                        .foregroundColor(.red)
                }
            }

            Section("Repository Config Permissions") {
                if trustedFolders.isEmpty {
                    Text("No folders have permanent write permission for \(ProjectConfigFile.primaryFileName) yet.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(trustedFolders, id: \.self) { folder in
                        HStack(spacing: 8) {
                            Text(shortenHome(folder))
                                .font(.caption.monospaced())
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .textSelection(.enabled)
                            Spacer()
                            Button("Revoke", role: .destructive) {
                                AppSettings.revokeConfigWrite(for: folder)
                                trustedFolders = AppSettings.trustedConfigFolders
                            }
                            .controlSize(.small)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var tailscaleTab: some View {
        Form {
            Section("Connection Status") {
                HStack(alignment: .top, spacing: 10) {
                    Circle()
                        .fill(tailscaleStatusColor)
                        .frame(width: 9, height: 9)
                        .padding(.top, 4)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(tailscaleService.environmentStatus.statusTitle)
                            .font(.subheadline.weight(.semibold))
                        Text(tailscaleService.environmentStatus.statusDescription)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    if tailscaleService.isRefreshingStatus {
                        ProgressView()
                            .controlSize(.small)
                    }
                }

                if case .ready(let dnsName, let tailnetName, let binaryPath) = tailscaleService.environmentStatus {
                    LabeledContent("MagicDNS Host") {
                        Text("https://\(dnsName)")
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                    }
                    if let tailnetName, !tailnetName.isEmpty {
                        LabeledContent("Tailnet") {
                            Text(tailnetName)
                                .font(.caption)
                        }
                    }
                    LabeledContent("Detected CLI") {
                        Text(shortenHome(binaryPath))
                            .font(.caption.monospaced())
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                    }
                }

                HStack(spacing: 8) {
                    Button("Refresh Status") {
                        tailscaleService.refreshStatus()
                    }
                    .controlSize(.small)
                    .disabled(tailscaleService.isRefreshingStatus)

                    switch tailscaleService.environmentStatus {
                    case .notInstalled:
                        if let downloadURL = URL(string: "https://tailscale.com/download/mac") {
                            Button("Download Tailscale") {
                                NSWorkspace.shared.open(downloadURL)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    case .notRunning, .needsLogin:
                        if FileManager.default.fileExists(atPath: "/Applications/Tailscale.app") {
                            Button("Open Tailscale App") {
                                let url = URL(fileURLWithPath: "/Applications/Tailscale.app")
                                NSWorkspace.shared.openApplication(at: url, configuration: .init())
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    case .unknown, .missingDNS, .ready:
                        EmptyView()
                    }
                }
            }

            Section("CLI Binary Override") {
                HStack(spacing: 8) {
                    TextField("Auto-detect (/Applications/Tailscale.app or Homebrew)", text: $tailscaleCLIPath)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())

                    Button("Browse…") {
                        browseTailscaleCLI()
                    }
                    .controlSize(.small)

                    if !tailscaleCLIPath.isEmpty {
                        Button("Reset") {
                            tailscaleCLIPath = ""
                        }
                        .controlSize(.small)
                    }
                }
                Text("Leave empty to automatically detect Tailscale from Tailscale.app, Homebrew, or PATH.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Section("Active Public Funnels") {
                let activeList = tailscaleService.activeExposuresList
                if activeList.isEmpty {
                    Text("No projects are currently exposed via Tailscale Funnel.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(activeList) { exposure in
                        let projectName = projectStore.projects.first(where: { $0.id == exposure.projectID })?.name ?? "Unknown Project"
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(projectName)
                                    .font(.caption.weight(.semibold))
                                Text("localhost:\(String(exposure.localPort)) → \(exposure.publicURL.absoluteString)")
                                    .font(.caption2.monospaced())
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .textSelection(.enabled)
                            }
                            Spacer()
                            Button("Copy") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(exposure.publicURL.absoluteString, forType: .string)
                            }
                            .controlSize(.mini)
                            Button("Open") {
                                WorkspaceLauncher.openInBrowser(url: exposure.publicURL)
                            }
                            .controlSize(.mini)
                            Button("Stop", role: .destructive) {
                                tailscaleService.unexpose(projectID: exposure.projectID)
                            }
                            .controlSize(.mini)
                        }
                    }

                    Button("Stop All Funnels", role: .destructive) {
                        tailscaleService.unexposeAll()
                    }
                    .controlSize(.small)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            tailscaleService.refreshStatus()
        }
    }

    private var tailscaleStatusColor: Color {
        switch tailscaleService.environmentStatus {
        case .ready:
            return .green
        case .unknown:
            return .secondary
        case .notRunning, .needsLogin, .missingDNS:
            return .orange
        case .notInstalled:
            return .red
        }
    }

    private func browseTailscaleCLI() {
        let panel = NSOpenPanel()
        panel.title = "Select Tailscale CLI Binary"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.showsHiddenFiles = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Select"
        if panel.runModal() == .OK, let url = panel.url {
            tailscaleCLIPath = url.path
        }
    }

    private var aboutTab: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 4)

            if let icon = Bundle.main.image(forResource: "AppIcon") ?? NSApp.applicationIconImage {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 68, height: 68)
                    .cornerRadius(14)
                    .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
            }

            VStack(spacing: 4) {
                Text("Khairun")
                    .font(.title2.bold())
                Text("Version \(appVersion) (\(appBuild))")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text("Native macOS local dev server & process manager.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 2)
            }

            Divider()
                .frame(width: 300)

            if let githubURL = URL(string: "https://github.com/endysuryo/Khairun") {
                Button {
                    NSWorkspace.shared.open(githubURL)
                } label: {
                    HStack(spacing: 7) {
                        Image("GitHubIcon")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 15, height: 15)
                            .accessibilityHidden(true)
                        Text("View on GitHub")
                            .font(.callout.weight(.semibold))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityLabel("View on GitHub")
                .padding(.top, 2)
            }

            Spacer(minLength: 4)

            Text("Licensed under the MIT License")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    private var appBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    private func shortenHome(_ fullPath: String) -> String {
        let home = NSHomeDirectory()
        if fullPath.hasPrefix(home) {
            return "~" + fullPath.dropFirst(home.count)
        }
        return fullPath
    }
}
