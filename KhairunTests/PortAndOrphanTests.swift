import Darwin
import XCTest
@testable import Khairun

final class PortAndOrphanTests: XCTestCase {
    private var tempDir: URL!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KhairunPortOrphanTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    private func findFreePort() -> Int {
        for _ in 0..<30 {
            let candidate = Int.random(in: 42000...58000)
            if !PortChecker.isPortListening(candidate) {
                return candidate
            }
        }
        return 49153
    }

    private func waitUntil(timeout: TimeInterval = 15.0, condition: @escaping () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return condition()
    }

    func testPortConflictPreventsStartAndDetectsOwner() {
        let port = findFreePort()
        let p1 = Project(name: "Server 1", path: "/tmp", command: "python3 -m http.server {PORT}", port: port)
        let p2 = Project(name: "Server 2", path: "/tmp", command: "python3 -m http.server {PORT}", port: port)

        let manager = ProcessManager.shared
        let s1 = manager.session(for: p1)
        let s2 = manager.session(for: p2)

        addTeardownBlock {
            manager.removeSession(for: p1.id)
            manager.removeSession(for: p2.id)
        }

        s1.start()
        XCTAssertTrue(waitUntil { s1.state == .running })

        s2.start()
        let detected = waitUntil(timeout: 5.0) { s2.portConflict != nil }
        XCTAssertTrue(detected, "Harus mendeteksi bentrok port sebelum start")
        XCTAssertNil(s2.pid, "Proses kedua tidak boleh jalan saat port bentrok")
        XCTAssertEqual(s2.portConflict?.port, port)
        XCTAssertTrue(s2.portConflict?.isOwnedByKhairun == true)
        XCTAssertFalse(s2.portConflict?.processName.isEmpty ?? true)
    }

    func testGroupPortConflictsReportedDirectlyForGroup() {
        let port = findFreePort()
        let p1 = Project(name: "Existing Service", path: "/tmp", command: "python3 -m http.server {PORT}", port: port)
        let p2 = Project(name: "Group Service", path: "/tmp", command: "python3 -m http.server {PORT}", port: port)
        let group = ProjectGroup(name: "Test Stack", projectIDs: [p2.id], startDelaySeconds: 0.0)

        let manager = ProcessManager()
        let s1 = manager.session(for: p1)
        _ = manager.session(for: p2)

        addTeardownBlock {
            manager.removeSession(for: p1.id)
            manager.removeSession(for: p2.id)
        }

        s1.start()
        XCTAssertTrue(waitUntil { s1.state == .running })

        manager.startGroup(group, projects: [p1, p2])
        let conflictDetected = waitUntil(timeout: 5.0) {
            !manager.groupPortConflicts(for: group, projects: [p1, p2]).isEmpty
        }
        XCTAssertTrue(conflictDetected, "Expected groupPortConflicts to report occupied port \(port)")
        let conflicts = manager.groupPortConflicts(for: group, projects: [p1, p2])
        XCTAssertEqual(conflicts.count, 1)
        XCTAssertEqual(conflicts.first?.project.id, p2.id)
        XCTAssertEqual(conflicts.first?.conflict.port, port)
        XCTAssertTrue(conflicts.first?.conflict.isOwnedByKhairun == true)
    }

    func testPIDRegistryDetectsAliveOrphansAndCleansDeadOnes() {
        let registryURL = tempDir.appendingPathComponent("running_pids.json")
        let registry = PIDRegistry(fileURL: registryURL)

        let port = findFreePort()
        let project = Project(name: "Orphan Candidate", path: "/tmp", command: "python3 -m http.server {PORT}", port: port)
        let session = RunnerSession(project: project)
        addTeardownBlock {
            session.stopSync(timeout: 1.0)
        }

        session.start()
        XCTAssertTrue(waitUntil { session.state == .running })
        guard let livePid = session.pid else {
            XCTFail("PID tidak tersedia")
            return
        }

        registry.register(project: project, pid: livePid)
        let deadProject = Project(name: "Dead Candidate", path: "/tmp", command: "echo dead")
        registry.register(project: deadProject, pid: 999999)

        let alive = registry.loadAliveProcesses()
        XCTAssertEqual(alive.count, 1)
        XCTAssertEqual(alive.first?.pid, livePid)
        XCTAssertEqual(alive.first?.projectID, project.id)

        PIDRegistry.terminateProcessGroup(pid: livePid)
        XCTAssertTrue(waitUntil(timeout: 5.0) { !PIDRegistry.isAlive(pid: livePid) })

        let afterKill = registry.loadAliveProcesses()
        XCTAssertTrue(afterKill.isEmpty)
    }
}
