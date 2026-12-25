import XCTest
@testable import Khairun

final class LogAndPortDetectionTests: XCTestCase {
    func testANSILogParserStandardBright256AndTrueColor() {
        let raw = "\u{001B}[1;32mREADY\u{001B}[0m \u{001B}[38;5;208mOrange\u{001B}[39m \u{001B}[38;2;10;20;30;4mRGB\u{001B}[0m"
        let parsed = ANSILogParser.parseLine(raw)

        XCTAssertEqual(parsed.plainText, "READY Orange RGB")
        XCTAssertEqual(parsed.segments.count, 5)

        XCTAssertEqual(parsed.segments[0].text, "READY")
        XCTAssertEqual(parsed.segments[0].style.foreground, .standard(2))
        XCTAssertTrue(parsed.segments[0].style.isBold)

        XCTAssertEqual(parsed.segments[2].text, "Orange")
        XCTAssertEqual(parsed.segments[2].style.foreground, .indexed(208))

        XCTAssertEqual(parsed.segments[4].text, "RGB")
        XCTAssertEqual(parsed.segments[4].style.foreground, .rgb(10, 20, 30))
        XCTAssertTrue(parsed.segments[4].style.isUnderline)
    }

    func testANSILogParserCarriesStyleAcrossLinesAndStripsOSC() {
        var style = ANSIStyle.default
        let line1 = "\u{001B}]0;Window Title\u{0007}\u{001B}[31mError: failed"
        let parsed1 = ANSILogParser.parseLine(line1, style: &style)
        XCTAssertEqual(parsed1.plainText, "Error: failed")
        XCTAssertEqual(parsed1.severity, .error)
        XCTAssertEqual(style.foreground, .standard(1))

        let line2 = "  at index.ts:10\u{001B}[0m"
        let parsed2 = ANSILogParser.parseLine(line2, style: &style)
        XCTAssertEqual(parsed2.plainText, "  at index.ts:10")
        XCTAssertEqual(parsed2.segments.first?.style.foreground, .standard(1))
        XCTAssertEqual(style, .default)
    }

    func testLogSeverityHeuristics() {
        XCTAssertEqual(ANSILogParser.parseLine("WARN: deprecated flag").severity, .warning)
        XCTAssertEqual(ANSILogParser.parseLine("TypeError: undefined is not a function").severity, .error)
        XCTAssertEqual(ANSILogParser.parseLine("Server started cleanly").severity, .normal)
    }

    func testPortCheckerExtractsCandidateLocalPorts() {
        XCTAssertEqual(
            PortChecker.extractCandidateLocalPorts(from: "  ➜  Local:   http://localhost:5174/"),
            [5174]
        )
        XCTAssertEqual(
            PortChecker.extractCandidateLocalPorts(from: "› Metro: app://expo-development-client/?url=http%3A%2F%2F192.168.1.102%3A8081"),
            [8081]
        )
        XCTAssertEqual(
            PortChecker.extractCandidateLocalPorts(from: "› Metro waiting on exp://192.168.1.102:8081"),
            [8081]
        )
        XCTAssertEqual(
            PortChecker.extractCandidateLocalPorts(from: "Serving HTTP on 0.0.0.0 port 8000 (http://0.0.0.0:8000/) ..."),
            [8000]
        )
        XCTAssertEqual(
            PortChecker.extractCandidateLocalPorts(from: "Listening on http://127.0.0.1:3001 and [::1]:3002"),
            [3001, 3002]
        )
        XCTAssertEqual(
            PortChecker.extractCandidateLocalPorts(from: "No port mentioned here"),
            []
        )
    }

    func testLogSearchMatcherSubstringAndRegex() {
        let sample = "Server ready on port 3000\nERROR: failed on port 3000"
        let sub = LogSearchMatcher.matchRanges(in: sample, query: "port 3000", isRegex: false)
        XCTAssertNil(sub.error)
        XCTAssertEqual(sub.ranges.count, 2)

        let reg = LogSearchMatcher.matchRanges(in: sample, query: "port \\d{4}", isRegex: true)
        XCTAssertNil(reg.error)
        XCTAssertEqual(reg.ranges.count, 2)

        let invalid = LogSearchMatcher.matchRanges(in: sample, query: "[unclosed", isRegex: true)
        XCTAssertNotNil(invalid.error)
        XCTAssertTrue(invalid.ranges.isEmpty)
    }

