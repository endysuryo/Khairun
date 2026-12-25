import Foundation

/// Pilihan editor kode untuk aksi "Open in Editor".
enum PreferredEditor: String, CaseIterable, Identifiable, Codable {
    case vscode = "vscode"
    case cursor = "cursor"
    case zed = "zed"
    case windsurf = "windsurf"
    case antigravity = "antigravity"
    case webstorm = "webstorm"
    case intellij = "intellij"
    case xcode = "xcode"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .vscode:
            return "Visual Studio Code"
        case .cursor:
            return "Cursor"
        case .zed:
            return "Zed"
        case .windsurf:
            return "Windsurf"
        case .antigravity:
            return "Antigravity"
        case .webstorm:
            return "WebStorm"
        case .intellij:
            return "IntelliJ IDEA"
        case .xcode:
            return "Xcode"
        }
    }

    var bundleIdentifier: String {
        switch self {
        case .vscode:
            return "com.microsoft.VSCode"
        case .cursor:
            return "com.todesktop.230313mzl4w4u92"
        case .zed:
            return "dev.zed.Zed"
        case .windsurf:
            return "com.exafunction.windsurf"
        case .antigravity:
            return "com.google.antigravity"
        case .webstorm:
            return "com.jetbrains.WebStorm"
        case .intellij:
            return "com.jetbrains.intellij"
        case .xcode:
            return "com.apple.dt.Xcode"
        }
    }

    var fallbackAppPath: String {
        "/Applications/\(displayName).app"
    }
}

/// Pilihan aplikasi terminal untuk aksi "Open in Terminal".
enum PreferredTerminal: String, CaseIterable, Identifiable, Codable {
    case terminal = "terminal"
    case iterm2 = "iterm2"
    case ghostty = "ghostty"
    case warp = "warp"
    case kitty = "kitty"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .terminal:
            return "Terminal"
        case .iterm2:
            return "iTerm2"
        case .ghostty:
            return "Ghostty"
        case .warp:
            return "Warp"
        case .kitty:
            return "Kitty"
        }
    }

    var bundleIdentifier: String {
        switch self {
        case .terminal:
            return "com.apple.Terminal"
        case .iterm2:
            return "com.googlecode.iterm2"
        case .ghostty:
            return "com.mitchellh.ghostty"
        case .warp:
            return "dev.warp.Warp-Stable"
        case .kitty:
            return "net.kovidgoyal.kitty"
        }
    }

    var fallbackAppPath: String {
        switch self {
        case .terminal:
            return "/System/Applications/Utilities/Terminal.app"
        case .iterm2:
            return "/Applications/iTerm.app"
        case .ghostty:
            return "/Applications/Ghostty.app"
        case .warp:
            return "/Applications/Warp.app"
        case .kitty:
            return "/Applications/kitty.app"
        }
    }
}

/// Mode visibilitas ikon Dock macOS.
enum DockVisibilityMode: String, CaseIterable, Identifiable, Codable {
    case always = "always"
    case smart = "smart"
    case menuBarOnly = "menuBarOnly"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .always:
            return "Dock & Menu Bar"
        case .smart:
            return "Smart (Show Dock only when Main Window is open)"
        case .menuBarOnly:
            return "Menu Bar Only (Hide Dock Icon)"
        }
    }
}

/// Preset shortcut global untuk membuka Quick Switcher Command Palette.
enum GlobalHotKeyPreset: String, CaseIterable, Identifiable, Codable {
    case ctrlOptionSpace = "ctrlOptionSpace"
    case cmdShiftK = "cmdShiftK"
    case optionSpace = "optionSpace"
    case ctrlCmdR = "ctrlCmdR"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .ctrlOptionSpace:
            return "⌃⌥Space"
        case .cmdShiftK:
            return "⌘⇧K"
        case .optionSpace:
            return "⌥Space"
        case .ctrlCmdR:
            return "⌃⌘R"
        }
    }

    /// Carbon virtual key code.
    var keyCode: UInt32 {
        switch self {
        case .ctrlOptionSpace, .optionSpace:
            return 49 // kVK_Space
        case .cmdShiftK:
            return 40 // kVK_ANSI_K
        case .ctrlCmdR:
            return 15 // kVK_ANSI_R
        }
    }

    /// Carbon modifier flags (`cmdKey = 256`, `shiftKey = 512`, `optionKey = 2048`, `controlKey = 4096`).
    var carbonModifiers: UInt32 {
        switch self {
        case .ctrlOptionSpace:
            return 4096 | 2048 // controlKey | optionKey
        case .cmdShiftK:
            return 256 | 512   // cmdKey | shiftKey
        case .optionSpace:
            return 2048        // optionKey
        case .ctrlCmdR:
            return 4096 | 256  // controlKey | cmdKey
        }
    }
}

