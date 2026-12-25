import Darwin
import Foundation

/// Sesi eksekusi untuk satu project (mengelola `posix_spawn`, pipe log, readiness, dan `killpg`).
final class RunnerSession: ObservableObject {
    static let maxLogLines = 5_000

    var project: Project

    @Published private(set) var state: RunState = .stopped
    @Published private(set) var logs: [String] = []
    @Published private(set) var logEntries: [LogEntry] = []
    @Published private(set) var partialLine: String = ""
    @Published private(set) var partialLogEntry: LogEntry?
    @Published private(set) var logBaseIndex: Int = 0
    @Published private(set) var pid: pid_t?
    @Published private(set) var detectedPort: Int?
    @Published var lastError: String?
    @Published var portConflict: PortConflict?

    /// Active port for the running session (prefers validated runtime-detected port over configured port).
    var effectiveActivePort: Int? {
        detectedPort ?? project.port
    }

    /// Resolved browser URL for this session, honoring runtime-detected ports (e.g. Vite port shift).
    var effectiveBrowserURL: URL? {
        if let custom = project.browserURL?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            let expanded = effectiveActivePort.map { custom.replacingOccurrences(of: "{PORT}", with: String($0)) } ?? custom
            return URL(string: expanded)
        }
        guard let port = effectiveActivePort else { return nil }
        return URL(string: "http://localhost:\(port)")
    }

    var onCrash: ((Project, Int32) -> Void)?
    var onReady: ((Project) -> Void)?
    var onPIDStarted: ((Project, pid_t) -> Void)?
    var onPIDExited: ((UUID, pid_t) -> Void)?
    var isPIDOwnedByKhairun: ((pid_t) -> Bool)?

    private let lock = NSLock()
    private let inputQueue = DispatchQueue(label: "com.khairun.pty.input")
    private let portProbeQueue = DispatchQueue(label: "com.khairun.port.probe", qos: .utility)
    private var activePid: pid_t?
    private var wasStoppedManually = false
    private var readinessTimer: DispatchSourceTimer?
    private var monitorTimer: DispatchSourceTimer?
    private var restartBackoffWorkItem: DispatchWorkItem?
    private var restartAttemptCount: Int = 0
    private var runningSince: Date?
    private var compiledReadinessRegex: NSRegularExpression?
    private var isHTTPProbeInFlight = false
    private var partialLineBuffer = ""
    private var currentANSIStyle = ANSIStyle.default
    private var consecutiveBlankLines: Int = 0
    private var nextLogID: UInt64 = 1
    private var probedPortTimestamps: [Int: Date] = [:]
    private var activeReadHandle: FileHandle?
    private var activePipeEOFGroup: DispatchGroup?
    private var masterFD: Int32 = -1
    private var ptyReadSource: DispatchSourceRead?

    init(project: Project) {
        self.project = project
    }

    func start(forceIgnorePortConflict: Bool = false) {
        startInternal(forceIgnorePortConflict: forceIgnorePortConflict, isAutoRestartAttempt: false)
    }

    private func startInternal(forceIgnorePortConflict: Bool, isAutoRestartAttempt: Bool) {
        lock.lock()
        if activePid != nil {
            lock.unlock()
            return
        }
        restartBackoffWorkItem?.cancel()
        restartBackoffWorkItem = nil
        if !isAutoRestartAttempt {
            restartAttemptCount = 0
        }
        runningSince = nil
        wasStoppedManually = false
        partialLineBuffer = ""
        currentANSIStyle = .default
        consecutiveBlankLines = 0
        probedPortTimestamps.removeAll()
        isHTTPProbeInFlight = false
        if project.readinessProbe.kind == .logRegex {
            let pattern = project.readinessProbe.logPattern.trimmingCharacters(in: .whitespacesAndNewlines)
            compiledReadinessRegex = pattern.isEmpty ? nil : (try? NSRegularExpression(pattern: pattern))
        } else {
            compiledReadinessRegex = nil
        }
        lock.unlock()

        runOnMain { [weak self] in
            self?.lastError = nil
            self?.portConflict = nil
            self?.detectedPort = nil
        }

        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: project.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            let message = "Project folder not found: \(project.path)"
            reportStartFailure(message)
            return
        }
        guard fm.isReadableFile(atPath: project.path) else {
            let message = "Permission denied to read folder: \(project.path)"
            reportStartFailure(message)
            return
        }

        let effectiveCommand = resolvedCommand()
        guard !effectiveCommand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            reportStartFailure("Command cannot be empty.")
            return
        }

        if !forceIgnorePortConflict, let port = project.port {
            let capturedCommand = effectiveCommand
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self else { return }
                if let existingPid = PortChecker.pidListening(on: port) {
                    let owned = self.isPIDOwnedByKhairun?(existingPid) ?? false
                    let procName = PortChecker.processName(for: existingPid) ?? "Unknown process"
                    let conflict = PortConflict(
                        port: port,
                        pid: existingPid,
                        processName: procName,
                        isOwnedByKhairun: owned
                    )
                    self.runOnMain {
                        self.portConflict = conflict
                        self.appendLogLines([
                            "[Khairun] Port \(port) is already in use by \(procName) (PID \(existingPid))."
                        ])
                    }
                    return
                }

                self.lock.lock()
                let cancelled = self.wasStoppedManually || self.activePid != nil
                self.lock.unlock()
                guard !cancelled else { return }

                self.continueStart(effectiveCommand: capturedCommand)
            }
            return
        }

        continueStart(effectiveCommand: effectiveCommand)
    }

    private func continueStart(effectiveCommand: String) {
        let envPairs = buildEnvironment()
        let enabledTasks = project.beforeLaunchTasks.filter {
            $0.isEnabled && !$0.command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        if enabledTasks.isEmpty {
            launchMainProcess(effectiveCommand: effectiveCommand, envPairs: envPairs)
        } else {
            runOnMain { [weak self] in
                self?.state = .starting
            }
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self else { return }
                let succeeded = self.runBeforeLaunchTasks(enabledTasks, envPairs: envPairs)
                guard succeeded else { return }

                self.lock.lock()
                let cancelled = self.wasStoppedManually
                self.lock.unlock()
                guard !cancelled else {
                    self.runOnMain {
                        self.pid = nil
                        self.state = .stopped
                    }
                    return
                }

                self.launchMainProcess(effectiveCommand: effectiveCommand, envPairs: envPairs)
            }
        }
    }

    private func runBeforeLaunchTasks(_ tasks: [BeforeLaunchTask], envPairs: [String]) -> Bool {
        for task in tasks {
            lock.lock()
            let cancelled = wasStoppedManually
            lock.unlock()
            if cancelled {
                return false
            }

            let cmd = task.command.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedTaskCmd = project.port.map { cmd.replacingOccurrences(of: "{PORT}", with: String($0)) } ?? cmd

            runOnMain { [weak self] in
                self?.appendLogLines(["[Before Launch] Running: \(resolvedTaskCmd)"])
            }

            let pipe = Pipe()
            let readHandle = pipe.fileHandleForReading
            let writeHandle = pipe.fileHandleForWriting

            var attr: posix_spawnattr_t?
            posix_spawnattr_init(&attr)
            defer { posix_spawnattr_destroy(&attr) }
            posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSID))

            var fileActions: posix_spawn_file_actions_t?
            posix_spawn_file_actions_init(&fileActions)
            defer { posix_spawn_file_actions_destroy(&fileActions) }
            posix_spawn_file_actions_addchdir_np(&fileActions, project.path)
            posix_spawn_file_actions_addopen(&fileActions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
            posix_spawn_file_actions_adddup2(&fileActions, writeHandle.fileDescriptor, STDOUT_FILENO)
            posix_spawn_file_actions_adddup2(&fileActions, writeHandle.fileDescriptor, STDERR_FILENO)
            posix_spawn_file_actions_addclose(&fileActions, readHandle.fileDescriptor)
            posix_spawn_file_actions_addclose(&fileActions, writeHandle.fileDescriptor)

            let args = ["/bin/zsh", "-l", "-i", "-c", resolvedTaskCmd]
            var cArgs: [UnsafeMutablePointer<CChar>?] = args.map { strdup($0) } + [nil]
            defer { cArgs.forEach { if let ptr = $0 { free(ptr) } } }

            var cEnv: [UnsafeMutablePointer<CChar>?] = envPairs.map { strdup($0) } + [nil]
            defer { cEnv.forEach { if let ptr = $0 { free(ptr) } } }

            var taskPid: pid_t = 0
            let spawnResult = posix_spawn(&taskPid, "/bin/zsh", &fileActions, &attr, &cArgs, &cEnv)
            try? writeHandle.close()

            guard spawnResult == 0 else {
                try? readHandle.close()
                let errDesc = String(cString: strerror(spawnResult))
                reportStartFailure("Before-launch task failed to start (\(errDesc)): \(task.title)")
                return false
            }

            let eofGroup = DispatchGroup()
            eofGroup.enter()
            lock.lock()
            activePid = taskPid
            activeReadHandle = readHandle
            activePipeEOFGroup = eofGroup
            lock.unlock()

            runOnMain { [weak self] in
                self?.pid = taskPid
            }

            startReadingPipe(readHandle, eofGroup: eofGroup)

            var status: Int32 = 0
            while true {
                let waited = Darwin.waitpid(taskPid, &status, 0)
                if waited == -1 && errno == EINTR { continue }
                break
            }
            _ = eofGroup.wait(timeout: .now() + 1.0)

            lock.lock()
            let stopped = wasStoppedManually
            if activePid == taskPid { activePid = nil }
            lock.unlock()

            if stopped {
                runOnMain { [weak self] in
                    self?.pid = nil
                    self?.state = .stopped
                }
                return false
            }

            let isNormalExit = (status & 0x7f) == 0
            let exitCode: Int32 = isNormalExit ? ((status >> 8) & 0xff) : (128 + (status & 0x7f))
            if !(isNormalExit && exitCode == 0) {
                runOnMain { [weak self] in
                    self?.pid = nil
                    self?.lastError = "Before-launch task \"\(task.title)\" failed with exit code \(exitCode)."
                    self?.appendLogLines(["[Before Launch ERROR] \"\(task.title)\" exited with code \(exitCode)."])
                    self?.state = .crashed(exitCode)
                }
                return false
            }
        }
        return true
    }

    private func launchMainProcess(effectiveCommand: String, envPairs: [String]) {
        var master: Int32 = -1
        var slave: Int32 = -1
        var ws = winsize(ws_row: 36, ws_col: 120, ws_xpixel: 0, ws_ypixel: 0)

        guard openpty(&master, &slave, nil, nil, &ws) == 0 else {
            let errDesc = String(cString: strerror(errno))
            reportStartFailure("Failed to allocate PTY (\(errDesc)).")
            return
        }

        guard let slaveCStr = ptsname(master) else {
            Darwin.close(slave)
            Darwin.close(master)
            reportStartFailure("Failed to resolve PTY slave device.")
            return
        }
        let slavePath = String(cString: slaveCStr)

        _ = fcntl(master, F_SETFD, FD_CLOEXEC)
        _ = fcntl(slave, F_SETFD, FD_CLOEXEC)

        let masterFlags = fcntl(master, F_GETFL, 0)
        if masterFlags != -1 {
            _ = fcntl(master, F_SETFL, masterFlags | O_NONBLOCK)
        }

        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSID))

        var fileActions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&fileActions)
        defer { posix_spawn_file_actions_destroy(&fileActions) }
        posix_spawn_file_actions_addchdir_np(&fileActions, project.path)
        // Opening slave without O_NOCTTY after POSIX_SPAWN_SETSID sets the controlling terminal.
        posix_spawn_file_actions_addopen(&fileActions, STDIN_FILENO, slavePath, O_RDWR, 0)
        posix_spawn_file_actions_adddup2(&fileActions, STDIN_FILENO, STDOUT_FILENO)
        posix_spawn_file_actions_adddup2(&fileActions, STDIN_FILENO, STDERR_FILENO)

        let args = ["/bin/zsh", "-l", "-i", "+m", "-c", effectiveCommand]
        var cArgs: [UnsafeMutablePointer<CChar>?] = args.map { strdup($0) } + [nil]
        defer { cArgs.forEach { if let ptr = $0 { free(ptr) } } }

        var cEnv: [UnsafeMutablePointer<CChar>?] = envPairs.map { strdup($0) } + [nil]
        defer { cEnv.forEach { if let ptr = $0 { free(ptr) } } }

        var spawnedPid: pid_t = 0
        let spawnResult = posix_spawn(&spawnedPid, "/bin/zsh", &fileActions, &attr, &cArgs, &cEnv)

        // Parent closes slave immediately; child owns its own opened slave descriptor.
        Darwin.close(slave)

        guard spawnResult == 0 else {
            Darwin.close(master)
            let errDesc = String(cString: strerror(spawnResult))
            reportStartFailure("Failed to start process (\(errDesc)).")
            return
        }

        let pipeEOFGroup = DispatchGroup()
        pipeEOFGroup.enter()

        let readSource = startReadingPTY(masterFD: master, eofGroup: pipeEOFGroup)

        lock.lock()
        activePid = spawnedPid
        masterFD = master
        ptyReadSource = readSource
        activePipeEOFGroup = pipeEOFGroup
        lock.unlock()

        readSource.resume()
        onPIDStarted?(project, spawnedPid)

        runOnMain { [weak self] in
            self?.pid = spawnedPid
            self?.state = .starting
            self?.partialLine = ""
            self?.appendLogLines(["[Khairun] Running: \(effectiveCommand) (PID \(spawnedPid))"])
        }

        startReadinessWatcher(for: spawnedPid)
        startExitWatcher(for: spawnedPid, pipeEOFGroup: pipeEOFGroup, ptySource: readSource)
    }

    private func runOnMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread {
            block()
        } else {
            DispatchQueue.main.async(execute: block)
        }
    }

    func stop(completion: (() -> Void)? = nil) {
        lock.lock()
        wasStoppedManually = true
        restartAttemptCount = 0
        runningSince = nil
        let pendingRestart = restartBackoffWorkItem
        restartBackoffWorkItem = nil
        let targetPid = activePid
        lock.unlock()

        pendingRestart?.cancel()
        cancelReadinessWatcher()

        guard let targetPid else {
            DispatchQueue.main.async { [weak self] in
                self?.state = .stopped
                self?.pid = nil
                self?.detectedPort = nil
                completion?()
            }
            return
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.terminateProcessGroup(pid: targetPid, gracePeriod: 5.0)
            DispatchQueue.main.async {
                completion?()
            }
        }
    }

    func restart() {
        stop { [weak self] in
            self?.start()
        }
    }

    func killConflictingProcessAndStart() {
        guard let conflict = portConflict else {
            start()
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            if conflict.isOwnedByKhairun {
                PIDRegistry.terminateProcessGroup(pid: conflict.pid)
            } else {
                PortChecker.killExternalProcess(pid: conflict.pid)
            }
            DispatchQueue.main.async {
                self?.portConflict = nil
                self?.start()
            }
        }
    }

    func dismissPortConflict() {
        portConflict = nil
    }

    func dismissError() {
        lastError = nil
    }

    /// Memantau kembali PID yatim dari sesi Khairun sebelumnya (re-attach tanpa pipe log).
    func attachToExistingPID(_ existingPid: pid_t) {
        lock.lock()
        if activePid != nil {
            lock.unlock()
            return
        }
        activePid = existingPid
        wasStoppedManually = false
        lock.unlock()

        onPIDStarted?(project, existingPid)

        runOnMain { [weak self] in
            self?.pid = existingPid
            self?.state = .running
            self?.appendLogLines(["[Khairun] Re-attached to existing process (PID \(existingPid)). Logs from the previous session are unavailable."])
        }

        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        timer.schedule(deadline: .now() + 1.0, repeating: 1.0)
        timer.setEventHandler { [weak self] in
            guard let self else {
                timer.cancel()
                return
            }
            if !PIDRegistry.isAlive(pid: existingPid) {
                timer.cancel()
                self.lock.lock()
                if self.activePid == existingPid {
                    self.activePid = nil
                }
                self.lock.unlock()
                self.onPIDExited?(self.project.id, existingPid)
                self.runOnMain {
                    if self.pid == existingPid {
                        self.pid = nil
                        self.state = .stopped
                    }
                }
            }
        }
        lock.lock()
        monitorTimer?.cancel()
        monitorTimer = timer
        lock.unlock()
        timer.resume()
    }

    func sendInput(_ text: String) {
        guard !text.isEmpty else { return }
        sendBytes(Data(text.utf8))
    }

    func sendBytes(_ data: Data) {
        guard !data.isEmpty else { return }
        inputQueue.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let fd = self.masterFD
            self.lock.unlock()
            guard fd >= 0 else { return }

            data.withUnsafeBytes { rawBuffer in
                guard let base = rawBuffer.bindMemory(to: UInt8.self).baseAddress else { return }
                var offset = 0
                let total = data.count
                while offset < total {
                    let written = Darwin.write(fd, base.advanced(by: offset), total - offset)
                    if written > 0 {
                        offset += written
                    } else if errno == EINTR {
                        continue
                    } else if errno == EAGAIN || errno == EWOULDBLOCK {
                        Thread.sleep(forTimeInterval: 0.005)
                    } else {
                        break
                    }
                }
            }
        }
    }

    func sendInterrupt() {
        sendBytes(Data([0x03]))
    }

    func resizeTerminal(cols: UInt16, rows: UInt16) {
        guard cols > 0, rows > 0 else { return }
        lock.lock()
        let fd = masterFD
        lock.unlock()
        guard fd >= 0 else { return }
        var ws = winsize(ws_row: rows, ws_col: cols, ws_xpixel: 0, ws_ypixel: 0)
        _ = ioctl(fd, TIOCSWINSZ, &ws)
    }

    func clearLogs() {
        lock.lock()
        partialLineBuffer = ""
        currentANSIStyle = .default
        consecutiveBlankLines = 0
        lock.unlock()
        DispatchQueue.main.async { [weak self] in
            self?.logs.removeAll()
            self?.logEntries.removeAll()
            self?.partialLine = ""
            self?.partialLogEntry = nil
            self?.logBaseIndex = 0
        }
    }

    /// Mengirim `SIGTERM` ke process group tanpa menunggu (dipakai untuk paralel `stopAllSync`).
    func sendTerminateSignalIfRunning() -> pid_t? {
        lock.lock()
        wasStoppedManually = true
        restartAttemptCount = 0
        runningSince = nil
        let pendingRestart = restartBackoffWorkItem
        restartBackoffWorkItem = nil
        let targetPid = activePid
        lock.unlock()

        pendingRestart?.cancel()
        cancelReadinessWatcher()
        guard let targetPid else { return nil }
        if Darwin.killpg(targetPid, SIGTERM) != 0 && errno == ESRCH {
            _ = Darwin.kill(targetPid, SIGTERM)
        }
        return targetPid
    }

    func stopSync(timeout: TimeInterval = 1.0) {
        guard let targetPid = sendTerminateSignalIfRunning() else {
            return
        }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !isProcessAlive(targetPid) {
                break
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        if isProcessAlive(targetPid) {
            if Darwin.killpg(targetPid, SIGKILL) != 0 && errno == ESRCH {
                _ = Darwin.kill(targetPid, SIGKILL)
            }
        }
    }

    // MARK: - Helpers

    func resolvedCommand() -> String {
        let template = project.effectiveCommandTemplate
        guard let port = project.port else {
            return template
        }
        return template.replacingOccurrences(of: "{PORT}", with: String(port))
    }

    func buildEnvironment() -> [String] {
        var env = ProcessInfo.processInfo.environment

        if let nodePath = project.nodeRuntimePath?.trimmingCharacters(in: .whitespacesAndNewlines),
           !nodePath.isEmpty {
            let expanded = (nodePath as NSString).expandingTildeInPath
            let binDir = URL(fileURLWithPath: expanded).deletingLastPathComponent().path
            let existingPath = env["PATH"] ?? "/usr/bin:/bin"
            env["PATH"] = "\(binDir):\(existingPath)"
        }

        let trimmedNodeOpts = project.nodeOptions.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedNodeOpts.isEmpty {
            if let existing = env["NODE_OPTIONS"], !existing.isEmpty {
                env["NODE_OPTIONS"] = "\(existing) \(trimmedNodeOpts)"
            } else {
                env["NODE_OPTIONS"] = trimmedNodeOpts
            }
        }

        // Live-load linked .env files in order (later files override earlier ones)
        if !project.envFiles.isEmpty {
            let loaded = DotEnvParser.loadMerged(envFiles: project.envFiles, projectPath: project.path)
            for (key, value) in loaded.values {
                env[key] = value
            }
        }

        // Inline Khairun env overrides always take precedence over .env files
        for (key, value) in project.env {
            let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedKey.isEmpty {
                env[trimmedKey] = value
            }
        }
        if let port = project.port {
            env["PORT"] = String(port)
        }
        if let tailscaleHost = TailscaleService.shared.currentDNSName, !tailscaleHost.isEmpty {
            env["__VITE_ADDITIONAL_SERVER_ALLOWED_HOSTS"] = Self.mergingAllowedHost(
                tailscaleHost,
                into: env["__VITE_ADDITIONAL_SERVER_ALLOWED_HOSTS"]
            )
        }
        if env["TERM"] == nil {
            env["TERM"] = "xterm-256color"
        }
        return env.map { "\($0.key)=\($0.value)" }
    }

    static func mergingAllowedHost(_ host: String, into existing: String?) -> String {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty else {
            return existing ?? ""
        }
        var hosts = (existing ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !hosts.contains(where: { $0.caseInsensitiveCompare(trimmedHost) == .orderedSame }) {
            hosts.append(trimmedHost)
        }
        return hosts.joined(separator: ",")
    }

    static func stripANSI(from text: String) -> String {
        ANSILogParser.stripANSI(from: text)
    }

    private func reportStartFailure(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            self?.lastError = message
            self?.appendLogLines(["[Khairun ERROR] \(message)"])
            self?.state = .crashed(1)
        }
    }

    private func startReadingPTY(masterFD fd: Int32, eofGroup: DispatchGroup) -> DispatchSourceRead {
        let eofLock = NSLock()
        var didLeaveEOF = false
        let finishEOF = {
            eofLock.lock()
            let shouldLeave = !didLeaveEOF
            didLeaveEOF = true
            eofLock.unlock()
            if shouldLeave {
                eofGroup.leave()
            }
        }

        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: DispatchQueue.global(qos: .userInitiated))
        source.setEventHandler { [weak self, weak source] in
            guard let source else { return }
            var buffer = [UInt8](repeating: 0, count: 4096)
            while true {
                let bytesRead = Darwin.read(fd, &buffer, buffer.count)
                if bytesRead > 0 {
                    let data = Data(buffer[..<bytesRead])
                    let chunk = String(decoding: data, as: UTF8.self)
                    self?.processOutputChunk(chunk)
                } else if bytesRead == 0 {
                    source.cancel()
                    break
                } else {
                    let err = errno
                    if err == EINTR {
                        continue
                    }
                    if err == EAGAIN || err == EWOULDBLOCK {
                        break
                    }
                    // On macOS PTYs, EIO is expected when the slave side closes.
                    source.cancel()
                    break
                }
            }
        }
        source.setCancelHandler { [weak self, weak source] in
            if let self {
                self.lock.lock()
                if self.masterFD == fd {
                    self.masterFD = -1
                }
                if let source, self.ptyReadSource === source {
                    self.ptyReadSource = nil
                }
                self.lock.unlock()
            }
            Darwin.close(fd)
            self?.flushRemainingPartialLine()
            finishEOF()
        }
        return source
    }

    private func startReadingPipe(_ readHandle: FileHandle, eofGroup: DispatchGroup) {
        let eofLock = NSLock()
        var didLeaveEOF = false
        let finishEOF = {
            eofLock.lock()
            let shouldLeave = !didLeaveEOF
            didLeaveEOF = true
            eofLock.unlock()
            if shouldLeave {
                eofGroup.leave()
            }
        }

        readHandle.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard let self else {
                handle.readabilityHandler = nil
                try? handle.close()
                finishEOF()
                return
            }

            if data.isEmpty {
                handle.readabilityHandler = nil
                try? handle.close()
                self.flushRemainingPartialLine()
                finishEOF()
                return
            }

            let chunk = String(decoding: data, as: UTF8.self)
            self.processOutputChunk(chunk)
        }
    }

    private func processOutputChunk(_ chunk: String) {
        let normalized = chunk
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        var newEntries: [LogEntry] = []
        var previewEntry: LogEntry?
        var currentPartialPlain = ""
        var spawnedPidSnapshot: pid_t?
        let projectID = project.id
        let now = Date()

        lock.lock()
        spawnedPidSnapshot = activePid
        let combined = partialLineBuffer + normalized
        var components = combined.components(separatedBy: "\n")
        partialLineBuffer = components.popLast() ?? ""

        for rawLine in components {
            let parsed = ANSILogParser.parseLine(rawLine, style: &currentANSIStyle)
            if isHarmlessZshTTYNotice(parsed.plainText) {
                continue
            }
            if shouldSuppressBlankLine(parsed.plainText) {
                continue
            }
            let entryID = nextLogID
            nextLogID += 1
            newEntries.append(LogEntry(
                id: entryID,
                timestamp: now,
                projectID: projectID,
                plainText: parsed.plainText,
                segments: parsed.segments,
                severity: parsed.severity
            ))
        }

        if !partialLineBuffer.isEmpty {
            var previewStyle = currentANSIStyle
            let parsedPartial = ANSILogParser.parseLine(partialLineBuffer, style: &previewStyle)
            if !isHarmlessZshTTYNotice(parsedPartial.plainText) {
                currentPartialPlain = parsedPartial.plainText
                previewEntry = LogEntry(
                    id: 0,
                    timestamp: now,
                    projectID: projectID,
                    plainText: parsedPartial.plainText,
                    segments: parsedPartial.segments,
                    severity: parsedPartial.severity
                )
            }
        }
        lock.unlock()

        if let spawnedPidSnapshot, !newEntries.isEmpty {
            inspectLogEntriesForPorts(newEntries, spawnedPid: spawnedPidSnapshot)
            inspectLogEntriesForReadinessRegex(newEntries, spawnedPid: spawnedPidSnapshot)
        }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if !newEntries.isEmpty {
                self.appendParsedEntries(newEntries)
            }
            if self.partialLine != currentPartialPlain || self.partialLogEntry != previewEntry {
                self.partialLine = currentPartialPlain
                self.partialLogEntry = previewEntry
            }
        }
    }

    private func flushRemainingPartialLine() {
        var flushedEntry: LogEntry?
        var spawnedPidSnapshot: pid_t?
        let projectID = project.id

        lock.lock()
        spawnedPidSnapshot = activePid
        let remaining = partialLineBuffer
        partialLineBuffer = ""
        if !remaining.isEmpty {
            let parsed = ANSILogParser.parseLine(remaining, style: &currentANSIStyle)
            if !isHarmlessZshTTYNotice(parsed.plainText), !shouldSuppressBlankLine(parsed.plainText) {
                let entryID = nextLogID
                nextLogID += 1
                flushedEntry = LogEntry(
                    id: entryID,
                    timestamp: Date(),
                    projectID: projectID,
                    plainText: parsed.plainText,
                    segments: parsed.segments,
                    severity: parsed.severity
                )
            }
        }
        lock.unlock()

        if let entry = flushedEntry, let spawnedPidSnapshot {
            inspectLogEntriesForPorts([entry], spawnedPid: spawnedPidSnapshot)
            inspectLogEntriesForReadinessRegex([entry], spawnedPid: spawnedPidSnapshot)
        }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let entry = flushedEntry {
                self.appendParsedEntries([entry])
            }
            if !self.partialLine.isEmpty || self.partialLogEntry != nil {
                self.partialLine = ""
                self.partialLogEntry = nil
            }
        }
    }

    private func inspectLogEntriesForPorts(_ entries: [LogEntry], spawnedPid: pid_t) {
        var candidates: [Int] = []
        var seen = Set<Int>()
        for entry in entries {
            for port in PortChecker.extractCandidateLocalPorts(from: entry.plainText) {
                if seen.insert(port).inserted {
                    candidates.append(port)
                }
            }
        }
        guard !candidates.isEmpty else { return }

        let now = Date()
        var toProbe: [Int] = []
        lock.lock()
        for port in candidates {
            if let last = probedPortTimestamps[port], now.timeIntervalSince(last) < 2.0 {
                continue
            }
            probedPortTimestamps[port] = now
            toProbe.append(port)
        }
        lock.unlock()

        guard !toProbe.isEmpty else { return }

        portProbeQueue.async { [weak self] in
            guard let self else { return }
            for port in toProbe {
                // Retry briefly once in case the log prints right before bind()/listen() completes
                var owned = PortChecker.isPort(port, ownedByProcessGroup: spawnedPid)
                if !owned {
                    Thread.sleep(forTimeInterval: 0.25)
                    self.lock.lock()
                    let stillSamePid = (self.activePid == spawnedPid) && !self.wasStoppedManually
                    self.lock.unlock()
                    guard stillSamePid else { return }
                    owned = PortChecker.isPort(port, ownedByProcessGroup: spawnedPid)
                }

                guard owned else { continue }

                DispatchQueue.main.async { [weak self] in
                    guard let self, self.pid == spawnedPid else { return }
                    if self.detectedPort != port {
                        self.detectedPort = port
                    }
                    if self.state == .starting && self.project.readinessProbe.kind == .tcpPort {
                        self.markSessionReady(for: spawnedPid)
                    }
                }
                return
            }
        }
    }

    private func inspectLogEntriesForReadinessRegex(_ entries: [LogEntry], spawnedPid: pid_t) {
        lock.lock()
        let regex = compiledReadinessRegex
        let stillSamePid = (activePid == spawnedPid) && !wasStoppedManually
        lock.unlock()

        guard let regex, stillSamePid else { return }

        for entry in entries {
            let text = entry.plainText
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            if regex.firstMatch(in: text, options: [], range: range) != nil {
                DispatchQueue.main.async { [weak self] in
                    self?.markSessionReady(for: spawnedPid)
                }
                return
            }
        }
    }

    private func markSessionReady(for spawnedPid: pid_t) {
        guard state == .starting, pid == spawnedPid else { return }
        cancelReadinessWatcher()
        lock.lock()
        runningSince = Date()
        lock.unlock()
        state = .running
        onReady?(project)
    }

    private func isHarmlessZshTTYNotice(_ line: String) -> Bool {
        line.contains("can't set tty pgrp") || line.contains("no job control in this shell")
    }

    private func shouldSuppressBlankLine(_ plainText: String) -> Bool {
        if plainText.trimmingCharacters(in: .whitespaces).isEmpty {
            consecutiveBlankLines += 1
            return consecutiveBlankLines > 1
        } else {
            consecutiveBlankLines = 0
            return false
        }
    }

    private func appendLogLines(_ newLines: [String]) {
        let projectID = project.id
        let now = Date()
        var entries: [LogEntry] = []
        lock.lock()
        for line in newLines {
            let parsed = ANSILogParser.parseLine(line)
            if !parsed.plainText.trimmingCharacters(in: .whitespaces).isEmpty {
                consecutiveBlankLines = 0
            }
            let entryID = nextLogID
            nextLogID += 1
            entries.append(LogEntry(
                id: entryID,
                timestamp: now,
                projectID: projectID,
                plainText: parsed.plainText,
                segments: parsed.segments,
                severity: parsed.severity
            ))
        }
        lock.unlock()
        appendParsedEntries(entries)
    }

    private func appendParsedEntries(_ newEntries: [LogEntry]) {
        logEntries.append(contentsOf: newEntries)
        logs.append(contentsOf: newEntries.map(\.plainText))
        if logEntries.count > Self.maxLogLines {
            let overflow = logEntries.count - Self.maxLogLines
            logEntries.removeFirst(overflow)
            logs.removeFirst(min(overflow, logs.count))
            logBaseIndex += overflow
        }
    }

    private func startReadinessWatcher(for spawnedPid: pid_t) {
        cancelReadinessWatcher()

        let probe = project.readinessProbe
        switch probe.kind {
        case .logRegex:
            let pattern = probe.logPattern.trimmingCharacters(in: .whitespacesAndNewlines)
            if !pattern.isEmpty, compiledReadinessRegex != nil {
                // Readiness will be triggered by `inspectLogEntriesForReadinessRegex`
                return
            }
            // Fall through to TCP/timer fallback when pattern is empty or invalid
            startTCPOrDelayReadinessWatcher(for: spawnedPid)

        case .http:
            startHTTPReadinessWatcher(for: spawnedPid, probe: probe)

        case .tcpPort:
            startTCPOrDelayReadinessWatcher(for: spawnedPid)
        }
    }

    private func startHTTPReadinessWatcher(for spawnedPid: pid_t, probe: ReadinessProbe) {
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        var attempts = 0
        let maxAttempts = 240 // 2 minutes at 0.5s intervals

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 1.5
        config.timeoutIntervalForResource = 2.0
        let urlSession = URLSession(configuration: config)

        timer.schedule(deadline: .now() + 0.5, repeating: 0.5)
        timer.setEventHandler { [weak self] in
            guard let self else {
                timer.cancel()
                urlSession.invalidateAndCancel()
                return
            }
            attempts += 1
            self.lock.lock()
            let stillSamePid = (self.activePid == spawnedPid) && !self.wasStoppedManually
            let alreadyInFlight = self.isHTTPProbeInFlight
            if stillSamePid && !alreadyInFlight {
                self.isHTTPProbeInFlight = true
            }
            self.lock.unlock()

            guard stillSamePid else {
                timer.cancel()
                urlSession.invalidateAndCancel()
                return
            }
            guard !alreadyInFlight else { return }

            let activePort = self.detectedPort ?? self.project.port
            guard let targetURL = probe.resolvedHTTPURL(activePort: activePort) else {
                self.lock.lock()
                self.isHTTPProbeInFlight = false
                self.lock.unlock()
                if attempts >= maxAttempts {
                    timer.cancel()
                    urlSession.invalidateAndCancel()
                }
                return
            }

            var request = URLRequest(url: targetURL)
            request.httpMethod = "GET"
            request.cachePolicy = .reloadIgnoringLocalCacheData

            urlSession.dataTask(with: request) { [weak self] _, response, _ in
                guard let self else { return }
                self.lock.lock()
                self.isHTTPProbeInFlight = false
                let stillActive = (self.activePid == spawnedPid) && !self.wasStoppedManually
                self.lock.unlock()

                guard stillActive else { return }
                if let http = response as? HTTPURLResponse,
                   (probe.expectedStatusMin...probe.expectedStatusMax).contains(http.statusCode) {
                    timer.cancel()
                    urlSession.invalidateAndCancel()
                    DispatchQueue.main.async {
                        self.markSessionReady(for: spawnedPid)
                    }
                } else if attempts >= maxAttempts {
                    timer.cancel()
                    urlSession.invalidateAndCancel()
                }
            }.resume()
        }

        lock.lock()
        readinessTimer = timer
        lock.unlock()
        timer.resume()
    }

    private func startTCPOrDelayReadinessWatcher(for spawnedPid: pid_t) {
        if let port = project.port {
            let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
            var attempts = 0
            let maxAttempts = 240 // 2 menit tiap 0,5 detik
            timer.schedule(deadline: .now() + 0.5, repeating: 0.5)
            timer.setEventHandler { [weak self] in
                guard let self else {
                    timer.cancel()
                    return
                }
                attempts += 1
                self.lock.lock()
                let stillSamePid = (self.activePid == spawnedPid) && !self.wasStoppedManually
                self.lock.unlock()

                guard stillSamePid else {
                    timer.cancel()
                    return
                }

                if PortChecker.isPortListening(port) {
                    timer.cancel()
                    DispatchQueue.main.async {
                        self.markSessionReady(for: spawnedPid)
                    }
                } else if attempts >= maxAttempts {
                    timer.cancel()
                }
            }
            lock.lock()
            readinessTimer = timer
            lock.unlock()
            timer.resume()
        } else {
            let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
            timer.schedule(deadline: .now() + 1.0)
            timer.setEventHandler { [weak self] in
                guard let self else { return }
                timer.cancel()
                self.lock.lock()
                let stillSamePid = (self.activePid == spawnedPid) && !self.wasStoppedManually
                self.lock.unlock()

                guard stillSamePid else { return }
                DispatchQueue.main.async {
                    self.markSessionReady(for: spawnedPid)
                }
            }
            lock.lock()
            readinessTimer = timer
            lock.unlock()
            timer.resume()
        }
    }

    private func cancelReadinessWatcher() {
        lock.lock()
        let timer = readinessTimer
        readinessTimer = nil
        let mTimer = monitorTimer
        monitorTimer = nil
        lock.unlock()
        timer?.cancel()
        mTimer?.cancel()
    }

    private func startExitWatcher(for spawnedPid: pid_t, pipeEOFGroup: DispatchGroup, ptySource: DispatchSourceRead? = nil) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var status: Int32 = 0
            while true {
                let waited = Darwin.waitpid(spawnedPid, &status, 0)
                if waited == -1 && errno == EINTR {
                    continue
                }
                break
            }

            // Tunggu hingga seluruh output PTY/pipe selesai dibaca sebelum status final berubah
            if pipeEOFGroup.wait(timeout: .now() + 1.0) == .timedOut {
                ptySource?.cancel()
            }

            guard let self else { return }
            self.cancelReadinessWatcher()

            let isNormalExit = (status & 0x7f) == 0
            let exitCode: Int32
            if isNormalExit {
                exitCode = (status >> 8) & 0xff
            } else {
                let signal = status & 0x7f
                exitCode = 128 + signal
            }

            self.lock.lock()
            let stoppedManually = self.wasStoppedManually
            let startedRunningAt = self.runningSince
            self.runningSince = nil
            if self.activePid == spawnedPid {
                self.activePid = nil
            }
            let policy = self.project.autoRestart
            var scheduledAttempt: (attempt: Int, maxRetries: Int, delay: Double)?
            if !stoppedManually && !(isNormalExit && exitCode == 0) && policy.isEnabled {
                if let startedRunningAt, Date().timeIntervalSince(startedRunningAt) >= policy.stableResetSeconds {
                    self.restartAttemptCount = 0
                }
                if self.restartAttemptCount < policy.maxRetries {
                    self.restartAttemptCount += 1
                    let attempt = self.restartAttemptCount
                    let delay = policy.delay(forAttempt: attempt)
                    scheduledAttempt = (attempt, policy.maxRetries, delay)
                }
            } else {
                self.restartAttemptCount = 0
            }
            self.lock.unlock()

            self.onPIDExited?(self.project.id, spawnedPid)

            if let retry = scheduledAttempt {
                let workItem = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.lock.lock()
                    let cancelled = self.wasStoppedManually
                    self.restartBackoffWorkItem = nil
                    self.lock.unlock()
                    guard !cancelled else { return }
                    self.startInternal(forceIgnorePortConflict: false, isAutoRestartAttempt: true)
                }
                self.lock.lock()
                self.restartBackoffWorkItem?.cancel()
                self.restartBackoffWorkItem = workItem
                self.lock.unlock()

                DispatchQueue.main.async {
                    if self.pid == spawnedPid {
                        self.pid = nil
                        self.detectedPort = nil
                    }
                    self.state = .restarting(
                        attempt: retry.attempt,
                        maxAttempts: retry.maxRetries,
                        lastExitCode: exitCode
                    )
                    self.appendLogLines([
                        String(
                            format: "[Khairun] Process exited with code %d. Auto-restarting in %.1fs (attempt %d/%d)…",
                            exitCode,
                            retry.delay,
                            retry.attempt,
                            retry.maxRetries
                        )
                    ])
                }
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + retry.delay, execute: workItem)
                return
            }

            DispatchQueue.main.async {
                if self.pid == spawnedPid {
                    self.pid = nil
                    self.detectedPort = nil
                }
                if stoppedManually || (isNormalExit && exitCode == 0) {
                    self.state = .stopped
                } else {
                    self.state = .crashed(exitCode)
                    self.onCrash?(self.project, exitCode)
                }
            }
        }
    }

    private func terminateProcessGroup(pid targetPid: pid_t, gracePeriod: TimeInterval) {
        if Darwin.killpg(targetPid, SIGTERM) != 0 && errno == ESRCH {
            _ = Darwin.kill(targetPid, SIGTERM)
        }

        let deadline = Date().addingTimeInterval(gracePeriod)
        while Date() < deadline {
            if !isTrackedPidActive(targetPid) {
                return
            }
            Thread.sleep(forTimeInterval: 0.05)
        }

        if Darwin.killpg(targetPid, SIGKILL) != 0 && errno == ESRCH {
            _ = Darwin.kill(targetPid, SIGKILL)
        }

        let killDeadline = Date().addingTimeInterval(0.5)
        while Date() < killDeadline {
            if !isTrackedPidActive(targetPid) {
                return
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
    }

    private func isTrackedPidActive(_ targetPid: pid_t) -> Bool {
        lock.lock()
        let stillTracked = (activePid == targetPid)
        lock.unlock()
        return stillTracked && isProcessAlive(targetPid)
    }

    private func isProcessAlive(_ targetPid: pid_t) -> Bool {
        Darwin.kill(targetPid, 0) == 0 || errno != ESRCH
    }
}
