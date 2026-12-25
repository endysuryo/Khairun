import XCTest
@testable import Khairun

final class ProjectConfigTests: XCTestCase {
    private var tempDir: URL!
    private var savedTrustedFolders: [String] = []

    override func setUp() {
        super.setUp()
        savedTrustedFolders = AppSettings.trustedConfigFolders
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KhairunConfigFileTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        AppSettings.trustedConfigFolders = savedTrustedFolders
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    func testPortableConversionSanitizesMachineSpecificFieldsAndRoundTrips() throws {
        let subDir = tempDir.appendingPathComponent("apps/web", isDirectory: true)
        try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)

        let project = Project(
            name: "Web App",
            path: subDir.path,
            command: "",
            port: 5173,
            env: [
                "APP_MODE": "dev",
                "API_KEY": "secret-123"
            ],
            autoStart: true,
            runnerType: .nodeScript,
            packageManager: "/Users/someone/.nvm/versions/node/v22.0.0/bin/yarn",
            scriptCommand: "run",
            scriptName: "dev",
            arguments: "--port {PORT}",
            nodeRuntimePath: "/Users/someone/.nvm/versions/node/v22.0.0/bin/node",
            nodeOptions: "--max-old-space-size=4096",
            beforeLaunchTasks: [
                BeforeLaunchTask(title: "Install", command: "yarn install", isEnabled: true)
            ],
            browserURL: "http://localhost:{PORT}/app",
            openBrowserOnReady: true
        )

        let (entry, excluded) = ProjectConfigEntry.from(
            project: project,
            configRootURL: tempDir,
            includeEnv: true
        )

        XCTAssertEqual(excluded, ["API_KEY"])
        XCTAssertEqual(entry.cwd, "apps/web")
        XCTAssertEqual(entry.node?.packageManager, "yarn")
        XCTAssertEqual(entry.env, ["APP_MODE": "dev"])

        let configURL = tempDir.appendingPathComponent(ProjectConfigFile.primaryFileName)
        try ProjectConfigService.upsert(entry: entry, into: configURL)

        let rawText = try String(contentsOf: configURL, encoding: .utf8)
        XCTAssertTrue(rawText.hasSuffix("\n"))
        XCTAssertFalse(rawText.contains("autoStart"))
        XCTAssertFalse(rawText.contains("nodeRuntimePath"))
        XCTAssertFalse(rawText.contains("/Users/someone"))
        XCTAssertFalse(rawText.contains("secret-123"))

        let loaded = try ProjectConfigService.load(from: configURL)
        XCTAssertEqual(loaded.schemaVersion, 1)
        XCTAssertEqual(loaded.configurations.count, 1)

        let restored = loaded.configurations[0].toProject(configFileURL: configURL)
        XCTAssertEqual(restored.name, "Web App")
        XCTAssertEqual(
            URL(fileURLWithPath: restored.path).resolvingSymlinksInPath().path,
            subDir.resolvingSymlinksInPath().path
        )
        XCTAssertFalse(restored.autoStart)
        XCTAssertNil(restored.nodeRuntimePath)
        XCTAssertEqual(restored.packageManager, "yarn")
        XCTAssertEqual(restored.scriptName, "dev")
        XCTAssertEqual(restored.port, 5173)
        XCTAssertEqual(restored.browserURL, "http://localhost:{PORT}/app")
        XCTAssertTrue(restored.openBrowserOnReady)
        XCTAssertEqual(restored.env, ["APP_MODE": "dev"])
        XCTAssertEqual(restored.beforeLaunchTasks.count, 1)
        XCTAssertEqual(restored.configFilePath, configURL.standardizedFileURL.path)
        XCTAssertEqual(restored.configEntryName, "Web App")
    }

    func testSecretEnvFilterExcludesSensitiveKeysAndPreservesSafeKeys() {
        let env = [
            "NODE_ENV": "development",
            "APP_PORT_OFFSET": "10",
            "JWT_SECRET": "abc",
            "github_token": "ghp_xxx",
            "DB_PASSWORD": "pw",
            "STRIPE_API_KEY": "sk_live",
            "DATABASE_URL": "postgres://user:pass@host/db",
            "AUTH_CLIENT_ID": "id123"
        ]

        let result = ProjectConfigService.filterSafeEnv(env)
        XCTAssertEqual(result.safe, [
            "NODE_ENV": "development",
            "APP_PORT_OFFSET": "10"
        ])
        XCTAssertEqual(result.excludedKeys, [
            "AUTH_CLIENT_ID",
            "DATABASE_URL",
            "DB_PASSWORD",
            "JWT_SECRET",
            "STRIPE_API_KEY",
            "github_token"
        ])
    }

