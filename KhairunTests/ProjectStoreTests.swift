import XCTest
@testable import Khairun

final class ProjectStoreTests: XCTestCase {
    private var tempDir: URL!
    private var storeURL: URL!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KhairunStoreTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        storeURL = tempDir.appendingPathComponent("projects.json")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    func testAtomicSaveAndReloadRoundTrip() throws {
        let store = ProjectStore(fileURL: storeURL)
        let project = Project(
            name: "Web App",
            path: tempDir.path,
            command: "yarn dev --port {PORT}",
            port: 3000,
            env: ["NODE_ENV": "development"],
            autoStart: true
        )
        store.add(project)
        XCTAssertNil(store.lastError)
        XCTAssertTrue(FileManager.default.fileExists(atPath: storeURL.path))

        // Pastikan JSON rapi dan terbaca manusia
        let rawJSON = try String(contentsOf: storeURL, encoding: .utf8)
        XCTAssertTrue(rawJSON.contains("\"Web App\""))
        XCTAssertTrue(rawJSON.contains("\"NODE_ENV\""))

        let reloaded = ProjectStore(fileURL: storeURL)
        XCTAssertEqual(reloaded.projects, [project])
    }

    func testUpdateAndDeletePersistCorrectly() {
        let store = ProjectStore(fileURL: storeURL)
        var project = Project(name: "API", path: tempDir.path, command: "go run .", port: 8080)
        store.add(project)

        project.name = "API v2"
        project.port = 8090
        store.update(project)

        let afterUpdate = ProjectStore(fileURL: storeURL)
        XCTAssertEqual(afterUpdate.projects.first?.name, "API v2")
        XCTAssertEqual(afterUpdate.projects.first?.port, 8090)

        afterUpdate.delete(project)
        let afterDelete = ProjectStore(fileURL: storeURL)
        XCTAssertTrue(afterDelete.projects.isEmpty)
    }

    func testValidationRejectsInvalidInputsAndAcceptsValid() {
        XCTAssertThrowsError(try ProjectStore.validate(
            Project(name: " ", path: tempDir.path, command: "echo hi")
        )) { error in
            XCTAssertEqual(error as? ProjectValidationError, .emptyName)
        }

        XCTAssertThrowsError(try ProjectStore.validate(
            Project(name: "App", path: "/nonexistent/khairun/path/xyz", command: "echo hi")
        ))

        XCTAssertThrowsError(try ProjectStore.validate(
            Project(name: "App", path: tempDir.path, command: "   ")
        )) { error in
            XCTAssertEqual(error as? ProjectValidationError, .emptyCommand)
        }

        XCTAssertThrowsError(try ProjectStore.validate(
            Project(name: "App", path: tempDir.path, command: "echo hi", port: 0)
        )) { error in
            XCTAssertEqual(error as? ProjectValidationError, .invalidPort)
        }

        XCTAssertThrowsError(try ProjectStore.validate(
            Project(name: "App", path: tempDir.path, command: "echo hi", port: 70000)
        )) { error in
            XCTAssertEqual(error as? ProjectValidationError, .invalidPort)
        }

        XCTAssertNoThrow(try ProjectStore.validate(
            Project(name: "App", path: tempDir.path, command: "echo hi", port: 3000)
        ))
    }

    func testPortSubstitutionAndEnvVar() {
        let project = Project(
            name: "EnvTest",
            path: tempDir.path,
            command: "node server.js --port {PORT}",
            port: 4321,
            env: ["APP_ENV": "local"]
        )
        let session = RunnerSession(project: project)
        XCTAssertEqual(session.resolvedCommand(), "node server.js --port 4321")
        let env = session.buildEnvironment()
        XCTAssertTrue(env.contains("PORT=4321"))
        XCTAssertTrue(env.contains("APP_ENV=local"))
    }

    func testMoveReordersAndPersistsProjects() {
        let store = ProjectStore(fileURL: storeURL)
        let p1 = Project(name: "First", path: tempDir.path, command: "echo 1")
        let p2 = Project(name: "Second", path: tempDir.path, command: "echo 2")
        let p3 = Project(name: "Third", path: tempDir.path, command: "echo 3")
        store.add(p1)
        store.add(p2)
        store.add(p3)

        // Move "Third" (index 2) to index 0
        store.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        XCTAssertEqual(store.projects.map(\.name), ["Third", "First", "Second"])

        let reloaded = ProjectStore(fileURL: storeURL)
        XCTAssertEqual(reloaded.projects.map(\.name), ["Third", "First", "Second"])
    }

