import AppKit
import SwiftUI

final class KhairunAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if let icon = Bundle.main.image(forResource: "AppIcon") ?? NSImage(named: "AppIcon") {
            NSApp.applicationIconImage = icon
        }
        AppCommandRouter.shared.performLaunchSetupIfNeeded()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            AppCommandRouter.shared.handleURL(url)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        GlobalHotKeyService.shared.unregister()
        AppCommandRouter.shared.gitWatcher.stopAll()
        TailscaleService.shared.unexposeAllSync()
        ProcessManager.shared.stopAllSync()
    }
}

@main
struct KhairunApp: App {
    @NSApplicationDelegateAdaptor(KhairunAppDelegate.self) private var appDelegate
    @ObservedObject private var router = AppCommandRouter.shared
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup("Khairun", id: "main") {
            ContentView()
                .environmentObject(router.projectStore)
                .environmentObject(router.groupStore)
                .environmentObject(router.processManager)
                .environmentObject(router.gitWatcher)
                .environmentObject(router.tailscaleService)
                .environmentObject(router)
                .frame(minWidth: 780, minHeight: 520)
                .onAppear {
                    router.onRequestOpenMainWindow = {
                        openWindow(id: "main")
                    }
                    router.performLaunchSetupIfNeeded()
                    router.applyDockVisibilityPolicy()
                }
                .onOpenURL { url in
                    router.handleURL(url)
                }
        }
        .commands {
            CommandGroup(replacing: .help) {
                Button("Documentation") {
                    if AppSettings.dockVisibilityMode == .smart {
                        NSApp.setActivationPolicy(.regular)
                    }
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "documentation")
                }
                .keyboardShortcut("0", modifiers: [.command, .shift])
            }
        }

        Window("Documentation", id: "documentation") {
            DocumentationView()
                .frame(minWidth: 780, minHeight: 520)
        }
        .defaultSize(width: 1080, height: 720)

        Settings {
            SettingsView()
                .environmentObject(router.projectStore)
                .environmentObject(router.tailscaleService)
        }

        MenuBarExtra {
            MenuBarView()
                .environmentObject(router.projectStore)
                .environmentObject(router.groupStore)
                .environmentObject(router.processManager)
                .environmentObject(router.gitWatcher)
                .environmentObject(router.tailscaleService)
                .onAppear {
                    router.onRequestOpenMainWindow = {
                        openWindow(id: "main")
                    }
                }
        } label: {
            Image("MenuBarIcon")
                .accessibilityLabel("Khairun")
        }
        .menuBarExtraStyle(.window)
    }
}
