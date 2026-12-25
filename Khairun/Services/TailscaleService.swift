import Foundation

struct TailscaleCLIResult: Equatable {
    let exitCode: Int32
    let stdout: String
    let stderr: String
    let timedOut: Bool

    init(exitCode: Int32, stdout: String, stderr: String, timedOut: Bool = false) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
        self.timedOut = timedOut
    }
}

enum TailscaleCLIError: LocalizedError {
    case failedToLaunch(String)

    var errorDescription: String? {
        switch self {
        case .failedToLaunch(let message):
            return message
        }
    }
}

protocol TailscaleCLIExecuting {
    func resolveBinaryPath(customPath: String) -> String?
    func execute(binaryPath: String, arguments: [String], timeout: TimeInterval) throws -> TailscaleCLIResult
}

struct SystemTailscaleCLIExecutor: TailscaleCLIExecuting {
    static let standardCandidates: [String] = [
        "/Applications/Tailscale.app/Contents/MacOS/Tailscale",
        "/opt/homebrew/bin/tailscale",
        "/usr/local/bin/tailscale"
    ]

    func resolveBinaryPath(customPath: String) -> String? {
        let fm = FileManager.default
        let trimmedCustom = customPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedCustom.isEmpty {
            let expanded = (trimmedCustom as NSString).expandingTildeInPath
            return fm.isExecutableFile(atPath: expanded) ? expanded : nil
        }

        for candidate in Self.standardCandidates {
            if fm.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }

        if let result = try? execute(binaryPath: "/usr/bin/which", arguments: ["tailscale"], timeout: 1.5),
           result.exitCode == 0 {
            let path = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            if !path.isEmpty && fm.isExecutableFile(atPath: path) {
                return path
            }
        }

        return nil
    }

    func execute(binaryPath: String, arguments: [String], timeout: TimeInterval) throws -> TailscaleCLIResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: binaryPath)
        process.arguments = arguments

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let outputLock = NSLock()
        var stdoutData = Data()
        var stderrData = Data()

        stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if !chunk.isEmpty {
                outputLock.lock()
                stdoutData.append(chunk)
                outputLock.unlock()
            }
        }

        stderrPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if !chunk.isEmpty {
                outputLock.lock()
                stderrData.append(chunk)
                outputLock.unlock()
            }
        }

        let semaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            semaphore.signal()
        }

        do {
            try process.run()
        } catch {
            stdoutPipe.fileHandleForReading.readabilityHandler = nil
            stderrPipe.fileHandleForReading.readabilityHandler = nil
            throw TailscaleCLIError.failedToLaunch("Failed to run Tailscale CLI: \(error.localizedDescription)")
        }

        let waitResult = semaphore.wait(timeout: .now() + max(0.2, timeout))
        let timedOut = (waitResult == .timedOut)

        if timedOut {
            process.terminate()
            _ = semaphore.wait(timeout: .now() + 0.5)
        }

        stdoutPipe.fileHandleForReading.readabilityHandler = nil
        stderrPipe.fileHandleForReading.readabilityHandler = nil

        let trailingOut = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let trailingErr = stderrPipe.fileHandleForReading.readDataToEndOfFile()

        outputLock.lock()
        stdoutData.append(trailingOut)
        stderrData.append(trailingErr)
        let finalOut = String(data: stdoutData, encoding: .utf8) ?? ""
        let finalErr = String(data: stderrData, encoding: .utf8) ?? ""
        outputLock.unlock()

        let exitCode: Int32 = timedOut ? -1 : process.terminationStatus
        return TailscaleCLIResult(
            exitCode: exitCode,
            stdout: finalOut,
            stderr: finalErr,
            timedOut: timedOut
        )
    }
}

/// Manages local Tailscale CLI discovery, Funnel status inspection, port allocation,
/// and per-project public HTTPS exposure lifecycle.
final class TailscaleService: ObservableObject {
    static let shared = TailscaleService()

    @Published private(set) var environmentStatus: TailscaleEnvironmentStatus = .unknown
    @Published private(set) var exposuresByProjectID: [UUID: TailscaleExposureState] = [:]
    @Published private(set) var isRefreshingStatus: Bool = false

