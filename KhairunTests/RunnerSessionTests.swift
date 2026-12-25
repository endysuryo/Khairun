import Darwin
import XCTest
@testable import Khairun

final class RunnerSessionTests: XCTestCase {
    private func findFreePort() -> Int {
        for _ in 0..<30 {
            let candidate = Int.random(in: 42000...58000)
            if !PortChecker.isPortListening(candidate) {
                return candidate
            }
        }
        return 49152
    }

    private func waitUntil(
        timeout: TimeInterval = 15.0,
        condition: @escaping () -> Bool
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return condition()
    }

    func testStartAndStopHTTPServerFreesPortAndProcessGroup() {
        let port = findFreePort()
        let project = Project(
            name: "Python Server",
            path: "/tmp",
            command: "python3 -m http.server {PORT}",
            port: port
        )
        let session = RunnerSession(project: project)
        addTeardownBlock {
            session.stopSync(timeout: 1.0)
        }

        XCTAssertEqual(session.resolvedCommand(), "python3 -m http.server \(port)")
        XCTAssertTrue(session.buildEnvironment().contains("PORT=\(port)"))

        session.start()

        let becameRunning = waitUntil(timeout: 15.0) {
            session.state == .running
        }
        XCTAssertTrue(becameRunning, "Session harus mencapai status running. Logs: \(session.logs)")
        XCTAssertTrue(PortChecker.isPortListening(port))
        let spawnedPid = session.pid
        XCTAssertNotNil(spawnedPid)

        let stopExp = expectation(description: "stop selesai")
        session.stop {
            stopExp.fulfill()
        }
        wait(for: [stopExp], timeout: 10.0)

        let stopped = waitUntil(timeout: 5.0) {
            session.state == .stopped && !PortChecker.isPortListening(port)
        }
        XCTAssertTrue(stopped, "Port harus bebas dan state harus stopped")
        if let spawnedPid {
            XCTAssertNotEqual(Darwin.kill(spawnedPid, 0), 0)
        }
    }

    func testRestartStopsAndStartsProcess() {
        let port = findFreePort()
        let project = Project(
            name: "Restart Server",
            path: "/tmp",
            command: "python3 -m http.server {PORT}",
            port: port
        )
        let session = RunnerSession(project: project)
        addTeardownBlock {
            session.stopSync(timeout: 1.0)
        }

        session.start()
        XCTAssertTrue(waitUntil(timeout: 15.0) { session.state == .running })
        let firstPid = session.pid

        session.restart()
        let restarted = waitUntil(timeout: 15.0) {
            session.state == .running && session.pid != nil && session.pid != firstPid
        }
        XCTAssertTrue(restarted)

        session.stopSync(timeout: 2.0)
    }

    func testInvalidCommandCrashesAndLogsError() {
        let project = Project(
            name: "Bad Cmd",
            path: "/tmp",
            command: "khairun_nonexistent_cmd_999"
        )
        let session = RunnerSession(project: project)
        session.start()

        let crashed = waitUntil(timeout: 10.0) {
            if case .crashed(let code) = session.state {
                return code != 0
            }
            return false
        }
        XCTAssertTrue(crashed, "Command tidak valid harus crash. State: \(session.state), logs: \(session.logs)")
        XCTAssertFalse(session.logs.isEmpty)
    }

    func testLoginShellResolvesNodeYarnGo() {
        let project = Project(
            name: "Which Tools",
            path: "/tmp",
            command: "which node && which yarn && which go"
        )
        let session = RunnerSession(project: project)
        session.start()
        XCTAssertNotNil(session.pid)

        let finished = waitUntil(timeout: 10.0) {
            session.pid == nil
        }
        XCTAssertTrue(finished)
        XCTAssertEqual(session.state, .stopped, "which node/yarn/go gagal. Logs: \(session.logs)")
        let combined = session.logs.joined(separator: "\n")
        XCTAssertTrue(combined.contains("node"))
        XCTAssertTrue(combined.contains("yarn"))
        XCTAssertTrue(combined.contains("go"))
    }

    func testANSIStrippingAndRingBufferCap() {
        let raw = "\u{001B}[32mServer ready\u{001B}[0m on \u{001B}[1m:3000\u{001B}[0m"
        XCTAssertEqual(RunnerSession.stripANSI(from: raw), "Server ready on :3000")

        let project = Project(
            name: "Spam Logs",
            path: "/tmp",
            command: "python3 -c 'for i in range(11000): print(f\"line-{i}\")'"
        )
        let session = RunnerSession(project: project)
        session.start()
        XCTAssertNotNil(session.pid)

        let done = waitUntil(timeout: 15.0) {
            session.pid == nil
        }
        XCTAssertTrue(done)
        XCTAssertEqual(session.state, .stopped)
        XCTAssertEqual(session.logs.count, RunnerSession.maxLogLines)
        XCTAssertTrue(session.logs.last?.contains("line-10999") == true)
    }

    func testStopAllSyncTerminatesMultipleSessionsWithoutOrphans() {
        let port1 = findFreePort()
        var port2 = findFreePort()
        if port2 == port1 { port2 += 1 }

        let p1 = Project(name: "S1", path: "/tmp", command: "python3 -m http.server {PORT}", port: port1)
        let p2 = Project(name: "S2", path: "/tmp", command: "python3 -m http.server {PORT}", port: port2)

        let manager = ProcessManager.shared
        let s1 = manager.session(for: p1)
        let s2 = manager.session(for: p2)

        addTeardownBlock {
            manager.removeSession(for: p1.id)
            manager.removeSession(for: p2.id)
        }

        s1.start()
        s2.start()

        let bothRunning = waitUntil(timeout: 15.0) {
            s1.state == .running && s2.state == .running
        }
        XCTAssertTrue(bothRunning)

        let pid1 = s1.pid
        let pid2 = s2.pid

        manager.stopAllSync()

        let bothPortsFree = waitUntil(timeout: 5.0) {
            !PortChecker.isPortListening(port1) && !PortChecker.isPortListening(port2)
        }
        XCTAssertTrue(bothPortsFree)
        if let pid1 { XCTAssertNotEqual(Darwin.kill(pid1, 0), 0) }
        if let pid2 { XCTAssertNotEqual(Darwin.kill(pid2, 0), 0) }
    }

    func testInteractivePTYReceivesRawKeystrokes() {
        let script = "import sys, termios, tty; " +
            "fd = sys.stdin.fileno(); " +
            "print(f'ISATTY={sys.stdin.isatty()}', flush=True); " +
            "old = termios.tcgetattr(fd); " +
            "tty.setraw(fd); " +
            "ch = sys.stdin.read(1); " +
            "termios.tcsetattr(fd, termios.TCSADRAIN, old); " +
            "print(f'GOT={ch}', flush=True)"

        let project = Project(
            name: "Interactive PTY",
            path: "/tmp",
            command: "python3 -c \"\(script)\""
        )
        let session = RunnerSession(project: project)
        addTeardownBlock {
            session.stopSync(timeout: 1.0)
        }

        session.start()

        let sawTTY = waitUntil(timeout: 10.0) {
            session.logs.contains { $0.contains("ISATTY=True") }
        }
        XCTAssertTrue(sawTTY, "Expected ISATTY=True in logs: \(session.logs)")

        session.sendInput("a")

        let gotKey = waitUntil(timeout: 10.0) {
            session.logs.contains { $0.contains("GOT=a") } && session.state == .stopped
        }
        XCTAssertTrue(gotKey, "Expected GOT=a and clean exit. State: \(session.state), Logs: \(session.logs)")
    }
}
