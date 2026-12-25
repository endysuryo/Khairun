import Darwin
import Foundation

/// Menyimpan daftar PID proses aktif ke `running_pids.json` untuk pemulihan jika app crash.
final class PIDRegistry {
    let fileURL: URL
    private let lock = NSLock()

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let dir = AppStorageDirectory.defaultDirectory()
            self.fileURL = dir.appendingPathComponent("running_pids.json")
        }
    }

    func register(project: Project, pid: pid_t) {
        lock.lock()
        defer { lock.unlock() }

        var entries = loadRawLocked()
        entries.removeAll { $0.projectID == project.id || $0.pid == pid }
        entries.append(TrackedProcess(
            projectID: project.id,
            projectName: project.name,
            pid: pid,
            port: project.port
        ))
        saveRawLocked(entries)
    }

    func unregister(projectID: UUID, pid: pid_t? = nil) {
        lock.lock()
        defer { lock.unlock() }

        var entries = loadRawLocked()
        entries.removeAll { entry in
            entry.projectID == projectID || (pid != nil && entry.pid == pid)
        }
        saveRawLocked(entries)
    }

    func loadAliveProcesses(excluding activePids: Set<pid_t> = []) -> [TrackedProcess] {
        lock.lock()
        defer { lock.unlock() }

        let entries = loadRawLocked()
        let alive = entries.filter { entry in
            !activePids.contains(entry.pid) && Self.isAlive(pid: entry.pid)
        }
        if alive.count != entries.count {
            let kept = entries.filter { activePids.contains($0.pid) || Self.isAlive(pid: $0.pid) }
            saveRawLocked(kept)
        }
        return alive
    }

    static func isAlive(pid: pid_t) -> Bool {
        guard pid > 1 else { return false }
        return Darwin.kill(pid, 0) == 0 || errno == EPERM
    }

    static func terminateProcessGroup(pid: pid_t) {
        guard pid > 1 else { return }
        if Darwin.killpg(pid, SIGTERM) != 0 && errno == ESRCH {
            _ = Darwin.kill(pid, SIGTERM)
        }
        let deadline = Date().addingTimeInterval(1.5)
        while Date() < deadline {
            if !isAlive(pid: pid) {
                return
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        if Darwin.killpg(pid, SIGKILL) != 0 && errno == ESRCH {
            _ = Darwin.kill(pid, SIGKILL)
        }
    }

    private func loadRawLocked() -> [TrackedProcess] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }
        do {
            let data = try Data(contentsOf: fileURL)
            return try JSONDecoder().decode([TrackedProcess].self, from: data)
        } catch {
            return []
        }
    }

    private func saveRawLocked(_ entries: [TrackedProcess]) {
        do {
            let dir = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(entries)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // Abaikan kegagalan I/O non-kritis pada registry PID
        }
    }
}