    private let executor: TailscaleCLIExecuting
    private let customCLIPathProvider: () -> String
    private let localTargetResolver: (Int) -> String
    private let workerQueue = DispatchQueue(label: "com.khairun.tailscale.worker", qos: .userInitiated)
    private let lock = NSLock()
    private var activeExposures: [UUID: TailscaleExposure] = [:]
    private var lastBinaryPath: String?
    private var cachedDNSName: String?

    /// Thread-safe cached MagicDNS hostname (e.g. `my-mac.tail1234.ts.net`) when Tailscale is ready.
    var currentDNSName: String? {
        withLock { cachedDNSName }
    }

    init(
        executor: TailscaleCLIExecuting = SystemTailscaleCLIExecutor(),
        customCLIPathProvider: @escaping () -> String = { AppSettings.tailscaleCLIPath },
        localTargetResolver: @escaping (Int) -> String = { port in
            "http://\(PortChecker.preferredLoopbackHost(for: port)):\(port)"
        }
    ) {
        self.executor = executor
        self.customCLIPathProvider = customCLIPathProvider
        self.localTargetResolver = localTargetResolver
    }

    func state(for projectID: UUID) -> TailscaleExposureState {
        exposuresByProjectID[projectID] ?? .inactive
    }

    func activeExposure(for projectID: UUID) -> TailscaleExposure? {
        state(for: projectID).activeExposure
    }

    var activeExposuresList: [TailscaleExposure] {
        exposuresByProjectID.values
            .compactMap(\.activeExposure)
            .sorted { $0.startedAt < $1.startedAt }
    }

    func dismissError(for projectID: UUID) {
        runOnMain {
            if case .error = self.exposuresByProjectID[projectID] {
                self.exposuresByProjectID[projectID] = .inactive
            }
        }
    }

    func refreshStatus(completion: ((TailscaleEnvironmentStatus) -> Void)? = nil) {
        runOnMain {
            self.isRefreshingStatus = true
        }

        workerQueue.async { [weak self] in
            guard let self else { return }
            let status = self.queryEnvironmentStatus()
            self.runOnMain {
                self.environmentStatus = status
                self.isRefreshingStatus = false
                completion?(status)
            }
        }
    }

