import XCTest
@testable import Khairun

private final class MockTailscaleCLIExecutor: TailscaleCLIExecuting {
    struct Invocation: Equatable {
        let binaryPath: String
        let arguments: [String]
    }

    var binaryPathToReturn: String? = "/usr/local/bin/tailscale"
    var invocations: [Invocation] = []
    var handler: ((String, [String]) throws -> TailscaleCLIResult)?

    private let lock = NSLock()

    func resolveBinaryPath(customPath: String) -> String? {
        binaryPathToReturn
    }

    func execute(binaryPath: String, arguments: [String], timeout: TimeInterval) throws -> TailscaleCLIResult {
        lock.lock()
        invocations.append(Invocation(binaryPath: binaryPath, arguments: arguments))
        let currentHandler = handler
        lock.unlock()

        if let currentHandler {
            return try currentHandler(binaryPath, arguments)
        }
        return TailscaleCLIResult(exitCode: 0, stdout: "{}", stderr: "")
    }
}

final class TailscaleServiceTests: XCTestCase {
    private let readyStatusJSON = """
    {
      "BackendState": "Running",
      "Self": {
        "DNSName": "MacBook-Pro.tail12345.ts.net."
      },
      "CurrentTailnet": {
        "Name": "example.com"
      }
    }
    """

    func testParseStatusJSONReadyAndStripsTrailingDot() {
        let data = Data(readyStatusJSON.utf8)
        let status = TailscaleService.parseStatusJSON(data, binaryPath: "/opt/homebrew/bin/tailscale")
        XCTAssertEqual(
            status,
            .ready(
                dnsName: "macbook-pro.tail12345.ts.net",
                tailnetName: "example.com",
                binaryPath: "/opt/homebrew/bin/tailscale"
            )
        )
    }

