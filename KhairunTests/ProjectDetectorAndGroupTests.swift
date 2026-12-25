import XCTest
@testable import Khairun

final class ProjectDetectorAndGroupTests: XCTestCase {
    private var tempDir: URL!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KhairunDetectorTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    private func makeSubdir(_ name: String) throws -> URL {
        let dir = tempDir.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testDetectsNodeWithLockfilesAndScriptPriority() throws {
        let yarnDir = try makeSubdir("yarn-vite")
        try "{}".write(to: yarnDir.appendingPathComponent("yarn.lock"), atomically: true, encoding: .utf8)
        let yarnPkg = """
        {
          "scripts": { "dev": "vite", "start": "vite preview" },
          "devDependencies": { "vite": "^5.0.0" }
        }
        """
        try yarnPkg.write(to: yarnDir.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)
        let yarnDetected = ProjectDetector.detect(at: yarnDir.path)
        XCTAssertEqual(yarnDetected?.command, "yarn dev")
        XCTAssertEqual(yarnDetected?.suggestedPort, 5173)

        let pnpmDir = try makeSubdir("pnpm-start")
        try "".write(to: pnpmDir.appendingPathComponent("pnpm-lock.yaml"), atomically: true, encoding: .utf8)
        let pnpmPkg = """
        { "scripts": { "start": "next start", "serve": "serve" }, "dependencies": { "next": "14.0.0" } }
        """
        try pnpmPkg.write(to: pnpmDir.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)
        let pnpmDetected = ProjectDetector.detect(at: pnpmDir.path)
        XCTAssertEqual(pnpmDetected?.command, "pnpm start")
        XCTAssertEqual(pnpmDetected?.suggestedPort, 3000)

        let bunDir = try makeSubdir("bun-serve")
        try "".write(to: bunDir.appendingPathComponent("bun.lockb"), atomically: true, encoding: .utf8)
        let bunPkg = """
        { "scripts": { "serve": "bun run index.ts" } }
        """
        try bunPkg.write(to: bunDir.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)
        let bunDetected = ProjectDetector.detect(at: bunDir.path)
        XCTAssertEqual(bunDetected?.command, "bun serve")

        let npmDir = try makeSubdir("npm-dev")
        let npmPkg = """
        { "scripts": { "dev": "nodemon index.js" } }
        """
        try npmPkg.write(to: npmDir.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)
        let npmDetected = ProjectDetector.detect(at: npmDir.path)
        XCTAssertEqual(npmDetected?.command, "npm run dev")
        XCTAssertEqual(npmDetected?.suggestedPort, 3000)
    }

    func testDetectsExpoAndReactNativePort8081() throws {
        let expoDir = try makeSubdir("expo-mobile")
        try "{}".write(to: expoDir.appendingPathComponent("yarn.lock"), atomically: true, encoding: .utf8)
        let expoPkg = """
        {
          "scripts": { "start": "expo start --dev-client" },
          "dependencies": { "expo": "~51.0.0", "react-native": "0.74.0" }
        }
        """
        try expoPkg.write(to: expoDir.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)
        let expoDetected = ProjectDetector.detect(at: expoDir.path)
        XCTAssertEqual(expoDetected?.command, "yarn start")
        XCTAssertEqual(expoDetected?.suggestedPort, 8081)

        let rnDir = try makeSubdir("rn-bare")
        let rnPkg = """
        {
          "scripts": { "start": "react-native start" },
          "dependencies": { "react-native": "0.74.0" }
        }
        """
        try rnPkg.write(to: rnDir.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)
        let rnDetected = ProjectDetector.detect(at: rnDir.path)
        XCTAssertEqual(rnDetected?.command, "npm start")
        XCTAssertEqual(rnDetected?.suggestedPort, 8081)
    }

    func testDetectsGoCargoDjangoComposeAndMakefile() throws {
        let goDir = try makeSubdir("go-app")
        try "module example.com/app\n".write(to: goDir.appendingPathComponent("go.mod"), atomically: true, encoding: .utf8)
        XCTAssertEqual(ProjectDetector.detect(at: goDir.path)?.command, "go run .")
        XCTAssertEqual(ProjectDetector.detect(at: goDir.path)?.suggestedPort, 8080)

        let rustDir = try makeSubdir("rust-app")
        try "[package]\nname=\"app\"\n".write(to: rustDir.appendingPathComponent("Cargo.toml"), atomically: true, encoding: .utf8)
        XCTAssertEqual(ProjectDetector.detect(at: rustDir.path)?.command, "cargo run")

        let pyDir = try makeSubdir("django-app")
        try "# django".write(to: pyDir.appendingPathComponent("manage.py"), atomically: true, encoding: .utf8)
        XCTAssertEqual(ProjectDetector.detect(at: pyDir.path)?.command, "python3 manage.py runserver")
        XCTAssertEqual(ProjectDetector.detect(at: pyDir.path)?.suggestedPort, 8000)

        let composeDir = try makeSubdir("compose-app")
        try "services:\n  web:\n".write(to: composeDir.appendingPathComponent("compose.yml"), atomically: true, encoding: .utf8)
        XCTAssertEqual(ProjectDetector.detect(at: composeDir.path)?.command, "docker compose up")

        let makeDir = try makeSubdir("make-app")
        try "build:\n\techo build\ndev:\n\techo dev\n".write(to: makeDir.appendingPathComponent("Makefile"), atomically: true, encoding: .utf8)
        XCTAssertEqual(ProjectDetector.detect(at: makeDir.path)?.command, "make dev")
    }

    func testGroupStorePersistenceAndProjectReferenceCleanup() {
        let groupURL = tempDir.appendingPathComponent("groups.json")
        let store = GroupStore(fileURL: groupURL)

        let p1 = UUID()
        let p2 = UUID()
        let group = ProjectGroup(name: "Fullstack", projectIDs: [p1, p2], startDelaySeconds: 1.5)
        store.add(group)

        let reloaded = GroupStore(fileURL: groupURL)
        XCTAssertEqual(reloaded.groups, [group])

        reloaded.removeProjectReferences(projectID: p1)
        let afterCleanup = GroupStore(fileURL: groupURL)
        XCTAssertEqual(afterCleanup.groups.first?.projectIDs, [p2])
    }

    func testTechStackDetection() throws {
        ProjectTechStack.clearCache()

        let rnDir = try makeSubdir("rn-app")
        try #"{"dependencies":{"react-native":"0.74.0","react":"18.2.0"}}"#.write(
            to: rnDir.appendingPathComponent("package.json"),
            atomically: true,
            encoding: .utf8
        )
        XCTAssertEqual(
            ProjectTechStack.detect(for: Project(name: "RN", path: rnDir.path, command: "yarn start")),
            .reactNative
        )

        let expoDir = try makeSubdir("expo-app")
        try #"{"dependencies":{"expo":"51.0.0","react-native":"0.74.0"}}"#.write(
            to: expoDir.appendingPathComponent("package.json"),
            atomically: true,
            encoding: .utf8
        )
        XCTAssertEqual(
            ProjectTechStack.detect(for: Project(name: "Expo", path: expoDir.path, command: "npx expo start")),
            .expo
        )

