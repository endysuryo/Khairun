import Combine
import Darwin
import Foundation

enum GitBranchError: LocalizedError, Equatable {
    case invalidRepository
    case emptyBranchName
    case commandFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidRepository:
            return "This folder is not a valid Git repository."
        case .emptyBranchName:
            return "Branch name cannot be empty."
        case .commandFailed(let message):
            return message
        }
    }
}

/// Lightweight, polling-free Git branch watcher that monitors `.git` directories
/// via `DispatchSourceFileSystemObject` to detect active branch names and branch switches.
final class GitRepositoryWatcher: ObservableObject {
    @Published private(set) var branchByProjectID: [UUID: String] = [:]
    @Published private(set) var branchChangedNoticeByProjectID: [UUID: String] = [:]

    private struct DirectoryWatch {
        let fd: Int32
        let source: DispatchSourceFileSystemObject
        var projectPaths: [UUID: String]
        var debounceWorkItem: DispatchWorkItem?
    }

    private let watchQueue = DispatchQueue(label: "com.khairun.git.watcher", qos: .utility)
    private var watchesByGitDir: [String: DirectoryWatch] = [:]
    private var isProjectActiveProvider: ((UUID) -> Bool)?

    deinit {
        stopAll()
    }

    /// Synchronizes watched repositories with the current list of projects.
    func syncProjects(_ projects: [Project], isProjectActive: @escaping (UUID) -> Bool) {
        self.isProjectActiveProvider = isProjectActive

        var desiredByGitDir: [String: [UUID: String]] = [:]
        var initialBranches: [UUID: String] = [:]

        for project in projects {
            if let gitDir = Self.resolveGitDirectory(for: project.path) {
                desiredByGitDir[gitDir.path, default: [:]][project.id] = project.path
                if let branch = Self.readBranch(inGitDirectory: gitDir) {
                    initialBranches[project.id] = branch
                }
            }
        }

        let validProjectIDs = Set(projects.map(\.id))
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.branchByProjectID = initialBranches
            self.branchChangedNoticeByProjectID = self.branchChangedNoticeByProjectID.filter {
                validProjectIDs.contains($0.key)
            }
        }