    func expose(
        project: Project,
        localPort: Int,
        completion: ((TailscaleExposureState) -> Void)? = nil
    ) {
        let projectID = project.id
        let preferredPort = project.tailscale.preferredFunnelPort

        runOnMain {
            self.exposuresByProjectID[projectID] = .starting
        }

        workerQueue.async { [weak self] in
            guard let self else { return }

            // Clean up any previous exposure for the same project first.
            let existingForProject: TailscaleExposure? = self.withLock {
                self.activeExposures[projectID]
            }
            if let existing = existingForProject {
                let teardownBin = self.withLock { self.lastBinaryPath }
                    ?? self.executor.resolveBinaryPath(customPath: self.customCLIPathProvider())
                if let teardownBin {
                    _ = self.runFunnelOff(binaryPath: teardownBin, exposure: existing, timeout: 4.0)
                }
                self.withLock {
                    self.activeExposures.removeValue(forKey: projectID)
                }
            }

            let status = self.queryEnvironmentStatus()
            self.runOnMain {
                self.environmentStatus = status
            }

            guard case .ready(let dnsName, _, let binaryPath) = status else {
                let errorState = TailscaleExposureState.error(
                    message: status.statusDescription,
                    actionURL: status == .notInstalled ? URL(string: "https://tailscale.com/download/mac") : nil
                )
                self.runOnMain {
                    self.exposuresByProjectID[projectID] = errorState
                    completion?(errorState)
                }
                return
            }

            // Determine occupied Funnel ports from both external CLI status and Khairun's tracked exposures.
            var occupiedPorts: Set<TailscaleFunnelPort> = []
            if let funnelStatus = try? self.executor.execute(
                binaryPath: binaryPath,
                arguments: ["funnel", "status", "--json"],
                timeout: 5.0
            ), funnelStatus.exitCode == 0, let data = funnelStatus.stdout.data(using: .utf8) {
                occupiedPorts.formUnion(Self.parseOccupiedFunnelPorts(data))
            }

            if let existingForProject {
                occupiedPorts.remove(existingForProject.funnelPort)
            }

            let otherTrackedPorts: Set<TailscaleFunnelPort> = self.withLock {
                Set(
                    self.activeExposures
                        .filter { $0.key != projectID }
                        .map { $0.value.funnelPort }
                )
            }
            occupiedPorts.formUnion(otherTrackedPorts)

            let chosenPort: TailscaleFunnelPort
            if let preferredPort {
                if occupiedPorts.contains(preferredPort) {
                    let errorState = TailscaleExposureState.error(
                        message: "Tailscale Funnel port \(preferredPort.rawValue) is already in use by another service.",
                        actionURL: nil
                    )
                    self.runOnMain {
                        self.exposuresByProjectID[projectID] = errorState
                        completion?(errorState)
                    }
                    return
                }
                chosenPort = preferredPort
            } else if let freePort = TailscaleFunnelPort.allCases.first(where: { !occupiedPorts.contains($0) }) {
                chosenPort = freePort
            } else {
                let errorState = TailscaleExposureState.error(
                    message: "All 3 Tailscale Funnel ports (443, 8443, 10000) are currently in use.",
                    actionURL: nil
                )
                self.runOnMain {
                    self.exposuresByProjectID[projectID] = errorState
                    completion?(errorState)
                }
                return
            }

            let target = self.localTargetResolver(localPort)
            do {
                let result = try self.executor.execute(
                    binaryPath: binaryPath,
                    arguments: ["funnel", "--bg", "--https=\(chosenPort.rawValue)", target],
                    timeout: 10.0
                )

                if result.exitCode == 0 && !result.timedOut {
                    guard let publicURL = chosenPort.publicURL(dnsName: dnsName) else {
                        let errorState = TailscaleExposureState.error(
                            message: "Could not build public URL from hostname \"\(dnsName)\".",
                            actionURL: nil
                        )
                        self.runOnMain {
                            self.exposuresByProjectID[projectID] = errorState
                            completion?(errorState)
                        }
                        return
                    }

                    let exposure = TailscaleExposure(
                        projectID: projectID,
                        localPort: localPort,
                        localTarget: target,
                        funnelPort: chosenPort,
                        publicURL: publicURL,
                        startedAt: Date()
                    )
                    self.withLock {
                        self.activeExposures[projectID] = exposure
                        self.lastBinaryPath = binaryPath
                    }
                    let activeState = TailscaleExposureState.active(exposure)
                    self.runOnMain {
                        self.exposuresByProjectID[projectID] = activeState
                        completion?(activeState)
                    }
                } else {
                    let parsed = Self.parseCLIError(
                        stdout: result.stdout,
                        stderr: result.stderr,
                        timedOut: result.timedOut
                    )
                    let errorState = TailscaleExposureState.error(
                        message: parsed.message,
                        actionURL: parsed.actionURL
                    )
                    self.runOnMain {
                        self.exposuresByProjectID[projectID] = errorState
                        completion?(errorState)
                    }
                }
            } catch {
                let errorState = TailscaleExposureState.error(
                    message: error.localizedDescription,
                    actionURL: nil
                )
                self.runOnMain {
                    self.exposuresByProjectID[projectID] = errorState
                    completion?(errorState)
                }
            }
        }
    }

