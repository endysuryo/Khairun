import Darwin
import Foundation

enum ProjectConfigError: LocalizedError, Equatable {
    case fileTooLarge(maxBytes: Int)
    case unsupportedSchemaVersion(found: Int, supported: Int)
    case tooManyConfigurations(max: Int)
    case invalidWorkingDirectory(String)
    case invalidConfiguration(name: String, reason: String)
    case duplicateConfigurationName(String)
    case writePermissionDenied(path: String)
    case malformedJSON(String)

    var errorDescription: String? {
        switch self {
        case .fileTooLarge(let maxBytes):
            return "Configuration file exceeds the maximum allowed size (\(maxBytes / 1024) KB)."
        case .unsupportedSchemaVersion(let found, let supported):
            return "Unsupported configuration schemaVersion \(found) (supported: \(supported)). Please update Khairun."
        case .tooManyConfigurations(let max):
            return "Configuration file contains more than the maximum \(max) entries."
        case .invalidWorkingDirectory(let cwd):
            return "Invalid working directory '\(cwd)': must be a relative path inside the repository root."
        case .invalidConfiguration(let name, let reason):
            let label = name.isEmpty ? "unnamed entry" : "'\(name)'"
            return "Invalid configuration \(label): \(reason)"
        case .duplicateConfigurationName(let name):
            return "Duplicate configuration name '\(name)' in repository config."
        case .writePermissionDenied(let path):
            return "Permission denied when writing repository config at \(path)."
        case .malformedJSON(let detail):
            return "Failed to parse repository config JSON: \(detail)"
        }
    }
}

/// Service for detecting, validating, sanitizing, and atomically writing `khairun.json`.
enum ProjectConfigService {
    private static let maxParentSearchDepth = 4
    private static let sensitiveEnvTokens = [
        "SECRET",
        "TOKEN",
        "PASSWORD",
        "PASSWD",
        "API_KEY",
        "APIKEY",
        "PRIVATE_KEY",
        "PRIVATE",
        "CREDENTIAL",
        "AUTH",
        "DATABASE_URL",
        "DB_URL",
        "CONNECTION_STRING",
        "AWS_ACCESS",
        "AWS_SECRET",
        "BEARER",
        "SIGNING_KEY",
        "ENCRYPTION_KEY",
        "CERT",
        "COOKIE"
    ]

    /// Filters out likely secret environment variables so credentials are never written to git-tracked configs.
    static func filterSafeEnv(_ env: [String: String]) -> (safe: [String: String], excludedKeys: [String]) {
        var safe: [String: String] = [:]
        var excluded: [String] = []

        for (key, value) in env {
            let upper = key.uppercased()
            let isSensitive = sensitiveEnvTokens.contains { token in
                upper.contains(token)
            }
            if isSensitive {
                excluded.append(key)
            } else {
                safe[key] = value
            }
        }

        return (safe, excluded.sorted())
    }

    /// Walks up from `folderPath` (up to 4 levels) looking for a `.git` marker.
    /// Falls back to `folderPath` itself when no git repository root is found.
    static func resolveRepoRoot(for folderPath: String) -> URL {
        let startURL = URL(fileURLWithPath: folderPath, isDirectory: true).standardizedFileURL
        let fm = FileManager.default
        var current = startURL

        for _ in 0...maxParentSearchDepth {
            let gitURL = current.appendingPathComponent(".git")
            if fm.fileExists(atPath: gitURL.path) {
                return current
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                break
            }
            current = parent
        }
        return startURL
    }

    /// Returns the default `khairun.json` location for saving a project's config.
    static func defaultConfigFileURL(for projectPath: String) -> URL {
        if let existing = findConfigFile(in: projectPath) {
            return existing
        }
        return resolveRepoRoot(for: projectPath).appendingPathComponent(ProjectConfigFile.primaryFileName)
    }

