import Combine
import Darwin
import Foundation

/// Pengelola terpusat untuk semua `RunnerSession`, deteksi proses yatim, dan notifikasi.
final class ProcessManager: ObservableObject {
    static let shared = ProcessManager()

    struct GroupPortConflict: Identifiable {
        let project: Project
        let session: RunnerSession
        let conflict: PortConflict
        var id: UUID { project.id }
    }

    private(set) var sessions: [UUID: RunnerSession] = [:]
    @Published private(set) var detectedOrphans: [TrackedProcess] = []
    @Published private(set) var sessionMetrics: [UUID: ProcessResourceMetrics] = [:]

    let pidRegistry: PIDRegistry
    var onProjectReady: ((Project) -> Void)?
    var onProjectStopped: ((UUID) -> Void)?
    private var sessionCancellables: [UUID: AnyCancellable] = [:]
    private var groupOrchestrations: [UUID: GroupStartOrchestration] = [:]
    private let metricsSampler = ProcessMetricsSampler()
    private var metricsTimer: DispatchSourceTimer?
    private var metricsObserverCount: Int = 0

    var totalActiveMetrics: ProcessResourceMetrics {
        var totalCPU = 0.0
        var totalMem: UInt64 = 0
        var totalProcs = 0
        for (id, metrics) in sessionMetrics {
            guard let session = sessions[id], session.state.isActive else { continue }
            totalCPU += metrics.cpuPercent
            totalMem &+= metrics.memoryBytes
            totalProcs += metrics.processCount
        }
        return ProcessResourceMetrics(cpuPercent: totalCPU, memoryBytes: totalMem, processCount: totalProcs)
    }

    func metrics(for projectID: UUID) -> ProcessResourceMetrics? {
        guard let session = sessions[projectID], session.pid != nil else { return nil }
        return sessionMetrics[projectID]
    }

    func beginMetricsObservation() {
        metricsObserverCount += 1
        updateMetricsTimerState()
    }

    func endMetricsObservation() {
        metricsObserverCount = max(0, metricsObserverCount - 1)
        updateMetricsTimerState()
    }

    private func updateMetricsTimerState() {
        let hasLivePID = sessions.values.contains { $0.pid != nil }
        if metricsObserverCount > 0 && hasLivePID {
            startMetricsTimerIfNeeded()
        } else {
            stopMetricsTimer()
            if !hasLivePID && !sessionMetrics.isEmpty {
                sessionMetrics.removeAll()
            }
        }
    }

    private func startMetricsTimerIfNeeded() {
        guard metricsTimer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        timer.schedule(deadline: .now() + 0.4, repeating: 2.0)
        timer.setEventHandler { [weak self] in
            self?.sampleAllActiveSessions()
        }
        metricsTimer = timer
        timer.resume()
    }

    private func stopMetricsTimer() {
        metricsTimer?.cancel()
        metricsTimer = nil
    }

    private func sampleAllActiveSessions() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let activePairs: [(UUID, pid_t)] = self.sessions.compactMap { id, session in
                guard let pid = session.pid else { return nil }
                return (id, pid)
            }
            guard !activePairs.isEmpty else {
                self.stopMetricsTimer()
                if !self.sessionMetrics.isEmpty {
                    self.sessionMetrics.removeAll()
                }
                return
            }