    func unexpose(projectID: UUID, completion: (() -> Void)? = nil) {
        let tracked = withLock { activeExposures[projectID] }
        guard let exposure = tracked else {
            runOnMain {
                if case .error = self.exposuresByProjectID[projectID] {
                    self.exposuresByProjectID[projectID] = .inactive
                }
                completion?()
            }
            return
        }

        runOnMain {
            self.exposuresByProjectID[projectID] = .stopping
        }

        workerQueue.async { [weak self] in
            guard let self else { return }
            let binaryPath = self.withLock { self.lastBinaryPath }
                ?? self.executor.resolveBinaryPath(customPath: self.customCLIPathProvider())

            if let binaryPath {
                _ = self.runFunnelOff(binaryPath: binaryPath, exposure: exposure, timeout: 5.0)
            }

            self.withLock {
                if self.activeExposures[projectID] == exposure {
                    self.activeExposures.removeValue(forKey: projectID)
                }
            }

            self.runOnMain {
                self.exposuresByProjectID[projectID] = .inactive
                completion?()
            }
        }
    }

    func unexposeAll() {
        let ids = withLock { Array(activeExposures.keys) }
        for id in ids {
            unexpose(projectID: id)
        }
    }

    /// Synchronous best-effort teardown for app termination. Safe to call on the main thread.
    func unexposeAllSync(timeoutPerItem: TimeInterval = 1.5) {
        let snapshot: (exposures: [TailscaleExposure], binaryPath: String?) = withLock {
            let list = Array(activeExposures.values)
            let bin = lastBinaryPath
            activeExposures.removeAll()
            return (list, bin)
        }
        guard !snapshot.exposures.isEmpty else { return }

        guard let binaryPath = snapshot.binaryPath ?? executor.resolveBinaryPath(customPath: customCLIPathProvider()) else {
            return
        }

        let perItemBudget = min(max(timeoutPerItem, 0.3), 2.0)
        for exposure in snapshot.exposures {
            _ = runFunnelOff(binaryPath: binaryPath, exposure: exposure, timeout: perItemBudget)
        }
    }

    // MARK: - Pure Parsers (Unit-Testable)

    static func parseStatusJSON(_ data: Data, binaryPath: String) -> TailscaleEnvironmentStatus {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return .notRunning(detail: "Unable to parse Tailscale status response.")
        }