    func testRuntimeDetectedPortFromPythonHTTPServerWithoutConfiguredPort() {
        let freePort = findFreePort()
        let project = Project(
            name: "No-Port Python Server",
            path: "/tmp",
            command: "python3 -u -m http.server \(freePort)",
            port: nil
        )
        let session = RunnerSession(project: project)
        addTeardownBlock {
            session.stopSync(timeout: 1.0)
        }

        session.start()

        let detected = waitUntil(timeout: 15.0) {
            session.detectedPort == freePort && session.state == .running
        }
        XCTAssertTrue(detected, "Expected detectedPort \(freePort), got \(String(describing: session.detectedPort)), logs: \(session.logs)")
        XCTAssertEqual(session.effectiveActivePort, freePort)
        XCTAssertEqual(session.effectiveBrowserURL?.absoluteString, "http://localhost:\(freePort)")
        // Ensure saved project.port remains untouched (ephemeral only)
        XCTAssertNil(session.project.port)

        session.stopSync(timeout: 2.0)
    }

    func testViteClearScreenExcessiveBlankLinesCollapsed() {
        let project = Project(
            name: "Vite Blank Lines",
            path: "/tmp",
            command: "python3 -u -c \"print('$ vite --port 5173'); print('\\n' * 35 + '\\x1b[1;1H\\x1b[0J'); print('  VITE v7.1.2  ready in 239 ms')\""
        )
        let session = RunnerSession(project: project)
        addTeardownBlock {
            session.stopSync(timeout: 1.0)
        }

        session.start()

        let finished = waitUntil(timeout: 10.0) {
            session.pid == nil && session.logs.contains { $0.contains("VITE v7.1.2  ready in 239 ms") }
        }
        XCTAssertTrue(finished, "Expected Vite ready line in logs: \(session.logs)")

        guard let startIdx = session.logs.firstIndex(where: { !$0.hasPrefix("[Khairun]") && $0.contains("$ vite --port 5173") }),
              let readyIdx = session.logs.firstIndex(where: { !$0.hasPrefix("[Khairun]") && $0.contains("VITE v7.1.2  ready in 239 ms") }),
              startIdx < readyIdx else {
            XCTFail("Missing or out-of-order expected lines in \(session.logs)")
            return
        }
        let between = session.logs[(startIdx + 1)..<readyIdx]
        XCTAssertLessThanOrEqual(between.count, 1, "Expected at most 1 blank line between command and ready banner, got \(between.count)")
    }

    func testExpoStyleDevClientLogTransitionsStuckConfiguredPortToRunning() {
        let freePort = findFreePort()
        var unusedConfiguredPort = findFreePort()
        if unusedConfiguredPort == freePort {
            unusedConfiguredPort = freePort == 58000 ? 57999 : freePort + 1
        }

        let pyScript = "import http.server, socketserver; " +
            "socketserver.TCPServer.allow_reuse_address = True; " +
            "print('› Metro: app://expo-development-client/?url=http%3A%2F%2F192.168.1.102%3A\(freePort)', flush=True); " +
            "socketserver.TCPServer(('127.0.0.1', \(freePort)), http.server.SimpleHTTPRequestHandler).serve_forever()"

        let project = Project(
            name: "Expo Metro Server",
            path: "/tmp",
            command: "python3 -u -c \"\(pyScript)\"",
            port: unusedConfiguredPort
        )
        let session = RunnerSession(project: project)
        addTeardownBlock {
            session.stopSync(timeout: 1.0)
        }

        session.start()

        let becameRunning = waitUntil(timeout: 15.0) {
            session.detectedPort == freePort && session.state == .running
        }
        XCTAssertTrue(becameRunning, "Expected Expo server to detect port \(freePort) and transition to running. State: \(session.state), detectedPort: \(String(describing: session.detectedPort)), logs: \(session.logs)")
        XCTAssertEqual(session.effectiveActivePort, freePort)

        session.stopSync(timeout: 2.0)
    }

    private func findFreePort() -> Int {
        for _ in 0..<30 {
            let candidate = Int.random(in: 42000...58000)
            if !PortChecker.isPortListening(candidate) {
                return candidate
            }
        }
        return 49160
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