    func testSecurityBoundariesRejectTraversalOversizeAndFutureSchema() throws {
        let configURL = tempDir.appendingPathComponent(ProjectConfigFile.primaryFileName)

        // 1. Path traversal in cwd
        let traversalJSON = """
        {
          "schemaVersion": 1,
          "configurations": [
            { "name": "Bad", "type": "custom", "cwd": "../../etc", "command": "ls" }
          ]
        }
        """
        try traversalJSON.write(to: configURL, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try ProjectConfigService.load(from: configURL)) { error in
            XCTAssertEqual(error as? ProjectConfigError, .invalidWorkingDirectory("../../etc"))
        }

        // 2. Absolute cwd
        let absJSON = """
        {
          "schemaVersion": 1,
          "configurations": [
            { "name": "BadAbs", "type": "custom", "cwd": "/tmp", "command": "ls" }
          ]
        }
        """
        try absJSON.write(to: configURL, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try ProjectConfigService.load(from: configURL)) { error in
            XCTAssertEqual(error as? ProjectConfigError, .invalidWorkingDirectory("/tmp"))
        }

        // 3. Symlink escaping repository root
        let outsideDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KhairunOutside-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: outsideDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: outsideDir) }

        let escapeLink = tempDir.appendingPathComponent("escape")
        try FileManager.default.createSymbolicLink(at: escapeLink, withDestinationURL: outsideDir)

        let symlinkJSON = """
        {
          "schemaVersion": 1,
          "configurations": [
            { "name": "SymlinkEscape", "type": "custom", "cwd": "escape", "command": "ls" }
          ]
        }
        """
        try symlinkJSON.write(to: configURL, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try ProjectConfigService.load(from: configURL)) { error in
            XCTAssertEqual(error as? ProjectConfigError, .invalidWorkingDirectory("escape"))
        }

        // 4. Unsupported future schemaVersion
        let futureJSON = """
        {
          "schemaVersion": 99,
          "configurations": []
        }
        """
        try futureJSON.write(to: configURL, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try ProjectConfigService.load(from: configURL)) { error in
            XCTAssertEqual(error as? ProjectConfigError, .unsupportedSchemaVersion(found: 99, supported: 1))
        }

        // 5. File size exceeding 256 KB
        let oversizedPadding = String(repeating: "a", count: ProjectConfigFile.maxFileSizeBytes + 100)
        try oversizedPadding.write(to: configURL, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try ProjectConfigService.load(from: configURL)) { error in
            XCTAssertEqual(error as? ProjectConfigError, .fileTooLarge(maxBytes: ProjectConfigFile.maxFileSizeBytes))
        }
    }

    func testMultiConfigUpsertPreservesSiblingsAndRenamesInPlace() throws {
        let configURL = tempDir.appendingPathComponent(ProjectConfigFile.primaryFileName)

        let apiEntry = ProjectConfigEntry(name: "API", type: .custom, cwd: "api", command: "go run .", port: 8080)
        let webEntry = ProjectConfigEntry(
            name: "Web",
            type: .nodeScript,
            cwd: "web",
            node: .init(packageManager: "pnpm", command: "run", script: "dev"),
            port: 3000
        )

        try ProjectConfigService.upsert(entry: apiEntry, into: configURL)
        try ProjectConfigService.upsert(entry: webEntry, into: configURL)

        var loaded = try ProjectConfigService.load(from: configURL)
        XCTAssertEqual(loaded.configurations.map(\.name), ["API", "Web"])

        let renamedAPI = ProjectConfigEntry(name: "API Server", type: .custom, cwd: "api", command: "go run ./cmd", port: 8081)
        try ProjectConfigService.upsert(entry: renamedAPI, previousName: "API", into: configURL)

        loaded = try ProjectConfigService.load(from: configURL)
        XCTAssertEqual(loaded.configurations.map(\.name), ["API Server", "Web"])
        XCTAssertEqual(loaded.configurations[0].port, 8081)
    }

    func testFallbackDotfileAndParentGitRootDetection() throws {
        let gitDir = tempDir.appendingPathComponent(".git", isDirectory: true)
        let subService = tempDir.appendingPathComponent("services/auth", isDirectory: true)
        try FileManager.default.createDirectory(at: gitDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: subService, withIntermediateDirectories: true)

        let dotConfigURL = tempDir.appendingPathComponent(".khairun.json")
        let entry = ProjectConfigEntry(name: "Auth", type: .custom, cwd: "services/auth", command: "cargo run", port: 9000)
        try ProjectConfigService.upsert(entry: entry, into: dotConfigURL)

        let detected = ProjectConfigService.findConfigFile(in: subService.path)
        XCTAssertEqual(detected?.standardizedFileURL.path, dotConfigURL.standardizedFileURL.path)

        let repoRoot = ProjectConfigService.resolveRepoRoot(for: subService.path)
        XCTAssertEqual(repoRoot.standardizedFileURL.path, tempDir.standardizedFileURL.path)
    }

    func testTrustedConfigFolderPermissionLifecycle() {
        XCTAssertFalse(AppSettings.isConfigWriteTrusted(for: tempDir.path))
        AppSettings.trustConfigWrite(for: tempDir.path)
        XCTAssertTrue(AppSettings.isConfigWriteTrusted(for: tempDir.path))

        AppSettings.revokeConfigWrite(for: tempDir.path)
        XCTAssertFalse(AppSettings.isConfigWriteTrusted(for: tempDir.path))
    }

    func testProjectDecodingRemainsBackwardCompatibleWithoutConfigFields() throws {
        let legacyJSON = """
        {
          "name": "Legacy",
          "path": "/tmp",
          "command": "npm run dev"
        }
        """
        let decoded = try JSONDecoder().decode(Project.self, from: Data(legacyJSON.utf8))
        XCTAssertNil(decoded.configFilePath)
        XCTAssertNil(decoded.configEntryName)
        XCTAssertEqual(decoded.name, "Legacy")
    }

    func testConfigReimportPreservesLocalCustomIcon() throws {
        let configURL = tempDir.appendingPathComponent(ProjectConfigFile.primaryFileName)
        let customIcon = CustomIcon.emoji("🔥")
        let existingLocal = Project(
            name: "Web",
            path: tempDir.path,
            command: "npm run dev",
            port: 3000,
            customIcon: customIcon
        )
        let entry = ProjectConfigEntry(
            name: "Web",
            type: .custom,
            cwd: ".",
            command: "npm run dev -- --host",
            port: 3001
        )
        let merged = entry.toProject(configFileURL: configURL, existingLocal: existingLocal)
        XCTAssertEqual(merged.id, existingLocal.id)
        XCTAssertEqual(merged.port, 3001)
        XCTAssertEqual(merged.customIcon, customIcon)
    }
}
