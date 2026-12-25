import Foundation

/// A discovered runnable project candidate produced by `WorkspaceScanner`.
struct ScannedProjectCandidate: Identifiable, Equatable {
    let id: UUID
    var name: String
    var path: String
    var command: String
    var port: Int?
    var detectedKind: String
    var groupHint: String?
    var envFiles: [String]
    var isAlreadyImported: Bool
    var configFileURL: URL?
    var configEntry: ProjectConfigEntry?

    init(
        id: UUID = UUID(),
        name: String,
        path: String,
        command: String,
        port: Int? = nil,
        detectedKind: String,
        groupHint: String? = nil,
        envFiles: [String] = [],
        isAlreadyImported: Bool = false,
        configFileURL: URL? = nil,
        configEntry: ProjectConfigEntry? = nil
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.command = command
        self.port = port
        self.detectedKind = detectedKind
        self.groupHint = groupHint
        self.envFiles = envFiles
        self.isAlreadyImported = isAlreadyImported
        self.configFileURL = configFileURL
        self.configEntry = configEntry
    }

    func toProject() -> Project {
        if let entry = configEntry, let fileURL = configFileURL {
            var project = entry.toProject(configFileURL: fileURL)
            project.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            project.port = port
            if !envFiles.isEmpty && project.envFiles.isEmpty {
                project.envFiles = envFiles
            }
            return project
        }

        return Project(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            path: path,
            command: command.trimmingCharacters(in: .whitespacesAndNewlines),
            port: port,
            envFiles: envFiles,
            runnerType: .custom
        )
    }
}

/// Scans a parent workspace folder (depth 2–3) for runnable repositories, monorepos, and `khairun.json` configs.
enum WorkspaceScanner {
    static let ignoredDirectoryNames: Set<String> = [
        "node_modules",
        ".git",
        "build",
        "dist",
        ".next",
        ".nuxt",
        "target",
        ".venv",
        "venv",
        "DerivedData",
        "Pods",
        ".turbo",
        ".cache",
        "vendor",
        "__pycache__",
        ".build",
        ".swiftpm",
        "coverage",
        ".idea",
        ".vscode"
    ]

    private static let monorepoContainerNames = ["apps", "services", "packages"]

    static func scan(
        rootFolderPath: String,
        existingProjects: [Project],
        maxDepth: Int = 3
    ) -> [ScannedProjectCandidate] {
        let rootURL = URL(fileURLWithPath: rootFolderPath, isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
        let fm = FileManager.default

        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: rootURL.path, isDirectory: &isDir), isDir.boolValue else {
            return []
        }

        let existingKeys = buildExistingLookup(existingProjects)
        var results: [ScannedProjectCandidate] = []
        var visitedPaths = Set<String>()

        scanDirectory(
            rootURL,
            depth: 0,
            maxDepth: max(1, maxDepth),
            groupHint: nil,
            existingKeys: existingKeys,
            visitedPaths: &visitedPaths,
            results: &results,
            fm: fm
        )

        return results
    }