    func testParseStatusJSONNotRunningNeedsLoginAndMissingDNS() {
        let stoppedData = Data(#"{"BackendState":"Stopped"}"#.utf8)
        if case .notRunning = TailscaleService.parseStatusJSON(stoppedData, binaryPath: "/bin/ts") {
            // expected
        } else {
            XCTFail("Expected .notRunning for Stopped backend state")
        }

        let loginData = Data(#"{"BackendState":"NeedsLogin"}"#.utf8)
        if case .needsLogin = TailscaleService.parseStatusJSON(loginData, binaryPath: "/bin/ts") {
            // expected
        } else {
            XCTFail("Expected .needsLogin for NeedsLogin backend state")
        }

        let missingDNSData = Data(#"{"BackendState":"Running","Self":{"DNSName":""}}"#.utf8)
        XCTAssertEqual(
            TailscaleService.parseStatusJSON(missingDNSData, binaryPath: "/bin/ts"),
            .missingDNS
        )

        let invalidData = Data("not json".utf8)
        if case .notRunning = TailscaleService.parseStatusJSON(invalidData, binaryPath: "/bin/ts") {
            // expected
        } else {
            XCTFail("Expected .notRunning for invalid JSON")
        }
    }

    func testParseOccupiedFunnelPortsFromTCPWebAndAllowFunnelKeys() {
        let json = """
        {
          "TCP": {
            "443": { "HTTPS": true },
            "9999": { "HTTPS": true }
          },
          "Web": {
            "mac.tail123.ts.net:8443": {}
          },
          "AllowFunnel": {
            "mac.tail123.ts.net:10000": true
          }
        }
        """
        let occupied = TailscaleService.parseOccupiedFunnelPorts(Data(json.utf8))
        XCTAssertEqual(occupied, [.https443, .https8443, .https10000])
        XCTAssertTrue(TailscaleService.parseOccupiedFunnelPorts(Data("{}".utf8)).isEmpty)
        XCTAssertTrue(TailscaleService.parseOccupiedFunnelPorts(Data("invalid".utf8)).isEmpty)
    }

    func testAutoPortAllocationSkipsOccupiedPortsAndFailsWhenAllThreeFull() {
        let mock = MockTailscaleCLIExecutor()
        let service = TailscaleService(
            executor: mock,
            customCLIPathProvider: { "" },
            localTargetResolver: { "http://127.0.0.1:\($0)" }
        )

        // Case 1: 443 externally occupied -> allocates 8443
        mock.handler = { [readyStatusJSON] _, args in
            if args == ["status", "--json"] {
                return TailscaleCLIResult(exitCode: 0, stdout: readyStatusJSON, stderr: "")
            }
            if args == ["funnel", "status", "--json"] {
                return TailscaleCLIResult(exitCode: 0, stdout: #"{"TCP":{"443":{"HTTPS":true}}}"#, stderr: "")
            }
            return TailscaleCLIResult(exitCode: 0, stdout: "", stderr: "")
        }

        let projectA = Project(name: "API", path: "/tmp/api", command: "npm run dev", port: 3000)
        let expA = expectation(description: "expose A")
        var stateA: TailscaleExposureState?
        service.expose(project: projectA, localPort: 3000) { state in
            stateA = state
            expA.fulfill()
        }
        wait(for: [expA], timeout: 3.0)

        XCTAssertEqual(stateA?.activeExposure?.funnelPort, .https8443)
        XCTAssertEqual(
            stateA?.activeExposure?.publicURL.absoluteString,
            "https://macbook-pro.tail12345.ts.net:8443"
        )

        // Case 2: 443 occupied externally, 8443 tracked by projectA -> allocates 10000
        let projectB = Project(name: "Web", path: "/tmp/web", command: "npm run dev", port: 5173)
        let expB = expectation(description: "expose B")
        var stateB: TailscaleExposureState?
        service.expose(project: projectB, localPort: 5173) { state in
            stateB = state
            expB.fulfill()
        }
        wait(for: [expB], timeout: 3.0)

        XCTAssertEqual(stateB?.activeExposure?.funnelPort, .https10000)

        // Case 3: all 3 occupied -> returns error
        let projectC = Project(name: "Admin", path: "/tmp/admin", command: "npm run dev", port: 4000)
        let expC = expectation(description: "expose C")
        var stateC: TailscaleExposureState?
        service.expose(project: projectC, localPort: 4000) { state in
            stateC = state
            expC.fulfill()
        }
        wait(for: [expC], timeout: 3.0)

        if case .error(let msg, _) = stateC {
            XCTAssertTrue(msg.contains("443") && msg.contains("8443") && msg.contains("10000"))
        } else {
            XCTFail("Expected error when all 3 Funnel ports are occupied, got \(String(describing: stateC))")
        }
    }

    func testPreferredPortAllocationAndConflictError() {
        let mock = MockTailscaleCLIExecutor()
        let service = TailscaleService(
            executor: mock,
            customCLIPathProvider: { "" },
            localTargetResolver: { "http://127.0.0.1:\($0)" }
        )

        mock.handler = { [readyStatusJSON] _, args in
            if args == ["status", "--json"] {
                return TailscaleCLIResult(exitCode: 0, stdout: readyStatusJSON, stderr: "")
            }
            if args == ["funnel", "status", "--json"] {
                return TailscaleCLIResult(exitCode: 0, stdout: #"{"TCP":{"8443":{"HTTPS":true}}}"#, stderr: "")
            }
            return TailscaleCLIResult(exitCode: 0, stdout: "", stderr: "")
        }

        let conflictProject = Project(
            name: "API",
            path: "/tmp/api",
            command: "npm run dev",
            port: 3000,
            tailscale: TailscaleProjectConfig(autoExposeOnStart: false, preferredFunnelPort: .https8443)
        )
        let conflictExp = expectation(description: "preferred conflict")
        var conflictState: TailscaleExposureState?
        service.expose(project: conflictProject, localPort: 3000) { state in
            conflictState = state
            conflictExp.fulfill()
        }
        wait(for: [conflictExp], timeout: 3.0)

        if case .error(let msg, _) = conflictState {
            XCTAssertTrue(msg.contains("8443"))
        } else {
            XCTFail("Expected port conflict error, got \(String(describing: conflictState))")
        }

        let okProject = Project(
            name: "Web",
            path: "/tmp/web",
            command: "npm run dev",
            port: 3001,
            tailscale: TailscaleProjectConfig(autoExposeOnStart: true, preferredFunnelPort: .https10000)
        )
        let okExp = expectation(description: "preferred ok")
        var okState: TailscaleExposureState?
        service.expose(project: okProject, localPort: 3001) { state in
            okState = state
            okExp.fulfill()
        }
        wait(for: [okExp], timeout: 3.0)

        XCTAssertEqual(okState?.activeExposure?.funnelPort, .https10000)
        XCTAssertEqual(
            okState?.activeExposure?.publicURL.absoluteString,
            "https://macbook-pro.tail12345.ts.net:10000"
        )
    }

    func testExposeAndUnexposeInvokeExpectedCLIArgumentsAndBuildPublicURL() {
        let mock = MockTailscaleCLIExecutor()
        let service = TailscaleService(
            executor: mock,
            customCLIPathProvider: { "" },
            localTargetResolver: { "http://127.0.0.1:\($0)" }
        )

        mock.handler = { [readyStatusJSON] _, args in
            if args == ["status", "--json"] {
                return TailscaleCLIResult(exitCode: 0, stdout: readyStatusJSON, stderr: "")
            }
            if args == ["funnel", "status", "--json"] {
                return TailscaleCLIResult(exitCode: 0, stdout: "{}", stderr: "")
            }
            return TailscaleCLIResult(exitCode: 0, stdout: "", stderr: "")
        }

        let project = Project(name: "Frontend", path: "/tmp/fe", command: "npm run dev", port: 5173)

        let exposeExp = expectation(description: "expose")
        var activeState: TailscaleExposureState?
        service.expose(project: project, localPort: 5173) { state in
            activeState = state
            exposeExp.fulfill()
        }
        wait(for: [exposeExp], timeout: 3.0)

        XCTAssertEqual(
            activeState?.activeExposure?.publicURL.absoluteString,
            "https://macbook-pro.tail12345.ts.net"
        )
        XCTAssertTrue(
            mock.invocations.contains(
                MockTailscaleCLIExecutor.Invocation(
                    binaryPath: "/usr/local/bin/tailscale",
                    arguments: ["funnel", "--bg", "--https=443", "http://127.0.0.1:5173"]
                )
            )
        )

        let unexposeExp = expectation(description: "unexpose")
        service.unexpose(projectID: project.id) {
            unexposeExp.fulfill()
        }
        wait(for: [unexposeExp], timeout: 3.0)

        XCTAssertEqual(service.state(for: project.id), .inactive)
        XCTAssertTrue(
            mock.invocations.contains(
                MockTailscaleCLIExecutor.Invocation(
                    binaryPath: "/usr/local/bin/tailscale",
                    arguments: ["funnel", "--https=443", "http://127.0.0.1:5173", "off"]
                )
            )
        )
    }

    func testExposeExtractsTailscaleApprovalURLOnACLFailure() {
        let mock = MockTailscaleCLIExecutor()
        let service = TailscaleService(
            executor: mock,
            customCLIPathProvider: { "" },
            localTargetResolver: { "http://127.0.0.1:\($0)" }
        )

        mock.handler = { [readyStatusJSON] _, args in
            if args == ["status", "--json"] {
                return TailscaleCLIResult(exitCode: 0, stdout: readyStatusJSON, stderr: "")
            }
            if args == ["funnel", "status", "--json"] {
                return TailscaleCLIResult(exitCode: 0, stdout: "{}", stderr: "")
            }
            return TailscaleCLIResult(
                exitCode: 1,
                stdout: "",
                stderr: "Funnel not enabled on your tailnet. To enable, visit:\nhttps://login.tailscale.com/f/funnel?node=n12345"
            )
        }

        let project = Project(name: "Webhook", path: "/tmp/hook", command: "go run .", port: 8080)
        let exp = expectation(description: "acl failure")
        var resultState: TailscaleExposureState?
        service.expose(project: project, localPort: 8080) { state in
            resultState = state
            exp.fulfill()
        }
        wait(for: [exp], timeout: 3.0)

        if case .error(_, let actionURL) = resultState {
            XCTAssertEqual(actionURL?.absoluteString, "https://login.tailscale.com/f/funnel?node=n12345")
        } else {
            XCTFail("Expected .error with approval URL, got \(String(describing: resultState))")
        }
    }

    func testProjectBackwardCompatibleDecodingAndConfigReloadPreservesLocalTailscale() throws {
        let legacyJSON = """
        {
          "name": "Legacy App",
          "path": "/tmp/legacy",
          "command": "npm run dev",
          "port": 3000
        }
        """
        let decoded = try JSONDecoder().decode(Project.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.tailscale, TailscaleProjectConfig(autoExposeOnStart: false, preferredFunnelPort: nil))

        var existingLocal = decoded
        existingLocal.tailscale = TailscaleProjectConfig(autoExposeOnStart: true, preferredFunnelPort: .https8443)

        let entry = ProjectConfigEntry(
            name: "Legacy App",
            type: .custom,
            cwd: ".",
            command: "npm run dev",
            port: 3000
        )
        let reloaded = entry.toProject(
            configFileURL: URL(fileURLWithPath: "/tmp/legacy/khairun.json"),
            existingLocal: existingLocal
        )
        XCTAssertEqual(reloaded.tailscale, TailscaleProjectConfig(autoExposeOnStart: true, preferredFunnelPort: .https8443))
    }

    func testUnexposeAllSyncTearsDownAllActiveExposures() {
        let mock = MockTailscaleCLIExecutor()
        let service = TailscaleService(
            executor: mock,
            customCLIPathProvider: { "" },
            localTargetResolver: { "http://127.0.0.1:\($0)" }
        )

        mock.handler = { [readyStatusJSON] _, args in
            if args == ["status", "--json"] {
                return TailscaleCLIResult(exitCode: 0, stdout: readyStatusJSON, stderr: "")
            }
            if args == ["funnel", "status", "--json"] {
                return TailscaleCLIResult(exitCode: 0, stdout: "{}", stderr: "")
            }
            return TailscaleCLIResult(exitCode: 0, stdout: "", stderr: "")
        }

        let p1 = Project(name: "P1", path: "/tmp/p1", command: "npm dev", port: 3001)
        let p2 = Project(name: "P2", path: "/tmp/p2", command: "npm dev", port: 3002)

        let exp1 = expectation(description: "p1")
        let exp2 = expectation(description: "p2")
        service.expose(project: p1, localPort: 3001) { _ in exp1.fulfill() }
        service.expose(project: p2, localPort: 3002) { _ in exp2.fulfill() }
        wait(for: [exp1, exp2], timeout: 3.0)

        service.unexposeAllSync()

        XCTAssertTrue(
            mock.invocations.contains(
                MockTailscaleCLIExecutor.Invocation(
                    binaryPath: "/usr/local/bin/tailscale",
                    arguments: ["funnel", "--https=443", "http://127.0.0.1:3001", "off"]
                )
            )
        )
        XCTAssertTrue(
            mock.invocations.contains(
                MockTailscaleCLIExecutor.Invocation(
                    binaryPath: "/usr/local/bin/tailscale",
                    arguments: ["funnel", "--https=8443", "http://127.0.0.1:3002", "off"]
                )
            )
        )
    }

    func testExposeUsesIPv6LoopbackTargetWhenResolved() {
        let mock = MockTailscaleCLIExecutor()
        let service = TailscaleService(
            executor: mock,
            customCLIPathProvider: { "" },
            localTargetResolver: { "http://[::1]:\($0)" }
        )

        mock.handler = { [readyStatusJSON] _, args in
            if args == ["status", "--json"] {
                return TailscaleCLIResult(exitCode: 0, stdout: readyStatusJSON, stderr: "")
            }
            if args == ["funnel", "status", "--json"] {
                return TailscaleCLIResult(exitCode: 0, stdout: "{}", stderr: "")
            }
            return TailscaleCLIResult(exitCode: 0, stdout: "", stderr: "")
        }

        let project = Project(name: "Vite", path: "/tmp/vite", command: "npm run dev", port: 5173)
        let exposeExp = expectation(description: "expose ipv6")
        var state: TailscaleExposureState?
        service.expose(project: project, localPort: 5173) { result in
            state = result
            exposeExp.fulfill()
        }
        wait(for: [exposeExp], timeout: 3.0)

        XCTAssertEqual(state?.activeExposure?.localTarget, "http://[::1]:5173")
        XCTAssertTrue(
            mock.invocations.contains(
                MockTailscaleCLIExecutor.Invocation(
                    binaryPath: "/usr/local/bin/tailscale",
                    arguments: ["funnel", "--bg", "--https=443", "http://[::1]:5173"]
                )
            )
        )

        let unexposeExp = expectation(description: "unexpose ipv6")
        service.unexpose(projectID: project.id) {
            unexposeExp.fulfill()
        }
        wait(for: [unexposeExp], timeout: 3.0)

        XCTAssertTrue(
            mock.invocations.contains(
                MockTailscaleCLIExecutor.Invocation(
                    binaryPath: "/usr/local/bin/tailscale",
                    arguments: ["funnel", "--https=443", "http://[::1]:5173", "off"]
                )
            )
        )
    }

    func testMergingAllowedHostForViteEnvironment() {
        XCTAssertEqual(
            RunnerSession.mergingAllowedHost("mac.tail123.ts.net", into: nil),
            "mac.tail123.ts.net"
        )
        XCTAssertEqual(
            RunnerSession.mergingAllowedHost("mac.tail123.ts.net", into: "example.com"),
            "example.com,mac.tail123.ts.net"
        )
        XCTAssertEqual(
            RunnerSession.mergingAllowedHost("mac.tail123.ts.net", into: "example.com, MAC.TAIL123.TS.NET"),
            "example.com,MAC.TAIL123.TS.NET"
        )
    }
}