        watchQueue.async { [weak self] in
            guard let self else { return }

            // Stop watches no longer needed
            let obsoleteDirs = Set(self.watchesByGitDir.keys).subtracting(desiredByGitDir.keys)
            for dir in obsoleteDirs {
                if let watch = self.watchesByGitDir.removeValue(forKey: dir) {
                    watch.debounceWorkItem?.cancel()
                    watch.source.cancel()
                }
            }

            // Update or create watches
            for (gitDirPath, projectMap) in desiredByGitDir {
                if var existing = self.watchesByGitDir[gitDirPath] {
                    existing.projectPaths = projectMap
                    self.watchesByGitDir[gitDirPath] = existing
                } else {
                    self.installWatch(forGitDirPath: gitDirPath, projectPaths: projectMap)
                }
            }
        }
    }

    func dismissBranchChangedNotice(for projectID: UUID) {
        DispatchQueue.main.async { [weak self] in
            self?.branchChangedNoticeByProjectID.removeValue(forKey: projectID)
        }
    }

    func switchBranch(
        to branch: String,
        for project: Project,
        completion: @escaping (Result<String, GitBranchError>) -> Void
    ) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Self.switchLocalBranch(branch, at: project.path)
            switch result {
            case .success:
                let trimmed = branch.trimmingCharacters(in: .whitespacesAndNewlines)
                let updatedBranch = Self.readBranch(at: project.path) ?? trimmed
                DispatchQueue.main.async { [weak self] in
                    if let self {
                        let previous = self.branchByProjectID[project.id]
                        self.branchByProjectID[project.id] = updatedBranch
                        if let previous, previous != updatedBranch, self.isProjectActiveProvider?(project.id) == true {
                            self.branchChangedNoticeByProjectID[project.id] = updatedBranch
                        }
                    }
                    completion(.success(updatedBranch))
                }
            case .failure(let error):
                DispatchQueue.main.async {
                    completion(.failure(error))
                }
            }
        }
    }

    func stopAll() {
        watchQueue.sync {
            for watch in watchesByGitDir.values {
                watch.debounceWorkItem?.cancel()
                watch.source.cancel()
            }
            watchesByGitDir.removeAll()
        }
    }

    private func installWatch(forGitDirPath gitDirPath: String, projectPaths: [UUID: String]) {
        let fd = Darwin.open(gitDirPath, O_EVTONLY)
        guard fd >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .extend, .attrib],
            queue: watchQueue
        )

        source.setEventHandler { [weak self] in
            self?.scheduleRefresh(forGitDirPath: gitDirPath)
        }
        source.setCancelHandler {
            Darwin.close(fd)
        }

        watchesByGitDir[gitDirPath] = DirectoryWatch(
            fd: fd,
            source: source,
            projectPaths: projectPaths,
            debounceWorkItem: nil
        )
        source.resume()
    }

    private func scheduleRefresh(forGitDirPath gitDirPath: String) {
        guard var watch = watchesByGitDir[gitDirPath] else { return }
        watch.debounceWorkItem?.cancel()

        let workItem = DispatchWorkItem { [weak self] in
            guard let self, let currentWatch = self.watchesByGitDir[gitDirPath] else { return }
            let gitDirURL = URL(fileURLWithPath: gitDirPath, isDirectory: true)
            let newBranch = Self.readBranch(inGitDirectory: gitDirURL)
            let projectIDs = Array(currentWatch.projectPaths.keys)

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                for id in projectIDs {
                    let previous = self.branchByProjectID[id]
                    if let newBranch {
                        self.branchByProjectID[id] = newBranch
                        if let previous, previous != newBranch, self.isProjectActiveProvider?(id) == true {
                            self.branchChangedNoticeByProjectID[id] = newBranch
                        }
                    } else {
                        self.branchByProjectID.removeValue(forKey: id)
                    }
                }
            }
        }

        watch.debounceWorkItem = workItem
        watchesByGitDir[gitDirPath] = watch
        watchQueue.asyncAfter(deadline: .now() + 0.15, execute: workItem)
    }

    // MARK: - Static Pure-Foundation Git HEAD Readers

    /// Resolves the actual `.git` directory for `folderPath`, supporting standard repos and worktrees.
    static func resolveGitDirectory(for folderPath: String, maxParentDepth: Int = 6) -> URL? {
        let trimmed = folderPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let fm = FileManager.default
        var current = URL(fileURLWithPath: trimmed, isDirectory: true).standardizedFileURL

        for _ in 0...maxParentDepth {
            let dotGit = current.appendingPathComponent(".git")
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: dotGit.path, isDirectory: &isDir) {
                if isDir.boolValue {
                    return dotGit.resolvingSymlinksInPath().standardizedFileURL
                }
                // Worktree or submodule `.git` file pointing to `gitdir: <path>`
                if let content = try? String(contentsOf: dotGit, encoding: .utf8) {
                    let firstLine = content
                        .split(whereSeparator: \.isNewline)
                        .first
                        .map(String.init)?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    if firstLine.hasPrefix("gitdir:") {
                        let target = String(firstLine.dropFirst(7)).trimmingCharacters(in: .whitespaces)
                        if target.hasPrefix("/") {
                            return URL(fileURLWithPath: target, isDirectory: true)
                                .resolvingSymlinksInPath()
                                .standardizedFileURL
                        }
                        return current.appendingPathComponent(target, isDirectory: true)
                            .resolvingSymlinksInPath()
                            .standardizedFileURL
                    }
                }
            }

            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                break
            }
            current = parent
        }
        return nil
    }

    /// Reads the current Git branch name (or short 7-char SHA when detached) for `folderPath`.
    static func readBranch(at folderPath: String) -> String? {
        guard let gitDir = resolveGitDirectory(for: folderPath) else { return nil }
        return readBranch(inGitDirectory: gitDir)
    }

    static func readBranch(inGitDirectory gitDir: URL) -> String? {
        let headURL = gitDir.appendingPathComponent("HEAD")
        guard let raw = try? String(contentsOf: headURL, encoding: .utf8) else { return nil }
        let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return nil }

        let headsPrefix = "ref: refs/heads/"
        if line.hasPrefix(headsPrefix) {
            return String(line.dropFirst(headsPrefix.count))
        }
        let refPrefix = "ref: "
        if line.hasPrefix(refPrefix) {
            return String(line.dropFirst(refPrefix.count))
        }
        return String(line.prefix(7))
    }

    // MARK: - Local Branch Listing & Switching

    static func listLocalBranches(at folderPath: String) -> [String] {
        guard resolveGitDirectory(for: folderPath) != nil else { return [] }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = [
            "-C", folderPath,
            "for-each-ref",
            "--sort=-committerdate",
            "--format=%(refname:short)",
            "refs/heads"
        ]

        let stdoutPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0,
                  let output = String(data: data, encoding: .utf8) else {
                return []
            }
            return output
                .split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        } catch {
            return []
        }
    }

    static func switchLocalBranch(_ branch: String, at folderPath: String) -> Result<Void, GitBranchError> {
        let trimmedBranch = branch.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBranch.isEmpty else {
            return .failure(.emptyBranchName)
        }
        guard resolveGitDirectory(for: folderPath) != nil else {
            return .failure(.invalidRepository)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", folderPath, "switch", trimmedBranch]

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        do {
            try process.run()
            let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()

            if process.terminationStatus == 0 {
                return .success(())
            }

            let errText = String(data: stderrData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !errText.isEmpty {
                return .failure(.commandFailed(errText))
            }
            let outText = String(data: stdoutData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !outText.isEmpty {
                return .failure(.commandFailed(outText))
            }
            return .failure(.commandFailed("git switch exited with status \(process.terminationStatus)."))
        } catch {
            return .failure(.commandFailed(error.localizedDescription))
        }
    }
}
