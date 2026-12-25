import Foundation

/// Penyimpanan grup project ke `groups.json` secara atomik.
final class GroupStore: ObservableObject {
    @Published var groups: [ProjectGroup] = []
    @Published var lastError: String?

    let fileURL: URL

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let dir = AppStorageDirectory.defaultDirectory()
            self.fileURL = dir.appendingPathComponent("groups.json")
        }
        load()
    }

    func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            groups = []
            return
        }
        do {
            let data = try Data(contentsOf: fileURL)
            groups = try JSONDecoder().decode([ProjectGroup].self, from: data)
            lastError = nil
        } catch {
            groups = []
            lastError = "Failed to read groups.json: \(error.localizedDescription)"
        }
    }

    func save() {
        do {
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(groups)
            try data.write(to: fileURL, options: [.atomic])
            lastError = nil
        } catch {
            lastError = "Failed to save groups.json: \(error.localizedDescription)"
        }
    }

    func add(_ group: ProjectGroup) {
        groups.append(group)
        save()
    }

    func update(_ group: ProjectGroup) {
        guard let index = groups.firstIndex(where: { $0.id == group.id }) else { return }
        groups[index] = group
        save()
    }

    func delete(_ group: ProjectGroup) {
        groups.removeAll { $0.id == group.id }
        save()
    }

    func removeProjectReferences(projectID: UUID) {
        var changed = false
        for idx in groups.indices {
            if groups[idx].projectIDs.contains(projectID) {
                groups[idx].projectIDs.removeAll { $0 == projectID }
                changed = true
            }
            let prevConnectionCount = groups[idx].connections.count
            groups[idx].connections.removeAll {
                $0.fromProjectID == projectID || $0.toProjectID == projectID
            }
            if groups[idx].connections.count != prevConnectionCount {
                changed = true
            }
            if groups[idx].nodePositions.removeValue(forKey: projectID.uuidString) != nil {
                changed = true
            }
        }
        if changed {
            save()
        }
    }

    // MARK: - Graph Mutations

    func updateNodePosition(groupID: UUID, projectID: UUID, position: GroupNodePosition) {
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        groups[index].setPosition(position, for: projectID)
        save()
    }

    @discardableResult
    func addConnection(groupID: UUID, from sourceID: UUID, to targetID: UUID) -> Bool {
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return false }
        guard groups[index].canAddConnection(from: sourceID, to: targetID) else { return false }
        groups[index].connections.append(GroupConnection(fromProjectID: sourceID, toProjectID: targetID))
        save()
        return true
    }

    func removeConnection(groupID: UUID, connectionID: UUID) {
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        let before = groups[index].connections.count
        groups[index].connections.removeAll { $0.id == connectionID }
        if groups[index].connections.count != before {
            save()
        }
    }

    func applyAutoLayout(groupID: UUID) {
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        groups[index].nodePositions = groups[index].autoLayoutPositions()
        save()
    }

    func chainConnectionsInOrder(groupID: UUID) {
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        let ids = groups[index].projectIDs
        guard ids.count >= 2 else { return }

        var newConnections: [GroupConnection] = []
        for idx in 0..<(ids.count - 1) {
            let fromID = ids[idx]
            let toID = ids[idx + 1]
            if fromID != toID {
                newConnections.append(GroupConnection(fromProjectID: fromID, toProjectID: toID))
            }
        }
        groups[index].connections = newConnections
        save()
    }

    func clearConnections(groupID: UUID) {
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        guard !groups[index].connections.isEmpty else { return }
        groups[index].connections.removeAll()
        save()
    }
}