        let backendState = (root["BackendState"] as? String) ?? ""
        switch backendState {
        case "Running":
            let selfInfo = root["Self"] as? [String: Any]
            let rawDNS = (selfInfo?["DNSName"] as? String) ?? ""
            let dnsName = rawDNS
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "."))
                .lowercased()
            guard !dnsName.isEmpty else {
                return .missingDNS
            }
            let tailnetInfo = root["CurrentTailnet"] as? [String: Any]
            let tailnetName = (tailnetInfo?["Name"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return .ready(
                dnsName: dnsName,
                tailnetName: (tailnetName?.isEmpty == false) ? tailnetName : nil,
                binaryPath: binaryPath
            )
        case "NeedsLogin":
            return .needsLogin(detail: "Sign in to Tailscale to enable Funnel.")
        case "Stopped", "NoState", "Starting":
            return .notRunning(detail: "Tailscale state: \(backendState). Start Tailscale and connect to your tailnet.")
        default:
            let label = backendState.isEmpty ? "Unknown" : backendState
            return .notRunning(detail: "Tailscale state: \(label).")
        }
    }

    static func parseOccupiedFunnelPorts(_ data: Data) -> Set<TailscaleFunnelPort> {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return []
        }

        var occupied = Set<TailscaleFunnelPort>()

        if let tcp = root["TCP"] as? [String: Any] {
            for key in tcp.keys {
                if let portNum = Int(key.trimmingCharacters(in: .whitespacesAndNewlines)),
                   let funnelPort = TailscaleFunnelPort(rawValue: portNum) {
                    occupied.insert(funnelPort)
                }
            }
        }

        for sectionKey in ["Web", "AllowFunnel"] {
            if let section = root[sectionKey] as? [String: Any] {
                for hostPortKey in section.keys {
                    guard let colonIndex = hostPortKey.lastIndex(of: ":") else { continue }
                    let portString = String(hostPortKey[hostPortKey.index(after: colonIndex)...])
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if let portNum = Int(portString),
                       let funnelPort = TailscaleFunnelPort(rawValue: portNum) {
                        occupied.insert(funnelPort)
                    }
                }
            }
        }

        return occupied
    }

    static func parseCLIError(
        stdout: String,
        stderr: String,
        timedOut: Bool = false
    ) -> (message: String, actionURL: URL?) {
        let combined = [stderr, stdout]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")

        let actionURL = extractTailscaleURL(from: combined)
        let lower = combined.lowercased()

        if let actionURL, (lower.contains("funnel not enabled") || lower.contains("enable funnel") || lower.contains("/f/funnel") || lower.contains("visit:")) {
            return (
                message: "Tailscale Funnel requires enabling on your tailnet. Open the Tailscale approval link to continue.",
                actionURL: actionURL
            )
        }

        if lower.contains("funnel not available") || (lower.contains("funnel") && (lower.contains("policy") || lower.contains("acl") || lower.contains("not enabled"))) {
            return (
                message: "Funnel is not enabled for this tailnet. Enable MagicDNS, HTTPS Certificates, and Funnel in the Tailscale Admin Console.",
                actionURL: actionURL ?? URL(string: "https://login.tailscale.com/admin/dns")
            )
        }

        if timedOut {
            if let actionURL {
                return (
                    message: "Tailscale Funnel timed out waiting for approval. Open the link below to enable it.",
                    actionURL: actionURL
                )
            }
            return (
                message: "Tailscale Funnel command timed out. Make sure Tailscale is running and Funnel is enabled.",
                actionURL: nil
            )
        }

        if !combined.isEmpty {
            let firstLine = combined
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty } ?? combined
            return (message: firstLine, actionURL: actionURL)
        }

        return (message: "Tailscale Funnel failed with an unknown error.", actionURL: nil)
    }

    private static func extractTailscaleURL(from text: String) -> URL? {
        let pattern = #"https://(?:login\.)?tailscale\.com/[^\s\)\]"']+"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              let matchRange = Range(match.range, in: text) else {
            return nil
        }
        let raw = String(text[matchRange]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;"))
        return URL(string: raw)
    }

    // MARK: - Private Helpers

    private func queryEnvironmentStatus() -> TailscaleEnvironmentStatus {
        guard let binaryPath = executor.resolveBinaryPath(customPath: customCLIPathProvider()) else {
            return .notInstalled
        }

        withLock {
            lastBinaryPath = binaryPath
        }

        do {
            let result = try executor.execute(binaryPath: binaryPath, arguments: ["status", "--json"], timeout: 5.0)
            if result.timedOut {
                withLock { cachedDNSName = nil }
                return .notRunning(detail: "Tailscale CLI timed out while checking status.")
            }
            if let data = result.stdout.data(using: .utf8), !result.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let parsed = Self.parseStatusJSON(data, binaryPath: binaryPath)
                withLock {
                    if case .ready(let dnsName, _, _) = parsed {
                        cachedDNSName = dnsName
                    } else {
                        cachedDNSName = nil
                    }
                }
                return parsed
            }
            let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            withLock { cachedDNSName = nil }
            return .notRunning(detail: detail.isEmpty ? "Tailscale is not running." : detail)
        } catch {
            withLock { cachedDNSName = nil }
            return .notRunning(detail: error.localizedDescription)
        }
    }

    @discardableResult
    private func runFunnelOff(binaryPath: String, exposure: TailscaleExposure, timeout: TimeInterval) -> Bool {
        let primaryArgs = ["funnel", "--https=\(exposure.funnelPort.rawValue)", exposure.localTarget, "off"]
        if let result = try? executor.execute(binaryPath: binaryPath, arguments: primaryArgs, timeout: timeout),
           result.exitCode == 0 && !result.timedOut {
            return true
        }

        // Fallback for Tailscale CLI versions that accept `--https=<port> off` without repeating target.
        let fallbackArgs = ["funnel", "--https=\(exposure.funnelPort.rawValue)", "off"]
        if let result = try? executor.execute(binaryPath: binaryPath, arguments: fallbackArgs, timeout: timeout),
           result.exitCode == 0 && !result.timedOut {
            return true
        }
        return false
    }

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private func runOnMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread {
            block()
        } else {
            DispatchQueue.main.async(execute: block)
        }
    }
}