/// Preferensi aplikasi yang disimpan di `UserDefaults`.
enum AppSettings {
    static let preferredEditorKey = "khairun.preferredEditor"
    static let preferredTerminalKey = "khairun.preferredTerminal"
    static let dockVisibilityModeKey = "khairun.dockVisibilityMode"
    static let globalHotKeyEnabledKey = "khairun.globalHotKeyEnabled"
    static let globalHotKeyPresetKey = "khairun.globalHotKeyPreset"
    static let tailscaleCLIPathKey = "khairun.tailscaleCLIPath"
    private static let trustedConfigFoldersKey = "khairun.trustedConfigFolders"

    static var preferredEditor: PreferredEditor {
        get {
            guard let raw = UserDefaults.standard.string(forKey: preferredEditorKey),
                  let editor = PreferredEditor(rawValue: raw) else {
                return .vscode
            }
            return editor
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: preferredEditorKey)
        }
    }

    static var preferredTerminal: PreferredTerminal {
        get {
            guard let raw = UserDefaults.standard.string(forKey: preferredTerminalKey),
                  let terminal = PreferredTerminal(rawValue: raw) else {
                return .terminal
            }
            return terminal
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: preferredTerminalKey)
        }
    }

    static var dockVisibilityMode: DockVisibilityMode {
        get {
            guard let raw = UserDefaults.standard.string(forKey: dockVisibilityModeKey),
                  let mode = DockVisibilityMode(rawValue: raw) else {
                return .always
            }
            return mode
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: dockVisibilityModeKey)
        }
    }

    static var isGlobalHotKeyEnabled: Bool {
        get {
            if UserDefaults.standard.object(forKey: globalHotKeyEnabledKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: globalHotKeyEnabledKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: globalHotKeyEnabledKey)
        }
    }

    static var globalHotKeyPreset: GlobalHotKeyPreset {
        get {
            guard let raw = UserDefaults.standard.string(forKey: globalHotKeyPresetKey),
                  let preset = GlobalHotKeyPreset(rawValue: raw) else {
                return .ctrlOptionSpace
            }
            return preset
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: globalHotKeyPresetKey)
        }
    }

    static var tailscaleCLIPath: String {
        get {
            (UserDefaults.standard.string(forKey: tailscaleCLIPathKey) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        set {
            UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: tailscaleCLIPathKey)
        }
    }

    static var trustedConfigFolders: [String] {
        get {
            let stored = UserDefaults.standard.stringArray(forKey: trustedConfigFoldersKey) ?? []
            return Array(Set(stored.map(canonicalFolderPath))).sorted()
        }
        set {
            let normalized = Array(Set(newValue.map(canonicalFolderPath))).sorted()
            UserDefaults.standard.set(normalized, forKey: trustedConfigFoldersKey)
        }
    }

    static func canonicalFolderPath(_ path: String) -> String {
        let expanded = (path.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).expandingTildeInPath
        return URL(fileURLWithPath: expanded, isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
    }

    static func isConfigWriteTrusted(for folderPath: String) -> Bool {
        let canonical = canonicalFolderPath(folderPath)
        return trustedConfigFolders.contains(canonical)
    }

    static func trustConfigWrite(for folderPath: String) {
        let canonical = canonicalFolderPath(folderPath)
        var current = trustedConfigFolders
        if !current.contains(canonical) {
            current.append(canonical)
            trustedConfigFolders = current
        }
    }

    static func revokeConfigWrite(for folderPath: String) {
        let canonical = canonicalFolderPath(folderPath)
        trustedConfigFolders = trustedConfigFolders.filter { $0 != canonical }
    }
}
