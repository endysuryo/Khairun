import AppIntents
import Foundation

// MARK: - Entities

struct KhairunProjectEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Project"
    static var defaultQuery = KhairunProjectQuery()

    var id: UUID
    var name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

struct KhairunProjectQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [KhairunProjectEntity] {
        await MainActor.run {
            let idSet = Set(identifiers)
            return AppCommandRouter.shared.projectStore.projects
                .filter { idSet.contains($0.id) }
                .map { KhairunProjectEntity(id: $0.id, name: $0.name) }
        }
    }

    func entities(matching string: String) async throws -> [KhairunProjectEntity] {
        await MainActor.run {
            let q = string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return AppCommandRouter.shared.projectStore.projects
                .filter { q.isEmpty || $0.name.lowercased().contains(q) }
                .map { KhairunProjectEntity(id: $0.id, name: $0.name) }
        }
    }

    func suggestedEntities() async throws -> [KhairunProjectEntity] {
        await MainActor.run {
            AppCommandRouter.shared.projectStore.projects
                .map { KhairunProjectEntity(id: $0.id, name: $0.name) }
        }
    }
}

struct KhairunGroupEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Project Group"
    static var defaultQuery = KhairunGroupQuery()

    var id: UUID
    var name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

struct KhairunGroupQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [KhairunGroupEntity] {
        await MainActor.run {
            let idSet = Set(identifiers)
            return AppCommandRouter.shared.groupStore.groups
                .filter { idSet.contains($0.id) }
                .map { KhairunGroupEntity(id: $0.id, name: $0.name) }
        }
    }

    func entities(matching string: String) async throws -> [KhairunGroupEntity] {
        await MainActor.run {
            let q = string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return AppCommandRouter.shared.groupStore.groups
                .filter { q.isEmpty || $0.name.lowercased().contains(q) }
                .map { KhairunGroupEntity(id: $0.id, name: $0.name) }
        }
    }

    func suggestedEntities() async throws -> [KhairunGroupEntity] {
        await MainActor.run {
            AppCommandRouter.shared.groupStore.groups
                .map { KhairunGroupEntity(id: $0.id, name: $0.name) }
        }
    }
}

// MARK: - App Intents

struct StartProjectIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Project"
    static var description = IntentDescription("Start a local dev server project in Khairun.")

    @Parameter(title: "Project")
    var project: KhairunProjectEntity

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            let router = AppCommandRouter.shared
            if let found = router.projectStore.projects.first(where: { $0.id == project.id }) {
                router.processManager.session(for: found).start()
            }
        }
        return .result(dialog: "Started \(project.name).")
    }
}

struct StopProjectIntent: AppIntent {
    static var title: LocalizedStringResource = "Stop Project"
    static var description = IntentDescription("Stop a running dev server project in Khairun.")

    @Parameter(title: "Project")
    var project: KhairunProjectEntity

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            let router = AppCommandRouter.shared
            if let found = router.projectStore.projects.first(where: { $0.id == project.id }) {
                router.processManager.session(for: found).stop()
            }
        }
        return .result(dialog: "Stopped \(project.name).")
    }
}

struct RestartProjectIntent: AppIntent {
    static var title: LocalizedStringResource = "Restart Project"
    static var description = IntentDescription("Restart a dev server project in Khairun.")

    @Parameter(title: "Project")
    var project: KhairunProjectEntity

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            let router = AppCommandRouter.shared
            if let found = router.projectStore.projects.first(where: { $0.id == project.id }) {
                router.processManager.session(for: found).restart()
            }
        }
        return .result(dialog: "Restarted \(project.name).")
    }
}

struct StartGroupIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Project Group"
    static var description = IntentDescription("Start all projects in a Khairun group following its DAG dependency order.")

    @Parameter(title: "Group")
    var group: KhairunGroupEntity

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            let router = AppCommandRouter.shared
            if let found = router.groupStore.groups.first(where: { $0.id == group.id }) {
                router.processManager.startGroup(found, projects: router.projectStore.projects)
            }
        }
        return .result(dialog: "Started group \(group.name).")
    }
}

struct StopGroupIntent: AppIntent {
    static var title: LocalizedStringResource = "Stop Project Group"
    static var description = IntentDescription("Stop all projects in a Khairun group.")

    @Parameter(title: "Group")
    var group: KhairunGroupEntity

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            let router = AppCommandRouter.shared
            if let found = router.groupStore.groups.first(where: { $0.id == group.id }) {
                router.processManager.stopGroup(found, projects: router.projectStore.projects)
            }
        }
        return .result(dialog: "Stopped group \(group.name).")
    }
}

struct StopAllProjectsIntent: AppIntent {
    static var title: LocalizedStringResource = "Stop All Projects"
    static var description = IntentDescription("Stop every running dev server managed by Khairun.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            AppCommandRouter.shared.processManager.stopAll()
        }
        return .result(dialog: "Stopped all Khairun projects.")
    }
}

struct KhairunShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StopAllProjectsIntent(),
            phrases: [
                "Stop all servers in \(.applicationName)",
                "Stop all projects in \(.applicationName)"
            ],
            shortTitle: "Stop All Projects",
            systemImageName: "stop.circle.fill"
        )
        AppShortcut(
            intent: StartProjectIntent(),
            phrases: [
                "Start a project in \(.applicationName)"
            ],
            shortTitle: "Start Project",
            systemImageName: "play.circle.fill"
        )
        AppShortcut(
            intent: StartGroupIntent(),
            phrases: [
                "Start a group in \(.applicationName)"
            ],
            shortTitle: "Start Project Group",
            systemImageName: "square.stack.3d.up.fill"
        )
    }
}