            DispatchQueue.global(qos: .utility).async { [weak self] in
                guard let self else { return }
                var nextMetrics: [UUID: ProcessResourceMetrics] = [:]
                var activePGIDs = Set<pid_t>()
                for (id, pid) in activePairs {
                    activePGIDs.insert(pid)
                    let sample = self.metricsSampler.sample(pgid: pid)
                    if sample.processCount > 0 {
                        nextMetrics[id] = sample
                    }
                }
                self.metricsSampler.pruneHistory(keeping: activePGIDs)
                DispatchQueue.main.async {
                    self.sessionMetrics = nextMetrics
                }
            }
        }
    }

    private final class GroupStartOrchestration {
        let token = UUID()
        var pendingIDs: Set<UUID>
        var cancellables: [AnyCancellable] = []
        var workItems: [DispatchWorkItem] = []

        init(pendingIDs: Set<UUID>) {
            self.pendingIDs = pendingIDs
        }

        func cancel() {
            cancellables.forEach { $0.cancel() }
            cancellables.removeAll()
            workItems.forEach { $0.cancel() }
            workItems.removeAll()
            pendingIDs.removeAll()
        }
    }

    init(pidRegistry: PIDRegistry = PIDRegistry()) {
        self.pidRegistry = pidRegistry
    }

    func session(for project: Project) -> RunnerSession {
        if let existing = sessions[project.id] {
            existing.project = project
            return existing
        }
        let session = RunnerSession(project: project)
        wireCallbacks(for: session)
        sessions[project.id] = session
        let stateChanges = session.$state
            .dropFirst()
            .removeDuplicates()
            .map { [weak self] newState -> Void in
                if case .stopped = newState {
                    self?.onProjectStopped?(project.id)
                } else if case .crashed = newState {
                    self?.onProjectStopped?(project.id)
                }
            }
        let conflictChanges = session.$portConflict
            .dropFirst()
            .removeDuplicates()
            .map { _ in () }
        sessionCancellables[project.id] = Publishers.Merge(stateChanges, conflictChanges)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateMetricsTimerState()
                self?.objectWillChange.send()
            }
        return session
    }

    func removeSession(for projectID: UUID) {
        if let session = sessions[projectID], session.state.isActive {
            session.stopSync()
        }
        onProjectStopped?(projectID)
        pidRegistry.unregister(projectID: projectID)
        sessionCancellables.removeValue(forKey: projectID)
        sessions.removeValue(forKey: projectID)
    }

    func stopAll() {
        for orchestration in groupOrchestrations.values {
            orchestration.cancel()
        }
        groupOrchestrations.removeAll()

        for session in sessions.values where session.state.isActive {
            session.stop()
        }
    }

    func startGroup(_ group: ProjectGroup, projects: [Project]) {
        cancelGroupOrchestration(for: group.id)

        let projectMap = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0) })
        let delay = max(0.0, group.startDelaySeconds)
        let edges = group.validConnections()

        if edges.isEmpty || hasCycle(in: group.projectIDs, edges: edges) {
            startGroupByLevels(group, projectMap: projectMap, delay: delay)
            return
        }

        var orderedIDs: [UUID] = []
        var seen = Set<UUID>()
        for id in group.projectIDs where projectMap[id] != nil && seen.insert(id).inserted {
            orderedIDs.append(id)
        }
        guard !orderedIDs.isEmpty else { return }

        var dependencies: [UUID: Set<UUID>] = [:]
        var dependents: [UUID: Set<UUID>] = [:]
        for edge in edges where projectMap[edge.fromProjectID] != nil && projectMap[edge.toProjectID] != nil {
            dependencies[edge.toProjectID, default: []].insert(edge.fromProjectID)
            dependents[edge.fromProjectID, default: []].insert(edge.toProjectID)
        }

        let rootIDs = orderedIDs.filter { dependencies[$0, default: []].isEmpty }
        let waitingIDs = orderedIDs.filter { !dependencies[$0, default: []].isEmpty }

        for id in rootIDs {
            if let project = projectMap[id] {
                let s = session(for: project)
                if !s.state.isActive {
                    s.start()
                }
            }
        }

        guard !waitingIDs.isEmpty else { return }

        let orchestration = GroupStartOrchestration(pendingIDs: Set(waitingIDs))
        groupOrchestrations[group.id] = orchestration
        let token = orchestration.token

        let evaluateReadyNodes: () -> Void = { [weak self] in
            guard let self,
                  let active = self.groupOrchestrations[group.id],
                  active.token == token else { return }

            let readyIDs = orderedIDs.filter { id in
                guard active.pendingIDs.contains(id) else { return false }
                let deps = dependencies[id, default: []]
                return deps.allSatisfy { depID in
                    guard let depProject = projectMap[depID] else { return false }
                    return self.session(for: depProject).state == .running
                }
            }

            for id in readyIDs {
                active.pendingIDs.remove(id)
                guard let project = projectMap[id] else { continue }
                self.scheduleProjectStart(project, delay: delay, orchestration: active, groupID: group.id)
            }

            if active.pendingIDs.isEmpty && active.workItems.isEmpty {
                self.cancelGroupOrchestration(for: group.id)
            }
        }

        for id in orderedIDs {
            guard let project = projectMap[id] else { continue }
            let s = session(for: project)
            let cancellable = s.$state
                .dropFirst()
                .removeDuplicates()
                .receive(on: DispatchQueue.main)
                .sink { [weak self] newState in
                    guard let self,
                          let active = self.groupOrchestrations[group.id],
                          active.token == token else { return }

                    switch newState {
                    case .running:
                        evaluateReadyNodes()
                    case .crashed, .stopped:
                        self.cancelDownstream(from: id, dependents: dependents, orchestration: active)
                        if active.pendingIDs.isEmpty && active.workItems.isEmpty {
                            self.cancelGroupOrchestration(for: group.id)
                        }
                    case .starting, .restarting:
                        break
                    }
                }
            orchestration.cancellables.append(cancellable)
        }

        // Tangani kasus ketika node upstream sudah berstatus .running sebelum Start Group ditekan.
        evaluateReadyNodes()
    }

    private func startGroupByLevels(_ group: ProjectGroup, projectMap: [UUID: Project], delay: Double) {
        let levels = group.executionLevels()
        let orchestration = GroupStartOrchestration(pendingIDs: [])
        groupOrchestrations[group.id] = orchestration
        let token = orchestration.token

        for (levelIndex, levelIDs) in levels.enumerated() {
            let levelProjects = levelIDs.compactMap { projectMap[$0] }
            guard !levelProjects.isEmpty else { continue }

            let offset = Double(levelIndex) * delay
            let startWave = { [weak self] in
                guard let self else { return }
                for project in levelProjects {
                    let s = self.session(for: project)
                    if !s.state.isActive {
                        s.start()
                    }
                }
            }
            if offset == 0 {
                startWave()
            } else {
                let item = DispatchWorkItem { [weak self] in
                    guard let self,
                          let active = self.groupOrchestrations[group.id],
                          active.token == token else { return }
                    startWave()
                }
                orchestration.workItems.append(item)
                DispatchQueue.main.asyncAfter(deadline: .now() + offset, execute: item)
            }
        }
    }

    private func scheduleProjectStart(
        _ project: Project,
        delay: Double,
        orchestration: GroupStartOrchestration,
        groupID: UUID
    ) {
        let token = orchestration.token
        let startAction = { [weak self] in
            guard let self else { return }
            let s = self.session(for: project)
            if !s.state.isActive {
                s.start()
            }
        }

        if delay == 0 {
            startAction()
            return
        }

        var workItem: DispatchWorkItem?
        workItem = DispatchWorkItem { [weak self] in
            guard let self,
                  let active = self.groupOrchestrations[groupID],
                  active.token == token else { return }
            if let workItem {
                active.workItems.removeAll { $0 === workItem }
            }
            startAction()
            if active.pendingIDs.isEmpty && active.workItems.isEmpty {
                self.cancelGroupOrchestration(for: groupID)
            }
        }
        if let workItem {
            orchestration.workItems.append(workItem)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
        }
    }

    private func cancelDownstream(
        from failedID: UUID,
        dependents: [UUID: Set<UUID>],
        orchestration: GroupStartOrchestration
    ) {
        var queue = Array(dependents[failedID, default: []])
        var visited = Set<UUID>()
        while !queue.isEmpty {
            let current = queue.removeFirst()
            guard visited.insert(current).inserted else { continue }
            orchestration.pendingIDs.remove(current)
            queue.append(contentsOf: dependents[current, default: []])
        }
    }

    private func cancelGroupOrchestration(for groupID: UUID) {
        groupOrchestrations[groupID]?.cancel()
        groupOrchestrations.removeValue(forKey: groupID)
    }

    private func hasCycle(in projectIDs: [UUID], edges: [GroupConnection]) -> Bool {
        var orderedIDs: [UUID] = []
        var seen = Set<UUID>()
        for id in projectIDs where seen.insert(id).inserted {
            orderedIDs.append(id)
        }
        var inDegree = Dictionary(uniqueKeysWithValues: orderedIDs.map { ($0, 0) })
        var adjacency: [UUID: [UUID]] = [:]
        for edge in edges {
            adjacency[edge.fromProjectID, default: []].append(edge.toProjectID)
            inDegree[edge.toProjectID, default: 0] += 1
        }
        var queue = orderedIDs.filter { (inDegree[$0] ?? 0) == 0 }
        var visited = 0
        while !queue.isEmpty {
            let u = queue.removeFirst()
            visited += 1
            for v in adjacency[u, default: []] {
                let next = (inDegree[v] ?? 0) - 1
                inDegree[v] = next
                if next == 0 {
                    queue.append(v)
                }
            }
        }
        return visited != orderedIDs.count
    }

    func stopGroup(_ group: ProjectGroup, projects: [Project]) {
        cancelGroupOrchestration(for: group.id)
        let projectMap = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0) })
        for projectID in group.projectIDs {
            guard let project = projectMap[projectID] else { continue }
            let s = session(for: project)
            if s.state.isActive {
                s.stop()
            }
        }
    }

    func isGroupRunning(_ group: ProjectGroup, projects: [Project]) -> Bool {
        let projectMap = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0) })
        return group.projectIDs.contains { id in
            guard let project = projectMap[id] else { return false }
            return session(for: project).state.isActive
        }
    }

    func groupRunningCount(_ group: ProjectGroup, projects: [Project]) -> Int {
        let projectMap = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0) })
        var seen = Set<UUID>()
        var count = 0
        for id in group.projectIDs where seen.insert(id).inserted {
            guard let project = projectMap[id] else { continue }
            if session(for: project).state.isActive {
                count += 1
            }
        }
        return count
    }

    func groupPortConflicts(for group: ProjectGroup, projects: [Project]) -> [GroupPortConflict] {
        let projectMap = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0) })
        var seen = Set<UUID>()
        var results: [GroupPortConflict] = []
        for id in group.projectIDs where seen.insert(id).inserted {
            guard let project = projectMap[id],
                  let s = sessions[id],
                  let conflict = s.portConflict else { continue }
            results.append(GroupPortConflict(project: project, session: s, conflict: conflict))
        }
        return results
    }

    func stopAllSync() {
        for orchestration in groupOrchestrations.values {
            orchestration.cancel()
        }
        groupOrchestrations.removeAll()

        let activePids: [pid_t] = sessions.values.compactMap { session in
            session.sendTerminateSignalIfRunning()
        }
        guard !activePids.isEmpty else { return }

        let deadline = Date().addingTimeInterval(1.0)
        while Date() < deadline {
            let anyAlive = activePids.contains { pid in
                Darwin.killpg(pid, 0) == 0 || Darwin.kill(pid, 0) == 0
            }
            if !anyAlive {
                break
            }
            Thread.sleep(forTimeInterval: 0.05)
        }

        for pid in activePids {
            if Darwin.killpg(pid, SIGKILL) != 0 && errno == ESRCH {
                _ = Darwin.kill(pid, SIGKILL)
            }
        }
        for session in sessions.values {
            pidRegistry.unregister(projectID: session.project.id)
        }
    }

    // MARK: - Orphan PID Recovery

    func checkOrphanProcesses() {
        let activePids = Set(sessions.values.compactMap { $0.pid })
        let alive = pidRegistry.loadAliveProcesses(excluding: activePids)
        DispatchQueue.main.async { [weak self] in
            self?.detectedOrphans = alive
        }
    }

    func killOrphan(_ orphan: TrackedProcess) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            PIDRegistry.terminateProcessGroup(pid: orphan.pid)
            self?.pidRegistry.unregister(projectID: orphan.projectID, pid: orphan.pid)
            DispatchQueue.main.async {
                self?.detectedOrphans.removeAll { $0.pid == orphan.pid }
            }
        }
    }

    func killAllOrphans() {
        let targets = detectedOrphans
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            for orphan in targets {
                PIDRegistry.terminateProcessGroup(pid: orphan.pid)
                self?.pidRegistry.unregister(projectID: orphan.projectID, pid: orphan.pid)
            }
            DispatchQueue.main.async {
                self?.detectedOrphans.removeAll()
            }
        }
    }

    func reattachOrphans(using projects: [Project]) {
        let orphans = detectedOrphans
        for orphan in orphans {
            if let project = projects.first(where: { $0.id == orphan.projectID }) {
                let s = session(for: project)
                s.attachToExistingPID(orphan.pid)
            }
        }
        detectedOrphans.removeAll()
    }

    func dismissOrphans() {
        for orphan in detectedOrphans {
            pidRegistry.unregister(projectID: orphan.projectID, pid: orphan.pid)
        }
        detectedOrphans.removeAll()
    }

    // MARK: - Private

    private func wireCallbacks(for session: RunnerSession) {
        session.onCrash = { project, code in
            NotificationService.shared.notifyCrash(projectName: project.name, exitCode: code)
        }
        session.onReady = { [weak self] project in
            self?.onProjectReady?(project)
        }
        session.onPIDStarted = { [weak self] project, pid in
            self?.pidRegistry.register(project: project, pid: pid)
        }
        session.onPIDExited = { [weak self] projectID, pid in
            self?.pidRegistry.unregister(projectID: projectID, pid: pid)
        }
        session.isPIDOwnedByKhairun = { [weak self] candidatePid in
            guard let self else { return false }
            let pgid = PortChecker.processGroupID(for: candidatePid)
            return self.sessions.values.contains { s in
                guard let active = s.pid else { return false }
                return active == candidatePid || (pgid != nil && pgid == active)
            }
        }
    }
}
