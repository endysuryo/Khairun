import XCTest
@testable import Khairun

final class EnvAndWorkspaceTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Khairun-EnvWorkspaceTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    func testDotEnvParserHandlesQuotesExportsCommentsAndEscapes() {
        let content = """
        # Comment line
        APP_NAME=Khairun
        export API_URL="https://api.example.com/v1" # trailing comment
        SINGLE='hello # not a comment'
        MULTILINE="line1\\nline2"
        EMPTY_VAL=
        INVALID KEY=ignored
        """

        let parsed = Dictionary(DotEnvParser.parse(content: content), uniquingKeysWith: { _, latest in latest })
        XCTAssertEqual(parsed["APP_NAME"], "Khairun")
        XCTAssertEqual(parsed["API_URL"], "https://api.example.com/v1")
        XCTAssertEqual(parsed["SINGLE"], "hello # not a comment")
        XCTAssertEqual(parsed["MULTILINE"], "line1\nline2")
        XCTAssertEqual(parsed["EMPTY_VAL"], "")
        XCTAssertNil(parsed["INVALID KEY"])
    }

    func testDotEnvLivePrecedenceInRunnerSession() throws {
        try "SHARED=from_env\nONLY_BASE=base\n".write(
            to: tempDir.appendingPathComponent(".env"),
            atomically: true,
            encoding: .utf8
        )
        try "SHARED=from_local\nOVERRIDE_ME=from_local\n".write(
            to: tempDir.appendingPathComponent(".env.local"),
            atomically: true,
            encoding: .utf8
        )

        let project = Project(
            name: "Env Precedence",
            path: tempDir.path,
            command: "echo hi",
            env: ["OVERRIDE_ME": "from_inline"],
            envFiles: [".env", ".env.local"]
        )
        let session = RunnerSession(project: project)
        let envMap = envDictionary(from: session.buildEnvironment())

        XCTAssertEqual(envMap["ONLY_BASE"], "base")
        XCTAssertEqual(envMap["SHARED"], "from_local")
        XCTAssertEqual(envMap["OVERRIDE_ME"], "from_inline")

        // Mutate .env.local on disk and verify next buildEnvironment() picks up the live change
        try "SHARED=updated_live\n".write(
            to: tempDir.appendingPathComponent(".env.local"),
            atomically: true,
            encoding: .utf8
        )
        let updatedEnvMap = envDictionary(from: session.buildEnvironment())
        XCTAssertEqual(updatedEnvMap["SHARED"], "updated_live")
    }

    func testDiscoverDotEnvFilesIgnoresExampleTemplates() throws {
        try "A=1\n".write(to: tempDir.appendingPathComponent(".env"), atomically: true, encoding: .utf8)
        try "B=2\n".write(to: tempDir.appendingPathComponent(".env.local"), atomically: true, encoding: .utf8)
        try "C=3\n".write(to: tempDir.appendingPathComponent(".env.example"), atomically: true, encoding: .utf8)
        try "D=4\n".write(to: tempDir.appendingPathComponent(".env.sample"), atomically: true, encoding: .utf8)

        let discovered = DotEnvParser.discoverDotEnvFiles(in: tempDir.path)
        XCTAssertEqual(discovered, [".env", ".env.local"])
    }

    func testProjectConfigEntryExportsRelativeEnvFilesOnlyAndKeepsSchemaV1() throws {
        let project = Project(
            name: "Web App",
            path: tempDir.path,
            command: "yarn dev",
            port: 5173,
            envFiles: [".env", ".env.local", "/etc/secret.env"]
        )

        let conversion = ProjectConfigEntry.from(project: project, configRootURL: tempDir, includeEnv: false)
        XCTAssertEqual(conversion.entry.envFiles, [".env", ".env.local"])

        let configURL = tempDir.appendingPathComponent("khairun.json")
        try ProjectConfigService.upsert(entry: conversion.entry, previousName: nil, into: configURL)

        let loaded = try ProjectConfigService.load(from: configURL)
        XCTAssertEqual(loaded.schemaVersion, 1)
        XCTAssertEqual(loaded.configurations.first?.envFiles, [".env", ".env.local"])

        let restored = loaded.configurations[0].toProject(configFileURL: configURL)
        XCTAssertEqual(restored.envFiles, [".env", ".env.local"])
    }

    func testWorkspaceScannerDetectsMonorepoStandardReposAndSkipsNodeModules() throws {
        let fm = FileManager.default

        // 1. Standard Go repo
        let goRepo = tempDir.appendingPathComponent("billing-api", isDirectory: true)
        try fm.createDirectory(at: goRepo, withIntermediateDirectories: true)
        try "module billing\n".write(to: goRepo.appendingPathComponent("go.mod"), atomically: true, encoding: .utf8)

        // 2. Monorepo with apps/web and apps/api + ignored node_modules
        let monoWeb = tempDir.appendingPathComponent("fullstack-mono/apps/web", isDirectory: true)
        let monoApi = tempDir.appendingPathComponent("fullstack-mono/apps/api", isDirectory: true)
        let ignoredMod = tempDir.appendingPathComponent("fullstack-mono/node_modules/fake-pkg", isDirectory: true)
        try fm.createDirectory(at: monoWeb, withIntermediateDirectories: true)
        try fm.createDirectory(at: monoApi, withIntermediateDirectories: true)
        try fm.createDirectory(at: ignoredMod, withIntermediateDirectories: true)

        try #"{"name":"web","scripts":{"dev":"vite"}}"#.write(
            to: monoWeb.appendingPathComponent("package.json"),
            atomically: true,
            encoding: .utf8
        )
        try "module api\n".write(to: monoApi.appendingPathComponent("go.mod"), atomically: true, encoding: .utf8)
        try #"{"name":"fake","scripts":{"dev":"node index.js"}}"#.write(
            to: ignoredMod.appendingPathComponent("package.json"),
            atomically: true,
            encoding: .utf8
        )

        let existing = Project(name: "Existing Go", path: goRepo.path, command: "go run .", port: 8080)
        let scanned = WorkspaceScanner.scan(rootFolderPath: tempDir.path, existingProjects: [existing], maxDepth: 3)

        XCTAssertEqual(scanned.count, 3)

        let billing = scanned.first { $0.path == goRepo.resolvingSymlinksInPath().standardizedFileURL.path }
        XCTAssertNotNil(billing)
        XCTAssertTrue(billing?.isAlreadyImported == true)

        let web = scanned.first { $0.path == monoWeb.resolvingSymlinksInPath().standardizedFileURL.path }
        XCTAssertEqual(web?.groupHint, "fullstack-mono")
        XCTAssertEqual(web?.port, 5173)
        XCTAssertFalse(web?.isAlreadyImported == true)

        let api = scanned.first { $0.path == monoApi.resolvingSymlinksInPath().standardizedFileURL.path }
        XCTAssertEqual(api?.groupHint, "fullstack-mono")
        XCTAssertEqual(api?.port, 8080)
    }

    func testProjectDecodingBackwardCompatibilityWithNewFase2Fields() throws {
        let legacyJSON = """
        {
            "id": "11111111-1111-1111-1111-111111111111",
            "name": "Legacy",
            "path": "/tmp",
            "command": "npm run dev",
            "env": {},
            "autoStart": false
        }
        """
        let decoded = try JSONDecoder().decode(Project.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.envFiles, [])
        XCTAssertFalse(decoded.isPinned)
        XCTAssertEqual(decoded.tags, [])
    }

    private func envDictionary(from pairs: [String]) -> [String: String] {
        var result: [String: String] = [:]
        for pair in pairs {
            guard let eq = pair.firstIndex(of: "=") else { continue }
            result[String(pair[..<eq])] = String(pair[pair.index(after: eq)...])
        }
        return result
    }
}