    func testCustomIconValidationAndNormalization() {
        let validSymbol = CustomIcon.sfSymbol("terminal.fill", color: .blue)
        XCTAssertEqual(validSymbol?.kind, .sfSymbol)
        XCTAssertEqual(validSymbol?.value, "terminal.fill")
        XCTAssertEqual(validSymbol?.color, .blue)
        XCTAssertTrue(validSymbol?.isRenderable ?? false)

        XCTAssertNil(CustomIcon.sfSymbol("nonexistent.symbol.12345"))
        XCTAssertNil(CustomIcon.sfSymbol("   "))

        let rocket = CustomIcon.emoji("🚀")
        XCTAssertEqual(rocket?.kind, .emoji)
        XCTAssertEqual(rocket?.value, "🚀")
        XCTAssertNil(rocket?.color)

        let zwjEmoji = CustomIcon.emoji("  👨‍💻 dev ")
        XCTAssertEqual(zwjEmoji?.kind, .emoji)
        XCTAssertEqual(zwjEmoji?.value, "👨‍💻")

        XCTAssertTrue(CustomIcon.isEmojiInput("🚀"))
        XCTAssertTrue(CustomIcon.isEmojiInput("⚡️"))
        XCTAssertTrue(CustomIcon.isEmojiInput("👨‍💻"))
        XCTAssertFalse(CustomIcon.isEmojiInput("rocket"))
        XCTAssertFalse(CustomIcon.isEmojiInput("   "))

        XCTAssertNil(CustomIcon.emoji("   "))

        // Full system emoji catalog verification (~1,900+ unique emojis in macOS Character Viewer order)
        let categories = CustomIconCatalog.emojiCategories
        let allEmojis = CustomIconCatalog.emojiPresets
        XCTAssertEqual(categories.count, 8)
        XCTAssertEqual(categories.map { $0.emojis.first?.emoji }, ["😀", "🐶", "🍏", "⚽", "🚗", "⌚", "❤️", "🏳️"])
        XCTAssertEqual(Array(categories[0].emojis.prefix(8).map(\.emoji)), ["😀", "😃", "😄", "😁", "😆", "😅", "🤣", "😂"])
        XCTAssertGreaterThan(allEmojis.count, 1800)
        XCTAssertEqual(Set(allEmojis.map(\.id)).count, allEmojis.count, "All emoji IDs must be unique")
        XCTAssertTrue(allEmojis.contains { $0.emoji == "🚀" && $0.keywords.contains("rocket") })
        XCTAssertTrue(allEmojis.contains { $0.emoji == "🇮🇩" && $0.keywords.contains("indonesia") })
        XCTAssertTrue(allEmojis.contains { $0.emoji == "👨‍💻" })
        let excludedSet: Set<String> = ["🏳️‍🌈", "🏳️‍⚧️", "⚧️", "🫃", "🫄", "👨‍❤️‍👨", "👩‍❤️‍👩", "👨‍❤️‍💋‍👨", "👩‍❤️‍💋‍👩", "👨‍👨‍👦", "👩‍👩‍👦"]
        XCTAssertTrue(allEmojis.allSatisfy { !excludedSet.contains($0.emoji) })
    }

    func testProjectCustomIconPersistenceAndBackwardCompatibility() throws {
        let store = ProjectStore(fileURL: storeURL)
        var project = Project(
            name: "Icon App",
            path: tempDir.path,
            command: "echo hi",
            customIcon: CustomIcon.sfSymbol("server.rack", color: .teal)
        )
        store.add(project)

        let afterSymbol = ProjectStore(fileURL: storeURL)
        XCTAssertEqual(afterSymbol.projects.first?.customIcon, CustomIcon(kind: .sfSymbol, value: "server.rack", color: .teal))

        project.customIcon = CustomIcon.emoji("⚡️")
        store.update(project)
        let afterEmoji = ProjectStore(fileURL: storeURL)
        XCTAssertEqual(afterEmoji.projects.first?.customIcon, CustomIcon(kind: .emoji, value: "⚡️", color: nil))

        project.customIcon = nil
        store.update(project)
        let afterReset = ProjectStore(fileURL: storeURL)
        XCTAssertNil(afterReset.projects.first?.customIcon)

        let legacyJSON = """
        [
          {
            "name": "Legacy Project",
            "path": "\(tempDir.path)",
            "command": "npm start"
          }
        ]
        """
        let decoded = try JSONDecoder().decode([Project].self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.count, 1)
        XCTAssertNil(decoded[0].customIcon)
    }

    func testLegacyStorageMigrationCopiesWithoutOverwriting() throws {
        let legacyDir = tempDir.appendingPathComponent("KhairRun", isDirectory: true)
        let targetDir = tempDir.appendingPathComponent("Khairun", isDirectory: true)
        try FileManager.default.createDirectory(at: legacyDir, withIntermediateDirectories: true)

        let legacyProjects = legacyDir.appendingPathComponent("projects.json")
        let legacyGroups = legacyDir.appendingPathComponent("groups.json")
        try "[\"legacy-project\"]".write(to: legacyProjects, atomically: true, encoding: .utf8)
        try "[\"legacy-group\"]".write(to: legacyGroups, atomically: true, encoding: .utf8)

        AppStorageDirectory.migrateLegacyFilesIfNeeded(from: legacyDir, to: targetDir)

        let migratedProjects = targetDir.appendingPathComponent("projects.json")
        let migratedGroups = targetDir.appendingPathComponent("groups.json")
        XCTAssertEqual(try String(contentsOf: migratedProjects, encoding: .utf8), "[\"legacy-project\"]")
        XCTAssertEqual(try String(contentsOf: migratedGroups, encoding: .utf8), "[\"legacy-group\"]")

        // Ensure subsequent calls never overwrite newer target data
        try "[\"new-project\"]".write(to: migratedProjects, atomically: true, encoding: .utf8)
        AppStorageDirectory.migrateLegacyFilesIfNeeded(from: legacyDir, to: targetDir)
        XCTAssertEqual(try String(contentsOf: migratedProjects, encoding: .utf8), "[\"new-project\"]")
    }
}
