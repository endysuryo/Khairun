import XCTest
@testable import Khairun

final class RunConfigurationTests: XCTestCase {
    private var tempDir: URL!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KhairunConfigTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    private func waitUntil(timeout: TimeInterval = 15.0, condition: @escaping () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return condition()
    }

    func testNodeScriptCommandGenerationAndEnvInjection() {
        let project = Project(
            name: "Survey Renderer Dev",
            path: tempDir.path,
            command: "",
            port: 5174,
            env: ["APP_MODE": "dev"],
            runnerType: .nodeScript,
            packageManager: "/Users/test/.nvm/versions/node/v24.4.1/bin/yarn",
            scriptCommand: "run",
            scriptName: "dev",
            arguments: "--port {PORT}",
            nodeRuntimePath: "/Users/test/.nvm/versions/node/v24.4.1/bin/node",
            nodeOptions: "--max-old-space-size=4096",
            browserURL: "http://localhost:{PORT}/app",
            openBrowserOnReady: true
        )

        let session = RunnerSession(project: project)
        XCTAssertEqual(
            session.resolvedCommand(),
            "/Users/test/.nvm/versions/node/v24.4.1/bin/yarn run dev --port 5174"
        )
        XCTAssertEqual(project.resolvedBrowserURL?.absoluteString, "http://localhost:5174/app")

        let env = session.buildEnvironment()
        XCTAssertTrue(env.contains("PORT=5174"))
        XCTAssertTrue(env.contains("APP_MODE=dev"))
        XCTAssertTrue(env.contains { $0.hasPrefix("NODE_OPTIONS=") && $0.contains("--max-old-space-size=4096") })
        XCTAssertTrue(env.contains { $0.hasPrefix("PATH=/Users/test/.nvm/versions/node/v24.4.1/bin:") })
    }

    func testRuntimeInspectorParsesScriptsAndPortArguments() throws {
        let pkgJSON = """
        {
          "scripts": {
            "dev": "vite",
            "build": "vite build",
            "lint": "eslint ."
          }
        }
        """
        try pkgJSON.write(to: tempDir.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)

        let scripts = RuntimeInspector.readPackageScripts(at: tempDir.path)
        XCTAssertEqual(scripts.map(\.name), ["build", "dev", "lint"])

        XCTAssertEqual(RuntimeInspector.extractPort(from: "--port 5174"), 5174)
        XCTAssertEqual(RuntimeInspector.extractPort(from: "--host 0.0.0.0 --port=3001"), 3001)
        XCTAssertEqual(RuntimeInspector.extractPort(from: "-p 8080"), 8080)
        XCTAssertNil(RuntimeInspector.extractPort(from: "--watch"))
    }

    func testBeforeLaunchTasksRunInOrderBeforeMainCommand() {
        let markerFile = tempDir.appendingPathComponent("order.txt")
        let project = Project(
            name: "Before Launch OK",
            path: tempDir.path,
            command: "echo main >> order.txt",
            beforeLaunchTasks: [
                BeforeLaunchTask(title: "Step 1", command: "echo step1 >> order.txt"),
                BeforeLaunchTask(title: "Disabled", command: "echo skipped >> order.txt", isEnabled: false),
                BeforeLaunchTask(title: "Step 2", command: "echo step2 >> order.txt")
            ]
        )

        let session = RunnerSession(project: project)
        session.start()

        let finished = waitUntil(timeout: 15.0) {
            session.state == .stopped && FileManager.default.fileExists(atPath: markerFile.path)
        }
        XCTAssertTrue(finished, "State: \(session.state), logs: \(session.logs)")

        let content = (try? String(contentsOf: markerFile, encoding: .utf8)) ?? ""
        let lines = content.split(whereSeparator: \.isNewline).map(String.init)
        XCTAssertEqual(lines, ["step1", "step2", "main"])
    }

    func testFailingBeforeLaunchTaskAbortsMainCommand() {
        let markerFile = tempDir.appendingPathComponent("should_not_exist.txt")
        let project = Project(
            name: "Before Launch Fail",
            path: tempDir.path,
            command: "echo main > should_not_exist.txt",
            beforeLaunchTasks: [
                BeforeLaunchTask(title: "Failing Step", command: "exit 42")
            ]
        )

        let session = RunnerSession(project: project)
        session.start()

        let crashed = waitUntil(timeout: 15.0) {
            session.state == .crashed(42)
        }
        XCTAssertTrue(crashed, "State: \(session.state), logs: \(session.logs)")
        XCTAssertFalse(FileManager.default.fileExists(atPath: markerFile.path))
    }
}
