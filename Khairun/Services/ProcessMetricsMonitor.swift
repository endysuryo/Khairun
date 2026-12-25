import Darwin
import Foundation

/// Snapshot of CPU and resident memory usage aggregated across a process group.
struct ProcessResourceMetrics: Equatable {
    let cpuPercent: Double
    let memoryBytes: UInt64
    let processCount: Int

    static let zero = ProcessResourceMetrics(cpuPercent: 0, memoryBytes: 0, processCount: 0)

    var formattedCPU: String {
        if cpuPercent >= 100 {
            return String(format: "%.0f%%", cpuPercent)
        }
        return String(format: "%.1f%%", cpuPercent)
    }

    var formattedMemory: String {
        let megabytes = Double(memoryBytes) / (1024.0 * 1024.0)
        if megabytes >= 1024.0 {
            return String(format: "%.2f GB", megabytes / 1024.0)
        }
        if megabytes >= 10.0 {
            return String(format: "%.0f MB", megabytes)
        }
        return String(format: "%.1f MB", megabytes)
    }
}

/// Native macOS `libproc`-based resource sampler that aggregates CPU and RAM
/// across an entire process group (`pgid`) without spawning `ps` subprocesses.
final class ProcessMetricsSampler {
    private struct PreviousSample {
        let timestamp: TimeInterval
        let totalCPUNanos: UInt64
    }

    private let lock = NSLock()
    private var previousSamples: [pid_t: PreviousSample] = [:]
    private let timebaseNumer: UInt64
    private let timebaseDenom: UInt64

    init() {
        var info = mach_timebase_info_data_t(numer: 1, denom: 1)
        mach_timebase_info(&info)
        self.timebaseNumer = UInt64(max(1, info.numer))
        self.timebaseDenom = UInt64(max(1, info.denom))
    }

    /// Samples all processes belonging to process group `pgid`.
    func sample(pgid: pid_t) -> ProcessResourceMetrics {
        guard pgid > 0 else { return .zero }

        let pids = Self.pidsInProcessGroup(pgid)
        guard !pids.isEmpty else {
            clearHistory(for: pgid)
            return .zero
        }

        var totalMemoryBytes: UInt64 = 0
        var totalCPUTicks: UInt64 = 0
        var aliveCount = 0

        let taskInfoSize = Int32(MemoryLayout<proc_taskinfo>.stride)
        for pid in pids {
            var taskInfo = proc_taskinfo()
            let result = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &taskInfo, taskInfoSize)
            guard result == taskInfoSize else { continue }
            aliveCount += 1
            totalMemoryBytes &+= taskInfo.pti_resident_size
            totalCPUTicks &+= taskInfo.pti_total_user &+ taskInfo.pti_total_system
        }

        guard aliveCount > 0 else {
            clearHistory(for: pgid)
            return .zero
        }

        let totalCPUNanos = machTicksToNanos(totalCPUTicks)
        let now = ProcessInfo.processInfo.systemUptime
        var cpuPercent = 0.0

        lock.lock()
        if let prev = previousSamples[pgid] {
            let wallDeltaSec = now - prev.timestamp
            if wallDeltaSec > 0.05 && totalCPUNanos >= prev.totalCPUNanos {
                let cpuDeltaNanos = Double(totalCPUNanos - prev.totalCPUNanos)
                let wallDeltaNanos = wallDeltaSec * 1_000_000_000.0
                cpuPercent = max(0.0, (cpuDeltaNanos / wallDeltaNanos) * 100.0)
            }
        }
        previousSamples[pgid] = PreviousSample(timestamp: now, totalCPUNanos: totalCPUNanos)
        lock.unlock()

        return ProcessResourceMetrics(
            cpuPercent: cpuPercent,
            memoryBytes: totalMemoryBytes,
            processCount: aliveCount
        )
    }

    func clearHistory(for pgid: pid_t) {
        lock.lock()
        previousSamples.removeValue(forKey: pgid)
        lock.unlock()
    }

    func pruneHistory(keeping activePGIDs: Set<pid_t>) {
        lock.lock()
        previousSamples = previousSamples.filter { activePGIDs.contains($0.key) }
        lock.unlock()
    }

    private func machTicksToNanos(_ ticks: UInt64) -> UInt64 {
        let (high, low) = ticks.multipliedFullWidth(by: timebaseNumer)
        if high == 0 {
            return low / timebaseDenom
        }
        return (ticks / timebaseDenom) &* timebaseNumer
    }

    /// Enumerates all PIDs currently belonging to process group `pgid`.
    static func pidsInProcessGroup(_ pgid: pid_t) -> [pid_t] {
        guard pgid > 0 else { return [] }

        let estimatedBytes = proc_listpids(UInt32(PROC_PGRP_ONLY), UInt32(pgid), nil, 0)
        var result: [pid_t] = []
        var seen = Set<pid_t>()

        if estimatedBytes > 0 {
            let capacity = max(16, Int(estimatedBytes) / MemoryLayout<pid_t>.stride + 8)
            var buffer = [pid_t](repeating: 0, count: capacity)
            let actualBytes = proc_listpids(
                UInt32(PROC_PGRP_ONLY),
                UInt32(pgid),
                &buffer,
                Int32(buffer.count * MemoryLayout<pid_t>.stride)
            )
            if actualBytes > 0 {
                let count = Int(actualBytes) / MemoryLayout<pid_t>.stride
                for i in 0..<min(count, buffer.count) {
                    let pid = buffer[i]
                    if pid > 0 && seen.insert(pid).inserted {
                        result.append(pid)
                    }
                }
            }
        }

        // Always include pgid itself if alive and not yet present
        if (Darwin.kill(pgid, 0) == 0 || errno != ESRCH), seen.insert(pgid).inserted {
            result.append(pgid)
        }
        return result
    }
}