    private static func scanDirectory(
        _ dirURL: URL,
        depth: Int,
        maxDepth: Int,
        groupHint: String?,
        existingKeys: Set<String>,
        visitedPaths: inout Set<String>,
        results: inout [ScannedProjectCandidate],
        fm: FileManager
    ) {
        let canonicalPath = dirURL.resolvingSymlinksInPath().standardizedFileURL.path
        guard visitedPaths.insert(canonicalPath).inserted else { return }

        // 1. Check for direct khairun.json / .khairun.json in this folder
        if let configURL = directConfigFile(in: dirURL, fm: fm),
           let configFile = try? ProjectConfigService.load(from: configURL),
           !configFile.configurations.isEmpty {
            let hint = groupHint ?? (configFile.configurations.count > 1 ? dirURL.lastPathComponent : nil)
            for entry in configFile.configurations {
                let resolved = entry.toProject(configFileURL: configURL)
                let key = projectIdentityKey(path: resolved.path, command: resolved.effectiveCommandTemplate)
                let envFiles = resolved.envFiles.isEmpty
                    ? DotEnvParser.discoverDotEnvFiles(in: resolved.path)
                    : resolved.envFiles
                results.append(ScannedProjectCandidate(
                    name: resolved.name,
                    path: resolved.path,
                    command: resolved.effectiveCommandTemplate,
                    port: resolved.port,
                    detectedKind: configURL.lastPathComponent,
                    groupHint: hint,
                    envFiles: envFiles,
                    isAlreadyImported: existingKeys.contains(key),
                    configFileURL: configURL,
                    configEntry: entry
                ))
            }
            return
        }

        // 2. Check for monorepo layout (`apps/*`, `services/*`, `packages/*`)
        if depth < maxDepth {
            let monorepoChildren = discoverMonorepoSubdirectories(in: dirURL, fm: fm)
            if !monorepoChildren.isEmpty {
                let beforeCount = results.count
                let monoGroupName = groupHint ?? dirURL.lastPathComponent
                for childURL in monorepoChildren {
                    scanDirectory(
                        childURL,
                        depth: depth + 2,
                        maxDepth: max(maxDepth, depth + 2),
                        groupHint: monoGroupName,
                        existingKeys: existingKeys,
                        visitedPaths: &visitedPaths,
                        results: &results,
                        fm: fm
                    )
                }
                if results.count > beforeCount {
                    return
                }
            }
        }

        // 3. Detect standard project manifest (at depth > 0, or depth == 0 if user picked a single project)
        if let detected = ProjectDetector.detect(at: dirURL.path) {
            let envFiles = DotEnvParser.discoverDotEnvFiles(in: dirURL.path)
            let key = projectIdentityKey(path: canonicalPath, command: detected.command)
            let displayName: String
            if let groupHint, groupHint != dirURL.lastPathComponent {
                displayName = "\(groupHint) / \(dirURL.lastPathComponent)"
            } else {
                displayName = dirURL.lastPathComponent
            }

            results.append(ScannedProjectCandidate(
                name: displayName,
                path: canonicalPath,
                command: detected.command,
                port: detected.suggestedPort,
                detectedKind: detected.detectedKind,
                groupHint: groupHint,
                envFiles: envFiles,
                isAlreadyImported: existingKeys.contains(key)
            ))
            return
        }

        // 4. Recurse into subdirectories if depth allows
        guard depth < maxDepth else { return }
        for childURL in immediateSubdirectories(of: dirURL, fm: fm) {
            scanDirectory(
                childURL,
                depth: depth + 1,
                maxDepth: maxDepth,
                groupHint: groupHint,
                existingKeys: existingKeys,
                visitedPaths: &visitedPaths,
                results: &results,
                fm: fm
            )
        }
    }

    private static func directConfigFile(in dirURL: URL, fm: FileManager) -> URL? {
        for filename in ProjectConfigFile.supportedFileNames {
            let candidate = dirURL.appendingPathComponent(filename)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: candidate.path, isDirectory: &isDir), !isDir.boolValue {
                return candidate
            }
        }
        return nil
    }

    private static func discoverMonorepoSubdirectories(in dirURL: URL, fm: FileManager) -> [URL] {
        var collected: [URL] = []
        for container in monorepoContainerNames {
            let containerURL = dirURL.appendingPathComponent(container, isDirectory: true)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: containerURL.path, isDirectory: &isDir), isDir.boolValue else {
                continue
            }
            for sub in immediateSubdirectories(of: containerURL, fm: fm) {
                if directConfigFile(in: sub, fm: fm) != nil || hasRunnableManifest(in: sub, fm: fm) {
                    collected.append(sub)
                }
            }
        }
        return collected
    }

    private static func hasRunnableManifest(in dirURL: URL, fm: FileManager) -> Bool {
        let pkgURL = dirURL.appendingPathComponent("package.json")
        if fm.fileExists(atPath: pkgURL.path),
           let data = try? Data(contentsOf: pkgURL),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let scripts = json["scripts"] as? [String: String] {
            if ["dev", "start", "serve"].contains(where: { scripts[$0] != nil }) {
                return true
            }
            return false
        }

        for marker in ["go.mod", "Cargo.toml", "manage.py", "docker-compose.yml", "docker-compose.yaml", "compose.yml", "compose.yaml"] {
            if fm.fileExists(atPath: dirURL.appendingPathComponent(marker).path) {
                return true
            }
        }
        return false
    }

    private static func immediateSubdirectories(of dirURL: URL, fm: FileManager) -> [URL] {
        guard let entries = try? fm.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        return entries
            .filter { url in
                let name = url.lastPathComponent
                guard !ignoredDirectoryNames.contains(name) else { return false }
                let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                return (values?.isDirectory == true) && (values?.isSymbolicLink != true)
            }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    private static func buildExistingLookup(_ projects: [Project]) -> Set<String> {
        var keys = Set<String>()
        for project in projects {
            let canonical = URL(fileURLWithPath: project.path, isDirectory: true)
                .resolvingSymlinksInPath()
                .standardizedFileURL
                .path
            keys.insert(projectIdentityKey(path: canonical, command: project.effectiveCommandTemplate))
        }
        return keys
    }

    private static func projectIdentityKey(path: String, command: String) -> String {
        let normCmd = command.trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(path)|\(normCmd)"
    }
}