    /// Searches `folderPath` (and optionally parent folders up to the `.git` root) for `khairun.json` or `.khairun.json`.
    static func findConfigFile(in folderPath: String, searchParentToGitRoot: Bool = true) -> URL? {
        let fm = FileManager.default
        var current = URL(fileURLWithPath: folderPath, isDirectory: true).standardizedFileURL

        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: current.path, isDirectory: &isDir), isDir.boolValue else {
            return nil
        }

        let maxSteps = searchParentToGitRoot ? maxParentSearchDepth : 0
        for _ in 0...maxSteps {
            for filename in ProjectConfigFile.supportedFileNames {
                let candidate = current.appendingPathComponent(filename)
                var candidateIsDir: ObjCBool = false
                if fm.fileExists(atPath: candidate.path, isDirectory: &candidateIsDir), !candidateIsDir.boolValue {
                    return candidate
                }
            }

            let gitURL = current.appendingPathComponent(".git")
            if fm.fileExists(atPath: gitURL.path) {
                break
            }

            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                break
            }
            current = parent
        }

        return nil
    }

    /// Validates that `cwd` is a safe relative path staying within `rootURL` (no absolute paths, `..` traversal, or symlink escape).
    static func validateWorkingDirectory(_ cwd: String?, relativeTo rootURL: URL) throws -> URL {
        let canonicalRoot = rootURL.resolvingSymlinksInPath().standardizedFileURL
        let trimmed = cwd?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if trimmed.isEmpty || trimmed == "." {
            return canonicalRoot
        }

        if trimmed.hasPrefix("/") || trimmed.hasPrefix("~") {
            throw ProjectConfigError.invalidWorkingDirectory(trimmed)
        }

        let candidate = canonicalRoot
            .appendingPathComponent(trimmed, isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL

        let rootPrefix = canonicalRoot.path.hasSuffix("/") ? canonicalRoot.path : canonicalRoot.path + "/"
        guard candidate.path == canonicalRoot.path || candidate.path.hasPrefix(rootPrefix) else {
            throw ProjectConfigError.invalidWorkingDirectory(trimmed)
        }

        return candidate
    }

    /// Reads and validates a `khairun.json` file from disk.
    static func load(from fileURL: URL) throws -> ProjectConfigFile {
        let fm = FileManager.default
        let attrs = try fm.attributesOfItem(atPath: fileURL.path)
        if let fileSize = attrs[.size] as? NSNumber, fileSize.intValue > ProjectConfigFile.maxFileSizeBytes {
            throw ProjectConfigError.fileTooLarge(maxBytes: ProjectConfigFile.maxFileSizeBytes)
        }

        let data = try Data(contentsOf: fileURL)
        if data.count > ProjectConfigFile.maxFileSizeBytes {
            throw ProjectConfigError.fileTooLarge(maxBytes: ProjectConfigFile.maxFileSizeBytes)
        }

        let decoded: ProjectConfigFile
        do {
            decoded = try JSONDecoder().decode(ProjectConfigFile.self, from: data)
        } catch {
            throw ProjectConfigError.malformedJSON(error.localizedDescription)
        }

        guard decoded.schemaVersion >= 1 && decoded.schemaVersion <= ProjectConfigFile.currentSchemaVersion else {
            throw ProjectConfigError.unsupportedSchemaVersion(
                found: decoded.schemaVersion,
                supported: ProjectConfigFile.currentSchemaVersion
            )
        }

        guard decoded.configurations.count <= ProjectConfigFile.maxConfigurations else {
            throw ProjectConfigError.tooManyConfigurations(max: ProjectConfigFile.maxConfigurations)
        }

        let rootURL = fileURL.deletingLastPathComponent()
        var seenNames = Set<String>()

        for entry in decoded.configurations {
            let trimmedName = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedName.isEmpty else {
                throw ProjectConfigError.invalidConfiguration(name: "", reason: "Configuration name cannot be empty.")
            }
            let normalizedKey = trimmedName.lowercased()
            guard !seenNames.contains(normalizedKey) else {
                throw ProjectConfigError.duplicateConfigurationName(trimmedName)
            }
            seenNames.insert(normalizedKey)

            _ = try validateWorkingDirectory(entry.cwd, relativeTo: rootURL)

            if let port = entry.port, !(1...65535).contains(port) {
                throw ProjectConfigError.invalidConfiguration(name: trimmedName, reason: "Port must be between 1 and 65535.")
            }

            switch entry.type {
            case .custom:
                let cmd = entry.command?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !cmd.isEmpty else {
                    throw ProjectConfigError.invalidConfiguration(name: trimmedName, reason: "Custom command cannot be empty.")
                }
            case .nodeScript:
                let script = entry.node?.script?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let subCmd = entry.node?.command?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !script.isEmpty || !subCmd.isEmpty else {
                    throw ProjectConfigError.invalidConfiguration(name: trimmedName, reason: "Node configuration must specify a script or command.")
                }
            }
        }

        return decoded
    }

    /// Inserts or updates a configuration entry in `fileURL` atomically without clobbering sibling entries.
    static func upsert(entry: ProjectConfigEntry, previousName: String? = nil, into fileURL: URL) throws {
        let fm = FileManager.default
        let parentDir = fileURL.deletingLastPathComponent()

        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: parentDir.path, isDirectory: &isDir), isDir.boolValue else {
            throw ProjectConfigError.writePermissionDenied(path: fileURL.path)
        }

        if fm.fileExists(atPath: fileURL.path) {
            guard fm.isWritableFile(atPath: fileURL.path) else {
                throw ProjectConfigError.writePermissionDenied(path: fileURL.path)
            }
        } else {
            guard fm.isWritableFile(atPath: parentDir.path) else {
                throw ProjectConfigError.writePermissionDenied(path: fileURL.path)
            }
        }

        let trimmedEntryName = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEntryName.isEmpty else {
            throw ProjectConfigError.invalidConfiguration(name: "", reason: "Configuration name cannot be empty.")
        }
        _ = try validateWorkingDirectory(entry.cwd, relativeTo: parentDir)

        var configFile: ProjectConfigFile
        if fm.fileExists(atPath: fileURL.path) {
            configFile = try load(from: fileURL)
        } else {
            configFile = ProjectConfigFile(schemaVersion: ProjectConfigFile.currentSchemaVersion, configurations: [])
        }

        let targetLookupName = (previousName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? previousName!.trimmingCharacters(in: .whitespacesAndNewlines)
            : trimmedEntryName

        if let existingIdx = configFile.configurations.firstIndex(where: {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines) == targetLookupName
        }) {
            if let conflictIdx = configFile.configurations.firstIndex(where: {
                $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == trimmedEntryName.lowercased()
            }), conflictIdx != existingIdx {
                throw ProjectConfigError.duplicateConfigurationName(trimmedEntryName)
            }
            configFile.configurations[existingIdx] = entry
        } else if let sameNameIdx = configFile.configurations.firstIndex(where: {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == trimmedEntryName.lowercased()
        }) {
            configFile.configurations[sameNameIdx] = entry
        } else {
            guard configFile.configurations.count < ProjectConfigFile.maxConfigurations else {
                throw ProjectConfigError.tooManyConfigurations(max: ProjectConfigFile.maxConfigurations)
            }
            configFile.configurations.append(entry)
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var data = try encoder.encode(configFile)
        data.append(0x0A) // Trailing newline for clean git diffs

        do {
            try data.write(to: fileURL, options: [.atomic])
        } catch let error as NSError {
            if error.domain == NSCocoaErrorDomain && error.code == NSFileWriteNoPermissionError {
                throw ProjectConfigError.writePermissionDenied(path: fileURL.path)
            }
            if error.domain == NSPOSIXErrorDomain && (error.code == Int(EACCES) || error.code == Int(EROFS) || error.code == Int(EPERM)) {
                throw ProjectConfigError.writePermissionDenied(path: fileURL.path)
            }
            throw error
        }
    }
}
