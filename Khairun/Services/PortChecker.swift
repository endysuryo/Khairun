import Darwin
import Foundation

/// Utilitas pemeriksaan port TCP dan proses terkait.
enum PortChecker {
    static func pidsListening(on port: Int) -> [pid_t] {
        guard (1...65535).contains(port) else { return [] }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-nP", "-iTCP:\(port)", "-sTCP:LISTEN", "-t"]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard let output = String(data: data, encoding: .utf8) else { return [] }
            var pids: [pid_t] = []
            var seen = Set<pid_t>()
            for line in output.split(whereSeparator: \.isNewline) {
                if let pid = pid_t(line.trimmingCharacters(in: .whitespaces)), seen.insert(pid).inserted {
                    pids.append(pid)
                }
            }
            return pids
        } catch {
            return []
        }
    }

    static func pidListening(on port: Int) -> pid_t? {
        pidsListening(on: port).first
    }

    /// Checks whether `port` is currently listened on by a process belonging to `pgid`
    /// (matching PID, process group ID, or parent-PID ancestry).
    static func isPort(_ port: Int, ownedByProcessGroup pgid: pid_t) -> Bool {
        guard pgid > 0 else { return false }
        let listeners = pidsListening(on: port)
        guard !listeners.isEmpty else { return false }

        for pid in listeners {
            if pid == pgid || Darwin.getpgid(pid) == pgid {
                return true
            }
            if isDescendant(pid: pid, of: pgid) {
                return true
            }
        }
        return false
    }

    private static func isDescendant(pid: pid_t, of ancestorPid: pid_t, maxDepth: Int = 12) -> Bool {
        var current = pid
        for _ in 0..<maxDepth {
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
            let ret = proc_pidinfo(current, PROC_PIDTBSDINFO, 0, &info, size)
            guard ret == size else { return false }
            let parent = pid_t(info.pbi_ppid)
            if parent <= 1 || parent == current {
                return false
            }
            if parent == ancestorPid || Darwin.getpgid(parent) == ancestorPid {
                return true
            }
            current = parent
        }
        return false
    }

    private static let localPortRegexes: [NSRegularExpression] = {
        let patterns = [
            #"https?://(?:localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1\]|\[::\]):(\d{2,5})\b"#,
            #"(?:https?|exp|exps|ws|wss)://(?:\d{1,3}\.){3}\d{1,3}:(\d{2,5})\b"#,
            #"(?:localhost|127\.0\.0\.1|0\.0\.0\.0|\[::1\]):(\d{2,5})\b"#,
            #"(?i)(?:listening on|running on|started on|server on|serving on|serving http on|bound to|on port)\s+(?:(?:https?://)?[^:\s]+:|port\s+)?(\d{2,5})\b"#
        ]
        return patterns.compactMap { try? NSRegularExpression(pattern: $0) }
    }()

    /// Extracts candidate local TCP ports from a single plain-text log line.
    static func extractCandidateLocalPorts(from line: String) -> [Int] {
        guard !line.isEmpty else { return [] }
        var candidates = [line]
        if line.contains("%"), let decoded = line.removingPercentEncoding, decoded != line {
            candidates.append(decoded)
        }
        var ports: [Int] = []
        var seen = Set<Int>()

        for candidate in candidates {
            let fullRange = NSRange(candidate.startIndex..<candidate.endIndex, in: candidate)
            for regex in localPortRegexes {
                let matches = regex.matches(in: candidate, options: [], range: fullRange)
                for match in matches where match.numberOfRanges >= 2 {
                    guard let portRange = Range(match.range(at: 1), in: candidate),
                          let port = Int(candidate[portRange]),
                          (1...65535).contains(port),
                          seen.insert(port).inserted else {
                        continue
                    }
                    ports.append(port)
                }
            }
        }
        return ports
    }

    static func isPortListening(_ port: Int) -> Bool {
        pidListening(on: port) != nil
    }

    /// Probes local IPv4 (`127.0.0.1`) and IPv6 (`[::1]`) loopback sockets to pick the host
    /// that actually accepts connections on `port`. Crucial for servers like Vite/Node that
    /// often bind exclusively to `[::1]` on macOS.
    static func preferredLoopbackHost(for port: Int, timeoutMilliseconds: Int32 = 200) -> String {
        guard (1...65535).contains(port) else { return "127.0.0.1" }
        if canConnectIPv4Loopback(port: UInt16(port), timeoutMilliseconds: timeoutMilliseconds) {
            return "127.0.0.1"
        }
        if canConnectIPv6Loopback(port: UInt16(port), timeoutMilliseconds: timeoutMilliseconds) {
            return "[::1]"
        }
        return "127.0.0.1"
    }

    private static func canConnectIPv4Loopback(port: UInt16, timeoutMilliseconds: Int32) -> Bool {
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        return withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                canConnectSocket(
                    family: AF_INET,
                    address: sockPtr,
                    length: socklen_t(MemoryLayout<sockaddr_in>.size),
                    timeoutMilliseconds: timeoutMilliseconds
                )
            }
        }
    }

    private static func canConnectIPv6Loopback(port: UInt16, timeoutMilliseconds: Int32) -> Bool {
        var addr = sockaddr_in6()
        addr.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        addr.sin6_family = sa_family_t(AF_INET6)
        addr.sin6_port = port.bigEndian
        addr.sin6_addr = in6addr_loopback

        return withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                canConnectSocket(
                    family: AF_INET6,
                    address: sockPtr,
                    length: socklen_t(MemoryLayout<sockaddr_in6>.size),
                    timeoutMilliseconds: timeoutMilliseconds
                )
            }
        }
    }

    private static func canConnectSocket(
        family: Int32,
        address: UnsafePointer<sockaddr>,
        length: socklen_t,
        timeoutMilliseconds: Int32
    ) -> Bool {
        let fd = Darwin.socket(family, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { Darwin.close(fd) }

        let flags = Darwin.fcntl(fd, F_GETFL, 0)
        guard flags >= 0, Darwin.fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0 else {
            return false
        }

        let res = Darwin.connect(fd, address, length)
        if res == 0 {
            return true
        }
        guard errno == EINPROGRESS else {
            return false
        }

        var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        let pollRes = Darwin.poll(&pfd, 1, timeoutMilliseconds)
        guard pollRes > 0 else { return false }

        var sockErr: Int32 = 0
        var errLen = socklen_t(MemoryLayout<Int32>.size)
        guard Darwin.getsockopt(fd, SOL_SOCKET, SO_ERROR, &sockErr, &errLen) == 0 else {
            return false
        }
        return sockErr == 0
    }

    static func processName(for pid: pid_t) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-p", "\(pid)", "-o", "comm="]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard let raw = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                !raw.isEmpty else {
                return nil
            }
            return URL(fileURLWithPath: raw).lastPathComponent
        } catch {
            return nil
        }
    }

    static func processGroupID(for pid: pid_t) -> pid_t? {
        let pgid = Darwin.getpgid(pid)
        return pgid > 0 ? pgid : nil
    }

    @discardableResult
    static func killExternalProcess(pid: pid_t, timeout: TimeInterval = 2.0) -> Bool {
        guard pid > 1 else { return false }
        if Darwin.kill(pid, SIGTERM) != 0 {
            return errno == ESRCH
        }

        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if Darwin.kill(pid, 0) != 0 && errno == ESRCH {
                return true
            }
            Thread.sleep(forTimeInterval: 0.05)
        }

        _ = Darwin.kill(pid, SIGKILL)
        Thread.sleep(forTimeInterval: 0.1)
        return Darwin.kill(pid, 0) != 0
    }
}
