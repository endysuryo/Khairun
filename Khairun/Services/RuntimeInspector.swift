import Foundation

/// Discovered local runtime or package manager binary (e.g. nvm Node, yarn, pnpm, bun).
struct DetectedRuntime: Identifiable, Hashable {
    var id: String { path }
    let label: String
    let path: String
    let version: String?

    var displayPath: String {
        let home = NSHomeDirectory()
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}

/// Discovers local Node runtimes, package managers, and `package.json` scripts.
enum RuntimeInspector {
    static func discoverNodeRuntimes() -> [DetectedRuntime] {
        let fm = FileManager.default
        let home = NSHomeDirectory()
        var candidates: [String] = []

        // nvm
        let nvmBase = "\(home)/.nvm/versions/node"
        if let dirs = try? fm.contentsOfDirectory(atPath: nvmBase) {
            for dir in dirs.sorted().reversed() {
                let bin = "\(nvmBase)/\(dir)/bin/node"
                if fm.isExecutableFile(atPath: bin) {
                    candidates.append(bin)
                }
            }
        }

        // fnm
        let fnmBase = "\(home)/.fnm/node-versions"
        if let dirs = try? fm.contentsOfDirectory(atPath: fnmBase) {
            for dir in dirs.sorted().reversed() {
                let bin = "\(fnmBase)/\(dir)/installation/bin/node"
                if fm.isExecutableFile(atPath: bin) {
                    candidates.append(bin)
                }
            }
        }

        // mise / asdf
        for base in ["\(home)/.local/share/mise/installs/node", "\(home)/.asdf/installs/nodejs"] {
            if let dirs = try? fm.contentsOfDirectory(atPath: base) {
                for dir in dirs.sorted().reversed() {
                    let bin = "\(base)/\(dir)/bin/node"
                    if fm.isExecutableFile(atPath: bin) {
                        candidates.append(bin)
                    }
                }
            }
        }

        // Homebrew & system locations
        for path in ["/opt/homebrew/bin/node", "/usr/local/bin/node"] {
            if fm.isExecutableFile(atPath: path) {
                candidates.append(path)
            }
        }

        var seen = Set<String>()
        var result: [DetectedRuntime] = []
        for path in candidates where seen.insert(path).inserted {
            let version = inferVersion(fromPath: path)
            result.append(DetectedRuntime(label: "Node", path: path, version: version))
        }
        return result
    }

    static func discoverPackageManagers(near nodeRuntimePath: String? = nil) -> [DetectedRuntime] {
        let fm = FileManager.default
        let home = NSHomeDirectory()
        var searchDirs: [String] = []

        if let nodePath = nodeRuntimePath, !nodePath.isEmpty {
            searchDirs.append(URL(fileURLWithPath: nodePath).deletingLastPathComponent().path)
        }
        searchDirs.append(contentsOf: [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "\(home)/.bun/bin",
            "\(home)/.local/bin"
        ])

        let names = ["yarn", "pnpm", "npm", "bun"]
        var seen = Set<String>()
        var result: [DetectedRuntime] = []

        for name in names {
            var foundPath: String?
            for dir in searchDirs {
                let candidate = "\(dir)/\(name)"
                if fm.isExecutableFile(atPath: candidate) {
                    foundPath = candidate
                    break
                }
            }
            let path = foundPath ?? name
            if seen.insert(path).inserted {
                result.append(DetectedRuntime(label: name, path: path, version: nil))
            }
        }
        return result
    }

    /// Reads the `"scripts"` dictionary from a `package.json` file or folder containing `package.json`.
    static func readPackageScripts(at path: String) -> [(name: String, command: String)] {
        let url = packageJSONURL(from: path)
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let scripts = json["scripts"] as? [String: String] else {
            return []
        }
        return scripts
            .map { (name: $0.key, command: $0.value) }
            .sorted { $0.name < $1.name }
    }

    /// Resolves either a folder path or a direct `package.json` path to the `package.json` URL.
    static func packageJSONURL(from path: String) -> URL {
        let url = URL(fileURLWithPath: path)
        if url.lastPathComponent == "package.json" {
            return url
        }
        return url.appendingPathComponent("package.json")
    }

    /// Detects lockfile-preferred package manager name (`pnpm`, `yarn`, `bun`, `npm`).
    static func detectLockfilePackageManager(in folderPath: String) -> String {
        let dir = URL(fileURLWithPath: folderPath, isDirectory: true)
        let fm = FileManager.default
        if fm.fileExists(atPath: dir.appendingPathComponent("pnpm-lock.yaml").path) {
            return "pnpm"
        }
        if fm.fileExists(atPath: dir.appendingPathComponent("yarn.lock").path) {
            return "yarn"
        }
        if fm.fileExists(atPath: dir.appendingPathComponent("bun.lockb").path) ||
            fm.fileExists(atPath: dir.appendingPathComponent("bun.lock").path) {
            return "bun"
        }
        return "npm"
    }

    /// Extracts a port number from arguments like `--port 5174`, `--port=5174`, or `-p 3000`.
    static func extractPort(from arguments: String) -> Int? {
        let pattern = #"(?:--port|-p)(?:=|\s+)(\d{1,5})\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: arguments, range: NSRange(arguments.startIndex..., in: arguments)),
              let range = Range(match.range(at: 1), in: arguments),
              let port = Int(arguments[range]),
              (1...65535).contains(port) else {
            return nil
        }
        return port
    }

    private static func inferVersion(fromPath path: String) -> String? {
        let components = path.split(separator: "/")
        for comp in components {
            let s = String(comp)
            if s.hasPrefix("v"), s.dropFirst().first?.isNumber == true {
                return String(s.dropFirst())
            }
            if s.first?.isNumber == true && s.contains(".") {
                return s
            }
        }
        return nil
    }
}
