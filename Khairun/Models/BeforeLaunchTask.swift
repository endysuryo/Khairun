import Foundation

/// A shell task executed sequentially before starting the main project process.
struct BeforeLaunchTask: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var command: String
    var isEnabled: Bool

    init(
        id: UUID = UUID(),
        title: String = "",
        command: String,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.title = title.isEmpty ? command : title
        self.command = command
        self.isEnabled = isEnabled
    }
}
