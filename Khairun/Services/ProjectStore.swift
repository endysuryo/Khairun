import Foundation

enum ProjectValidationError: LocalizedError, Equatable {
    case emptyName
    case emptyPath
    case pathNotFound(String)
    case emptyCommand
    case invalidPort
    case duplicateEnvKey(String)

    var errorDescription: String? {
        switch self {
        case .emptyName:
            return "Project name cannot be empty."
        case .emptyPath:
            return "Project folder must be selected."
        case .pathNotFound(let path):
            return "Folder not found: \(path)"
        case .emptyCommand:
            return "Command cannot be empty."
        case .invalidPort:
            return "Port must be a number between 1 and 65535."
        case .duplicateEnvKey(let key):
            return "Duplicate environment variable: \(key)"
        }
    }
}

/// Resolves the Application Support storage directory for Khairun and performs a one-time
/// non-destructive migration of saved data from the legacy `KhairRun` directory if present.
enum AppStorageDirectory {
    static let directoryName = "Khairun"
    static let legacyDirectoryName = "KhairRun"

    static func defaultDirectory(fileManager: FileManager = .default) -> URL {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        let targetDir = appSupport.appendingPathComponent(directoryName, isDirectory: true)
        let legacyDir = appSupport.appendingPathComponent(legacyDirectoryName, isDirectory: true)
        migrateLegacyFilesIfNeeded(from: legacyDir, to: targetDir, fileManager: fileManager)
        return targetDir
    }

    static func migrateLegacyFilesIfNeeded(
        from legacyDir: URL,
        to targetDir: URL,
        fileManager: FileManager = .default
    ) {
        guard fileManager.fileExists(atPath: legacyDir.path) else { return }
        for fileName in ["projects.json", "groups.json"] {
            let sourceURL = legacyDir.appendingPathComponent(fileName)
            let destURL = targetDir.appendingPathComponent(fileName)
            guard fileManager.fileExists(atPath: sourceURL.path),
                  !fileManager.fileExists(atPath: destURL.path) else {
                continue
            }
            do {
                try fileManager.createDirectory(at: targetDir, withIntermediateDirectories: true)
                try fileManager.copyItem(at: sourceURL, to: destURL)
            } catch {
                // Non-fatal: leave legacy files untouched
            }
        }
    }
}

/// Penyimpanan daftar project ke `projects.json` di Application Support secara atomik.
final class ProjectStore: ObservableObject {
    @Published var projects: [Project] = []
    @Published var lastError: String?

    let fileURL: URL

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let dir = AppStorageDirectory.defaultDirectory()
            self.fileURL = dir.appendingPathComponent("projects.json")
        }
        load()
    }

    static func validate(_ project: Project) throws {
        let trimmedName = project.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw ProjectValidationError.emptyName
        }

        let trimmedPath = project.path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPath.isEmpty else {
            throw ProjectValidationError.emptyPath
        }

        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: trimmedPath, isDirectory: &isDir), isDir.boolValue else {
            throw ProjectValidationError.pathNotFound(trimmedPath)
        }

        let trimmedCommand = project.command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCommand.isEmpty else {
            throw ProjectValidationError.emptyCommand
        }

        if let port = project.port, !(1...65535).contains(port) {
            throw ProjectValidationError.invalidPort
        }
    }

    func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            projects = []
            return
        }
        do {
            let data = try Data(contentsOf: fileURL)
            projects = try JSONDecoder().decode([Project].self, from: data)
            lastError = nil
        } catch {
            projects = []
            lastError = "Failed to read projects.json: \(error.localizedDescription)"
        }
    }

    func save() {
        do {
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(projects)
            try data.write(to: fileURL, options: [.atomic])
            lastError = nil
        } catch {
            lastError = "Failed to save projects.json: \(error.localizedDescription)"
        }
    }

    func add(_ project: Project) {
        projects.append(project)
        save()
    }

    func update(_ project: Project) {
        guard let index = projects.firstIndex(where: { $0.id == project.id }) else { return }
        projects[index] = project
        save()
    }

    func delete(_ project: Project) {
        projects.removeAll { $0.id == project.id }
        save()
    }

    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        projects.move(fromOffsets: source, toOffset: destination)
        save()
    }
}
