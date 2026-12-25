import Foundation

/// Posisi node project (koordinat top-left) di kanvas graph grup.
struct GroupNodePosition: Codable, Hashable {
    var x: Double
    var y: Double
}

/// Koneksi ketergantungan terarah antar dua project di dalam grup (`fromProjectID` -> `toProjectID`).
struct GroupConnection: Identifiable, Codable, Hashable {
    var id: UUID
    var fromProjectID: UUID
    var toProjectID: UUID

    init(id: UUID = UUID(), fromProjectID: UUID, toProjectID: UUID) {
        self.id = id
        self.fromProjectID = fromProjectID
        self.toProjectID = toProjectID
    }
}

/// Grup/profil untuk menjalankan atau menghentikan beberapa project sekaligus.
struct ProjectGroup: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var projectIDs: [UUID]
    var startDelaySeconds: Double
    var connections: [GroupConnection]
    var nodePositions: [String: GroupNodePosition]
    var customIcon: CustomIcon?

    init(
        id: UUID = UUID(),
        name: String,
        projectIDs: [UUID] = [],
        startDelaySeconds: Double = 0.0,
        connections: [GroupConnection] = [],
        nodePositions: [String: GroupNodePosition] = [:],
        customIcon: CustomIcon? = nil
    ) {
        self.id = id
        self.name = name
        self.projectIDs = projectIDs
        self.startDelaySeconds = startDelaySeconds
        self.connections = connections
        self.nodePositions = nodePositions
        self.customIcon = customIcon
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case projectIDs
        case startDelaySeconds
        case connections
        case nodePositions
        case customIcon
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decode(String.self, forKey: .name)
        projectIDs = try container.decodeIfPresent([UUID].self, forKey: .projectIDs) ?? []
        startDelaySeconds = try container.decodeIfPresent(Double.self, forKey: .startDelaySeconds) ?? 0.0
        connections = try container.decodeIfPresent([GroupConnection].self, forKey: .connections) ?? []
        nodePositions = try container.decodeIfPresent([String: GroupNodePosition].self, forKey: .nodePositions) ?? [:]
        customIcon = try container.decodeIfPresent(CustomIcon.self, forKey: .customIcon)
    }

    // MARK: - Graph Helpers

    func position(for projectID: UUID) -> GroupNodePosition? {
        nodePositions[projectID.uuidString]
    }

    mutating func setPosition(_ position: GroupNodePosition, for projectID: UUID) {
        nodePositions[projectID.uuidString] = position
    }

    /// Mengembalikan koneksi yang kedua ujungnya masih terdaftar dalam `projectIDs`, tanpa self-loop atau duplikat.
    func validConnections() -> [GroupConnection] {
        let memberSet = Set(projectIDs)
        var seenPairs = Set<String>()
        var result: [GroupConnection] = []

        for conn in connections {
            guard conn.fromProjectID != conn.toProjectID,
                  memberSet.contains(conn.fromProjectID),
                  memberSet.contains(conn.toProjectID) else {
                continue
            }
            let pairKey = "\(conn.fromProjectID.uuidString)->\(conn.toProjectID.uuidString)"
            if seenPairs.insert(pairKey).inserted {
                result.append(conn)
            }
        }
        return result
    }

    /// Mengecek apakah menambahkan edge `sourceID -> targetID` akan membentuk cycle pada DAG.
    func wouldCreateCycle(from sourceID: UUID, to targetID: UUID) -> Bool {
        if sourceID == targetID {
            return true
        }

        var adjacency: [UUID: [UUID]] = [:]
        for edge in validConnections() {
            adjacency[edge.fromProjectID, default: []].append(edge.toProjectID)
        }

        var visited = Set<UUID>()
        var queue: [UUID] = [targetID]
        visited.insert(targetID)

        while !queue.isEmpty {
            let current = queue.removeFirst()
            if current == sourceID {
                return true
            }
            for neighbor in adjacency[current, default: []] where visited.insert(neighbor).inserted {
                queue.append(neighbor)
            }
        }
        return false
    }

    /// Memvalidasi apakah koneksi baru `sourceID -> targetID` boleh ditambahkan.
    func canAddConnection(from sourceID: UUID, to targetID: UUID) -> Bool {
        let memberSet = Set(projectIDs)
        guard sourceID != targetID,
              memberSet.contains(sourceID),
              memberSet.contains(targetID) else {
            return false
        }

        let alreadyExists = validConnections().contains {
            $0.fromProjectID == sourceID && $0.toProjectID == targetID
        }
        guard !alreadyExists else {
            return false
        }

        return !wouldCreateCycle(from: sourceID, to: targetID)
    }

    /// Menghitung level eksekusi (topological waves) dari DAG grup.
    /// Jika belum ada koneksi valid atau terdapat cycle pada JSON manual, fallback ke urutan sekuensial `projectIDs`.
    func executionLevels() -> [[UUID]] {
        var orderedIDs: [UUID] = []
        var seenIDs = Set<UUID>()
        for id in projectIDs where seenIDs.insert(id).inserted {
            orderedIDs.append(id)
        }

        guard !orderedIDs.isEmpty else { return [] }

        let edges = validConnections()
        if edges.isEmpty {
            return orderedIDs.map { [$0] }
        }

        var inDegree: [UUID: Int] = Dictionary(uniqueKeysWithValues: orderedIDs.map { ($0, 0) })
        var adjacency: [UUID: [UUID]] = [:]

        for edge in edges {
            adjacency[edge.fromProjectID, default: []].append(edge.toProjectID)
            inDegree[edge.toProjectID, default: 0] += 1
        }

        var queue = orderedIDs.filter { (inDegree[$0] ?? 0) == 0 }
        var level: [UUID: Int] = Dictionary(uniqueKeysWithValues: queue.map { ($0, 0) })
        var visitedCount = 0

        while !queue.isEmpty {
            let u = queue.removeFirst()
            visitedCount += 1
            let uLevel = level[u] ?? 0

            for v in adjacency[u, default: []] {
                level[v] = max(level[v] ?? 0, uLevel + 1)
                let nextDegree = (inDegree[v] ?? 0) - 1
                inDegree[v] = nextDegree
                if nextDegree == 0 {
                    queue.append(v)
                }
            }
        }

        guard visitedCount == orderedIDs.count else {
            return orderedIDs.map { [$0] }
        }

        let maxLevel = level.values.max() ?? 0
        var buckets = Array(repeating: [UUID](), count: maxLevel + 1)
        for id in orderedIDs {
            let l = level[id] ?? 0
            buckets[l].append(id)
        }
        return buckets.filter { !$0.isEmpty }
    }

    /// Menghasilkan posisi top-left otomatis untuk seluruh node agar rapi di kanvas.
    func autoLayoutPositions(
        nodeWidth: Double = 220,
        nodeHeight: Double = 94,
        horizontalSpacing: Double = 96,
        verticalSpacing: Double = 42,
        padding: Double = 56
    ) -> [String: GroupNodePosition] {
        var orderedIDs: [UUID] = []
        var seenIDs = Set<UUID>()
        for id in projectIDs where seenIDs.insert(id).inserted {
            orderedIDs.append(id)
        }

        guard !orderedIDs.isEmpty else { return [:] }

        var positions: [String: GroupNodePosition] = [:]

        if validConnections().isEmpty {
            let columns = min(max(orderedIDs.count, 1), 3)
            let colGap = horizontalSpacing * 0.7
            for (idx, id) in orderedIDs.enumerated() {
                let col = idx % columns
                let row = idx / columns
                let x = padding + Double(col) * (nodeWidth + colGap)
                let y = padding + Double(row) * (nodeHeight + verticalSpacing)
                positions[id.uuidString] = GroupNodePosition(x: x, y: y)
            }
            return positions
        }

        let levels = executionLevels()
        let maxRows = levels.map(\.count).max() ?? 1
        let totalHeight = Double(maxRows) * nodeHeight + Double(max(0, maxRows - 1)) * verticalSpacing

        for (colIdx, levelIDs) in levels.enumerated() {
            let colCount = levelIDs.count
            let colHeight = Double(colCount) * nodeHeight + Double(max(0, colCount - 1)) * verticalSpacing
            let topOffset = padding + (totalHeight - colHeight) / 2.0
            let x = padding + Double(colIdx) * (nodeWidth + horizontalSpacing)

            for (rowIdx, id) in levelIDs.enumerated() {
                let y = topOffset + Double(rowIdx) * (nodeHeight + verticalSpacing)
                positions[id.uuidString] = GroupNodePosition(x: x, y: y)
            }
        }

        return positions
    }
}
