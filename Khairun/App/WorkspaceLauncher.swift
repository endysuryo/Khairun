import AppKit
import Foundation

/// Pembantu membuka folder project di Finder, Browser, Editor, dan Terminal.
enum WorkspaceLauncher {
    static func openInBrowser(port: Int) {
        guard let url = URL(string: "http://localhost:\(port)") else { return }
        NSWorkspace.shared.open(url)
    }

    static func openInBrowser(url: URL) {
        NSWorkspace.shared.open(url)
    }

    static func openInFinder(path: String) {
        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: path)
    }

    @discardableResult
    static func openInEditor(path: String, editor: PreferredEditor = AppSettings.preferredEditor) -> String? {
        let folderURL = URL(fileURLWithPath: path, isDirectory: true)
        let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: editor.bundleIdentifier)
            ?? (FileManager.default.fileExists(atPath: editor.fallbackAppPath)
                ? URL(fileURLWithPath: editor.fallbackAppPath)
                : nil)

        guard let appURL else {
            return "\(editor.displayName) was not found on this Mac. Choose another editor in Settings."
        }

        let config = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.open([folderURL], withApplicationAt: appURL, configuration: config) { _, _ in }
        return nil
    }

    @discardableResult
    static func openInTerminal(path: String, terminal: PreferredTerminal = AppSettings.preferredTerminal) -> String? {
        let folderURL = URL(fileURLWithPath: path, isDirectory: true)
        let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: terminal.bundleIdentifier)
            ?? (FileManager.default.fileExists(atPath: terminal.fallbackAppPath)
                ? URL(fileURLWithPath: terminal.fallbackAppPath)
                : nil)

        guard let appURL else {
            return "\(terminal.displayName) was not found on this Mac. Choose another terminal in Settings."
        }

        let config = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.open([folderURL], withApplicationAt: appURL, configuration: config) { _, _ in }
        return nil
    }
}