        let nextDir = try makeSubdir("next-app")
        try #"{"dependencies":{"next":"14.2.0","react":"18.2.0"}}"#.write(
            to: nextDir.appendingPathComponent("package.json"),
            atomically: true,
            encoding: .utf8
        )
        XCTAssertEqual(
            ProjectTechStack.detect(for: Project(name: "Next", path: nextDir.path, command: "npm run dev")),
            .nextjs
        )

        let viteDir = try makeSubdir("vite-app")
        try #"{"devDependencies":{"vite":"5.0.0"}}"#.write(
            to: viteDir.appendingPathComponent("package.json"),
            atomically: true,
            encoding: .utf8
        )
        XCTAssertEqual(
            ProjectTechStack.detect(for: Project(name: "Vite", path: viteDir.path, command: "npm run dev")),
            .vite
        )

        let goDir = try makeSubdir("go-stack")
        try "module example.com/app\n".write(
            to: goDir.appendingPathComponent("go.mod"),
            atomically: true,
            encoding: .utf8
        )
        XCTAssertEqual(
            ProjectTechStack.detect(for: Project(name: "Go", path: goDir.path, command: "go run .")),
            .go
        )

        let rustDir = try makeSubdir("rust-stack")
        try "[package]\nname=\"app\"\n".write(
            to: rustDir.appendingPathComponent("Cargo.toml"),
            atomically: true,
            encoding: .utf8
        )
        XCTAssertEqual(
            ProjectTechStack.detect(for: Project(name: "Rust", path: rustDir.path, command: "cargo run")),
            .rust
        )

        let djangoDir = try makeSubdir("django-stack")
        try "# django".write(
            to: djangoDir.appendingPathComponent("manage.py"),
            atomically: true,
            encoding: .utf8
        )
        XCTAssertEqual(
            ProjectTechStack.detect(for: Project(name: "Django", path: djangoDir.path, command: "python3 manage.py runserver")),
            .django
        )

        let dockerDir = try makeSubdir("docker-stack")
        try "services:\n  app:\n".write(
            to: dockerDir.appendingPathComponent("compose.yml"),
            atomically: true,
            encoding: .utf8
        )
        XCTAssertEqual(
            ProjectTechStack.detect(for: Project(name: "Docker", path: dockerDir.path, command: "docker compose up")),
            .docker
        )

        let emptyDir = try makeSubdir("shell-stack")
        XCTAssertEqual(
            ProjectTechStack.detect(for: Project(name: "Shell", path: emptyDir.path, command: "echo hello")),
            .shell
        )
    }

    func testGroupGraphBackwardCompatibleDecoding() throws {
        let groupID = UUID()
        let p1 = UUID()
        let p2 = UUID()
        let legacyJSON = """
        [
          {
            "id": "\(groupID.uuidString)",
            "name": "Legacy",
            "projectIDs": ["\(p1.uuidString)", "\(p2.uuidString)"],
            "startDelaySeconds": 0.5
          }
        ]
        """
        let data = try XCTUnwrap(legacyJSON.data(using: .utf8))
        let decoded = try JSONDecoder().decode([ProjectGroup].self, from: data)
        XCTAssertEqual(decoded.count, 1)
        XCTAssertEqual(decoded[0].id, groupID)
        XCTAssertEqual(decoded[0].name, "Legacy")
        XCTAssertEqual(decoded[0].projectIDs, [p1, p2])
        XCTAssertEqual(decoded[0].startDelaySeconds, 0.5)
        XCTAssertTrue(decoded[0].connections.isEmpty)
        XCTAssertTrue(decoded[0].nodePositions.isEmpty)
    }

    func testGroupStoreGraphPersistenceAndCleanup() {
        let groupURL = tempDir.appendingPathComponent("groups-graph.json")
        let store = GroupStore(fileURL: groupURL)

        let p1 = UUID()
        let p2 = UUID()
        let p3 = UUID()
        let group = ProjectGroup(name: "Stack", projectIDs: [p1, p2, p3], startDelaySeconds: 1.0)
        store.add(group)

        store.updateNodePosition(groupID: group.id, projectID: p1, position: GroupNodePosition(x: 100, y: 120))
        store.updateNodePosition(groupID: group.id, projectID: p2, position: GroupNodePosition(x: 420, y: 120))
        XCTAssertTrue(store.addConnection(groupID: group.id, from: p1, to: p2))
        XCTAssertTrue(store.addConnection(groupID: group.id, from: p2, to: p3))

        let reloaded = GroupStore(fileURL: groupURL)
        XCTAssertEqual(reloaded.groups.first?.connections.count, 2)
        XCTAssertEqual(reloaded.groups.first?.position(for: p1), GroupNodePosition(x: 100, y: 120))
        XCTAssertEqual(reloaded.groups.first?.position(for: p2), GroupNodePosition(x: 420, y: 120))

        reloaded.removeProjectReferences(projectID: p2)
        let afterCleanup = GroupStore(fileURL: groupURL)
        XCTAssertEqual(afterCleanup.groups.first?.projectIDs, [p1, p3])
        XCTAssertEqual(afterCleanup.groups.first?.connections, [])
        XCTAssertNil(afterCleanup.groups.first?.position(for: p2))
        XCTAssertEqual(afterCleanup.groups.first?.position(for: p1), GroupNodePosition(x: 100, y: 120))
    }

    func testGroupCycleDetectionAndConnectionValidation() {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let outsider = UUID()

        var group = ProjectGroup(name: "DAG", projectIDs: [a, b, c])

        // Self-loop rejected
        XCTAssertFalse(group.canAddConnection(from: a, to: a))
        // Non-member rejected
        XCTAssertFalse(group.canAddConnection(from: a, to: outsider))

        // Add A -> B and B -> C
        XCTAssertTrue(group.canAddConnection(from: a, to: b))
        group.connections.append(GroupConnection(fromProjectID: a, toProjectID: b))
        XCTAssertTrue(group.canAddConnection(from: b, to: c))
        group.connections.append(GroupConnection(fromProjectID: b, toProjectID: c))

        // Duplicate A -> B rejected
        XCTAssertFalse(group.canAddConnection(from: a, to: b))
        // Direct reverse B -> A rejected
        XCTAssertFalse(group.canAddConnection(from: b, to: a))
        // Transitive cycle C -> A rejected
        XCTAssertFalse(group.canAddConnection(from: c, to: a))
        // Diamond shortcut A -> C allowed (still a DAG)
        XCTAssertTrue(group.canAddConnection(from: a, to: c))
    }

    func testGroupExecutionLevels() {
        let a = UUID()
        let b = UUID()
        let c = UUID()
        let d = UUID()

        // 1. No connections -> sequential fallback
        let sequential = ProjectGroup(name: "Seq", projectIDs: [a, b, c])
        XCTAssertEqual(sequential.executionLevels(), [[a], [b], [c]])

        // 2. Diamond DAG: A -> B, A -> C, B -> D, C -> D
        let diamond = ProjectGroup(
            name: "Diamond",
            projectIDs: [a, b, c, d],
            connections: [
                GroupConnection(fromProjectID: a, toProjectID: b),
                GroupConnection(fromProjectID: a, toProjectID: c),
                GroupConnection(fromProjectID: b, toProjectID: d),
                GroupConnection(fromProjectID: c, toProjectID: d)
            ]
        )
        XCTAssertEqual(diamond.executionLevels(), [[a], [b, c], [d]])

        // 3. Longest path: A -> B, B -> C, A -> C
        let longestPath = ProjectGroup(
            name: "Longest",
            projectIDs: [a, b, c],
            connections: [
                GroupConnection(fromProjectID: a, toProjectID: b),
                GroupConnection(fromProjectID: b, toProjectID: c),
                GroupConnection(fromProjectID: a, toProjectID: c)
            ]
        )
        XCTAssertEqual(longestPath.executionLevels(), [[a], [b], [c]])

        // 4. Corrupted manual JSON with cycle -> safe sequential fallback
        let cyclic = ProjectGroup(
            name: "Cyclic",
            projectIDs: [a, b],
            connections: [
                GroupConnection(fromProjectID: a, toProjectID: b),
                GroupConnection(fromProjectID: b, toProjectID: a)
            ]
        )
        XCTAssertEqual(cyclic.executionLevels(), [[a], [b]])
    }

    func testGroupAutoLayoutPositions() {
        let a = UUID()
        let b = UUID()
        let c = UUID()

        let unconnected = ProjectGroup(name: "Grid", projectIDs: [a, b, c])
        let gridPositions = unconnected.autoLayoutPositions()
        XCTAssertEqual(gridPositions.count, 3)
        XCTAssertEqual(Set(gridPositions.values).count, 3)

        let dag = ProjectGroup(
            name: "DAG",
            projectIDs: [a, b, c],
            connections: [
                GroupConnection(fromProjectID: a, toProjectID: b),
                GroupConnection(fromProjectID: a, toProjectID: c)
            ]
        )
        let dagPositions = dag.autoLayoutPositions()
        XCTAssertEqual(dagPositions.count, 3)
        XCTAssertEqual(Set(dagPositions.values).count, 3)
        let posA = try? XCTUnwrap(dagPositions[a.uuidString])
        let posB = try? XCTUnwrap(dagPositions[b.uuidString])
        let posC = try? XCTUnwrap(dagPositions[c.uuidString])
        XCTAssertNotNil(posA)
        XCTAssertNotNil(posB)
        XCTAssertNotNil(posC)
        if let posA, let posB, let posC {
            XCTAssertLessThan(posA.x, posB.x)
            XCTAssertEqual(posB.x, posC.x)
            XCTAssertLessThan(posB.y, posC.y)
        }
    }

    func testStartGroupWaitsForUpstreamRunningWhenConnectedWithoutDelay() throws {
        let dir1 = try makeSubdir("chain-p1")
        let dir2 = try makeSubdir("chain-p2")

        let p1 = Project(name: "API", path: dir1.path, command: "sleep 3")
        let p2 = Project(name: "Web", path: dir2.path, command: "sleep 3")
        let group = ProjectGroup(
            name: "Chain",
            projectIDs: [p1.id, p2.id],
            startDelaySeconds: 0.0,
            connections: [GroupConnection(fromProjectID: p1.id, toProjectID: p2.id)]
        )

        let manager = ProcessManager()
        let s1 = manager.session(for: p1)
        let s2 = manager.session(for: p2)

        manager.startGroup(group, projects: [p1, p2])

        // Immediately after startGroup, p1 should be starting/active while p2 is still stopped waiting for p1.
        let p1StartingExp = expectation(description: "p1 starts first")
        let p2RunningExp = expectation(description: "p2 starts after p1 is running")

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            if s1.state.isActive && s2.state == .stopped {
                p1StartingExp.fulfill()
            }
        }

        // After p1 becomes running (~1s without port), p2 should start and also become running.
        let pollTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { timer in
            if s1.state == .running && s2.state == .running {
                timer.invalidate()
                p2RunningExp.fulfill()
            }
        }

        wait(for: [p1StartingExp, p2RunningExp], timeout: 6.0)
        pollTimer.invalidate()
        manager.stopAllSync()
    }

    func testStartGroupCancelsDownstreamWhenUpstreamCrashes() throws {
        let missingPath = tempDir.appendingPathComponent("does-not-exist").path
        let dir2 = try makeSubdir("chain-downstream")

        let p1 = Project(name: "BrokenAPI", path: missingPath, command: "sleep 2")
        let p2 = Project(name: "Web", path: dir2.path, command: "sleep 2")
        let group = ProjectGroup(
            name: "BrokenChain",
            projectIDs: [p1.id, p2.id],
            startDelaySeconds: 0.0,
            connections: [GroupConnection(fromProjectID: p1.id, toProjectID: p2.id)]
        )

        let manager = ProcessManager()
        let s1 = manager.session(for: p1)
        let s2 = manager.session(for: p2)

        manager.startGroup(group, projects: [p1, p2])

        let exp = expectation(description: "p1 crashes and p2 remains stopped")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            if case .crashed = s1.state, s2.state == .stopped {
                exp.fulfill()
            }
        }

        wait(for: [exp], timeout: 3.0)
        manager.stopAllSync()
    }

    func testGroupCustomIconPersistenceMutationsAndLegacyDecoding() throws {
        let groupURL = tempDir.appendingPathComponent("groups-icons.json")
        let store = GroupStore(fileURL: groupURL)

        let p1 = UUID()
        let p2 = UUID()
        var group = ProjectGroup(
            name: "Core Stack",
            projectIDs: [p1, p2],
            startDelaySeconds: 0.5,
            customIcon: CustomIcon.sfSymbol("bolt.fill", color: .orange)
        )
        store.add(group)

        // Graph mutations must preserve customIcon
        store.updateNodePosition(groupID: group.id, projectID: p1, position: GroupNodePosition(x: 80, y: 100))
        XCTAssertTrue(store.addConnection(groupID: group.id, from: p1, to: p2))

        let afterSymbol = GroupStore(fileURL: groupURL)
        XCTAssertEqual(afterSymbol.groups.first?.customIcon, CustomIcon(kind: .sfSymbol, value: "bolt.fill", color: .orange))

        // Switch to Emoji
        group = afterSymbol.groups[0]
        group.customIcon = CustomIcon.emoji("🚀")
        afterSymbol.update(group)
        let afterEmoji = GroupStore(fileURL: groupURL)
        XCTAssertEqual(afterEmoji.groups.first?.customIcon, CustomIcon(kind: .emoji, value: "🚀", color: nil))

        // Reset to default
        group.customIcon = nil
        afterEmoji.update(group)
        let afterReset = GroupStore(fileURL: groupURL)
        XCTAssertNil(afterReset.groups.first?.customIcon)

        // Legacy groups.json without customIcon decodes cleanly
        let legacyJSON = """
        [
          {
            "name": "Legacy Group",
            "projectIDs": ["\(p1.uuidString)"]
          }
        ]
        """
        let decoded = try JSONDecoder().decode([ProjectGroup].self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.count, 1)
        XCTAssertNil(decoded[0].customIcon)
    }
}
