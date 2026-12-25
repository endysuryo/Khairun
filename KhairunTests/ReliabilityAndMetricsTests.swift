import XCTest
@testable import Khairun

final class ReliabilityAndMetricsTests: XCTestCase {
    func testAutoRestartBackoffCalculation() {
        let policy = AutoRestartPolicy(isEnabled: true, maxRetries: 5, baseDelaySeconds: 2.0)
        XCTAssertEqual(policy.delay(forAttempt: 1), 2.0, accuracy: 0.001)
        XCTAssertEqual(policy.delay(forAttempt: 2), 4.0, accuracy: 0.001)
        XCTAssertEqual(policy.delay(forAttempt: 3), 8.0, accuracy: 0.001)
        XCTAssertEqual(policy.delay(forAttempt: 4), 16.0, accuracy: 0.001)
        XCTAssertEqual(policy.delay(forAttempt: 5), 30.0, accuracy: 0.001) // capped at 30s
    }

    func testReadinessProbeHTTPURLResolution() {
        let relative = ReadinessProbe(kind: .http, httpPathOrURL: "/health")
        XCTAssertEqual(relative.resolvedHTTPURL(activePort: 8080)?.absoluteString, "http://localhost:8080/health")
        XCTAssertNil(relative.resolvedHTTPURL(activePort: nil))

        let template = ReadinessProbe(kind: .http, httpPathOrURL: "http://127.0.0.1:{PORT}/api/ready")
        XCTAssertEqual(template.resolvedHTTPURL(activePort: 3005)?.absoluteString, "http://127.0.0.1:3005/api/ready")
    }

    func testProjectConfigRoundTripPreservesAutoRestartAndHealthcheck() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Khairun-ReliabilityConfig-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let project = Project(
            name: "API",
            path: tempDir.path,
            command: "go run .",
            port: 8080,
            autoRestart: AutoRestartPolicy(isEnabled: true, maxRetries: 4, baseDelaySeconds: 1.5),
            readinessProbe: ReadinessProbe(kind: .http, httpPathOrURL: "/healthz", expectedStatusMin: 200, expectedStatusMax: 299)
        )

        let conversion = ProjectConfigEntry.from(project: project, configRootURL: tempDir, includeEnv: false)
        let configURL = tempDir.appendingPathComponent("khairun.json")
        try ProjectConfigService.upsert(entry: conversion.entry, previousName: nil, into: configURL)

        let loaded = try ProjectConfigService.load(from: configURL)
        XCTAssertEqual(loaded.schemaVersion, 1)
        let restored = loaded.configurations[0].toProject(configFileURL: configURL)
        XCTAssertEqual(restored.autoRestart.isEnabled, true)
        XCTAssertEqual(restored.autoRestart.maxRetries, 4)
        XCTAssertEqual(restored.readinessProbe.kind, .http)
        XCTAssertEqual(restored.readinessProbe.httpPathOrURL, "/healthz")
        XCTAssertEqual(restored.readinessProbe.expectedStatusMax, 299)
    }

    func testLogRegexReadinessProbeMarksSessionRunningOnMatch() {
        let project = Project(
            name: "Worker Regex",
            path: "/tmp",
            command: "echo 'booting...'; sleep 0.4; echo 'WORKER_READY_OK'; sleep 10",
            readinessProbe: ReadinessProbe(kind: .logRegex, logPattern: "WORKER_READY_OK")
        )
        let session = RunnerSession(project: project)
        addTeardownBlock {
            session.stopSync(timeout: 1.0)
        }

        session.start()

        let becameRunning = waitUntil(timeout: 10.0) {
            session.state == .running
        }
        XCTAssertTrue(becameRunning, "Expected log regex readiness to transition to .running. State: \(session.state), logs: \(session.logs)")

        session.stopSync(timeout: 2.0)
    }

    func testHTTPReadinessProbeMarksSessionRunningWhenServerResponds200() {
        let port = findFreePort()
        let project = Project(
            name: "HTTP Health Server",
            path: "/tmp",
            command: "python3 -u -m http.server {PORT}",
            port: port,
            readinessProbe: ReadinessProbe(kind: .http, httpPathOrURL: "/", expectedStatusMin: 200, expectedStatusMax: 299)
        )
        let session = RunnerSession(project: project)
        addTeardownBlock {
            session.stopSync(timeout: 1.0)
        }

        session.start()

        let becameRunning = waitUntil(timeout: 15.0) {
            session.state == .running
        }
        XCTAssertTrue(becameRunning, "Expected HTTP probe to transition to .running. State: \(session.state), logs: \(session.logs)")

        session.stopSync(timeout: 2.0)
    }

    func testAutoRestartRetriesOnCrashAndExhaustsToCrashed() {
        let project = Project(
            name: "Flaky Crash",
            path: "/tmp",
            command: "exit 2",
            autoRestart: AutoRestartPolicy(isEnabled: true, maxRetries: 1, baseDelaySeconds: 0.5)
        )
        let session = RunnerSession(project: project)
        addTeardownBlock {
            session.stopSync(timeout: 1.0)
        }

        var sawRestarting = false
        session.start()

        let finished = waitUntil(timeout: 15.0) {
            if case .restarting(let attempt, let maxAttempts, _) = session.state {
                if attempt == 1 && maxAttempts == 1 {
                    sawRestarting = true
                }
            }
            if case .crashed(let code) = session.state {
                return code == 2 && sawRestarting
            }
            return false
        }

        XCTAssertTrue(finished, "Expected .restarting(1/1) followed by .crashed(2). State: \(session.state), sawRestarting: \(sawRestarting)")
    }

    func testProcessMetricsSamplerReadsLiveProcessGroupMemory() {
        let project = Project(
            name: "Metrics Target",
            path: "/tmp",
            command: "python3 -c 'import time; buf = bytearray(8 * 1024 * 1024); time.sleep(10)'"
        )
        let session = RunnerSession(project: project)
        addTeardownBlock {
            session.stopSync(timeout: 1.0)
        }

        session.start()
        let hasPid = waitUntil(timeout: 10.0) {
            session.state == .running && session.pid != nil
        }
        XCTAssertTrue(hasPid)

        let sampler = ProcessMetricsSampler()
        if let pgid = session.pid {
            let metrics = sampler.sample(pgid: pgid)
            XCTAssertGreaterThan(metrics.processCount, 0)
            XCTAssertGreaterThan(metrics.memoryBytes, 0)
        }

        session.stopSync(timeout: 2.0)
    }

    private func findFreePort() -> Int {
        for _ in 0..<30 {
            let candidate = Int.random(in: 42000...58000)
            if !PortChecker.isPortListening(candidate) {
                return candidate
            }
        }
        return 49180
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
