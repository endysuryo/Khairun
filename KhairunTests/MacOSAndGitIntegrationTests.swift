import XCTest
@testable import Khairun

final class MacOSAndGitIntegrationTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Khairun-MacOSGitTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    func testGitBranchReaderStandardDetachedAndWorktree() throws {
        let fm = FileManager.default

        // 1. Standard repo with nested slash branch
        let repo = tempDir.appendingPathComponent("repo", isDirectory: true)
        let dotGit = repo.appendingPathComponent(".git", isDirectory: true)
        let subApp = repo.appendingPathComponent("apps/web", isDirectory: true)
        try fm.createDirectory(at: dotGit, withIntermediateDirectories: true)
        try fm.createDirectory(at: subApp, withIntermediateDirectories: true)

        try "ref: refs/heads/feat/payment-v2\n".write(
            to: dotGit.appendingPathComponent("HEAD"),
            atomically: true,
            encoding: .utf8
        )
        XCTAssertEqual(GitRepositoryWatcher.readBranch(at: repo.path), "feat/payment-v2")
        XCTAssertEqual(GitRepositoryWatcher.readBranch(at: subApp.path), "feat/payment-v2")

        // 2. Detached HEAD commit SHA
        try "a1b2c3d4e5f6789012345678901234567890abcd\n".write(
            to: dotGit.appendingPathComponent("HEAD"),
            atomically: true,
            encoding: .utf8
        )
        XCTAssertEqual(GitRepositoryWatcher.readBranch(at: repo.path), "a1b2c3d")

        // 3. Worktree `.git` file pointer
        let worktree = tempDir.appendingPathComponent("wt", isDirectory: true)
        let externalGitDir = tempDir.appendingPathComponent("real-gitdir", isDirectory: true)
        try fm.createDirectory(at: worktree, withIntermediateDirectories: true)
        try fm.createDirectory(at: externalGitDir, withIntermediateDirectories: true)
        try "gitdir: ../real-gitdir\n".write(
            to: worktree.appendingPathComponent(".git"),
            atomically: true,
            encoding: .utf8
        )
        try "ref: refs/heads/hotfix/login\n".write(
            to: externalGitDir.appendingPathComponent("HEAD"),
            atomically: true,
            encoding: .utf8
        )
        XCTAssertEqual(GitRepositoryWatcher.readBranch(at: worktree.path), "hotfix/login")
    }

    func testGitWatcherDetectsBranchSwitchForActiveProject() throws {
        let fm = FileManager.default
        let repo = tempDir.appendingPathComponent("live-repo", isDirectory: true)
        let dotGit = repo.appendingPathComponent(".git", isDirectory: true)
        try fm.createDirectory(at: dotGit, withIntermediateDirectories: true)

        let headURL = dotGit.appendingPathComponent("HEAD")
        try "ref: refs/heads/main\n".write(to: headURL, atomically: true, encoding: .utf8)

        let project = Project(name: "Live Git App", path: repo.path, command: "echo ok")
        let watcher = GitRepositoryWatcher()
        defer { watcher.stopAll() }

        watcher.syncProjects([project], isProjectActive: { $0 == project.id })

        let initialLoaded = waitUntil(timeout: 3.0) {
            watcher.branchByProjectID[project.id] == "main"
        }
        XCTAssertTrue(initialLoaded)

        // Simulate atomic git checkout (HEAD.lock -> HEAD)
        let lockURL = dotGit.appendingPathComponent("HEAD.lock")
        try "ref: refs/heads/develop\n".write(to: lockURL, atomically: true, encoding: .utf8)
        _ = try fm.replaceItemAt(headURL, withItemAt: lockURL)

        let switched = waitUntil(timeout: 5.0) {
            watcher.branchByProjectID[project.id] == "develop"
                && watcher.branchChangedNoticeByProjectID[project.id] == "develop"
        }
        XCTAssertTrue(switched, "Expected branch switch notice to 'develop', got \(watcher.branchByProjectID)")
    }

    func testListAndSwitchLocalGitBranches() throws {
        let fm = FileManager.default
        let repo = tempDir.appendingPathComponent("real-git-repo", isDirectory: true)
        try fm.createDirectory(at: repo, withIntermediateDirectories: true)

        func runGit(_ args: [String]) throws {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            process.arguments = ["-C", repo.path] + args
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, 0, "git \(args.joined(separator: " ")) failed")
        }

        try runGit(["init", "-b", "main"])
        try runGit(["config", "user.email", "test@khairun.local"])
        try runGit(["config", "user.name", "Khairun Test"])
        try "hello\n".write(to: repo.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
        try runGit(["add", "README.md"])
        try runGit(["commit", "-m", "initial commit"])
        try runGit(["branch", "feature/login"])

        let branches = GitRepositoryWatcher.listLocalBranches(at: repo.path)
        XCTAssertTrue(branches.contains("main"), "Expected main in \(branches)")
        XCTAssertTrue(branches.contains("feature/login"), "Expected feature/login in \(branches)")

        let switchResult = GitRepositoryWatcher.switchLocalBranch("feature/login", at: repo.path)
        if case .failure(let error) = switchResult {
            XCTFail("Expected branch switch to succeed, got \(error.localizedDescription)")
        }
        XCTAssertEqual(GitRepositoryWatcher.readBranch(at: repo.path), "feature/login")

        let invalidResult = GitRepositoryWatcher.switchLocalBranch("branch-does-not-exist", at: repo.path)
        if case .failure(let error) = invalidResult {
            XCTAssertFalse(error.localizedDescription.isEmpty)
        } else {
            XCTFail("Expected failure when switching to non-existent branch")
        }
    }

    func testURLSchemeCommandParsing() {
        XCTAssertEqual(
            AppCommandRouter.parseURL(URL(string: "khairun://start?name=Web%20App")!),
            .start(name: "Web App")
        )
        XCTAssertEqual(
            AppCommandRouter.parseURL(URL(string: "khairun://stop?name=API")!),
            .stop(name: "API")
        )
        XCTAssertEqual(
            AppCommandRouter.parseURL(URL(string: "khairun://restart?name=Worker")!),
            .restart(name: "Worker")
        )
        XCTAssertEqual(
            AppCommandRouter.parseURL(URL(string: "khairun://stop-all")!),
            .stopAll
        )
        XCTAssertEqual(
            AppCommandRouter.parseURL(URL(string: "khairun://open?name=Dashboard")!),
            .open(name: "Dashboard")
        )
        XCTAssertEqual(
            AppCommandRouter.parseURL(URL(string: "khairun://open")!),
            .open(name: nil)
        )
        XCTAssertNil(AppCommandRouter.parseURL(URL(string: "https://example.com/start?name=API")!))
        XCTAssertNil(AppCommandRouter.parseURL(URL(string: "khairun://start")!))
    }

    func testExpandedAppSettingsEnumsAndDefaults() {
        XCTAssertTrue(PreferredEditor.allCases.contains(.windsurf))
        XCTAssertTrue(PreferredEditor.allCases.contains(.antigravity))
        XCTAssertTrue(PreferredTerminal.allCases.contains(.ghostty))
        XCTAssertTrue(PreferredTerminal.allCases.contains(.iterm2))
        XCTAssertTrue(PreferredTerminal.allCases.contains(.warp))
        XCTAssertEqual(DockVisibilityMode.allCases.count, 3)
        XCTAssertEqual(GlobalHotKeyPreset.ctrlOptionSpace.keyCode, 49)
    }

    private func waitUntil(timeout: TimeInterval, condition: @escaping () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return condition()
    }
}
