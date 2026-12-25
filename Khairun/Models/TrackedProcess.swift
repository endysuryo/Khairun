import Darwin
import Foundation

/// Catatan proses aktif yang disimpan ke disk untuk mendeteksi proses yatim setelah crash.
struct TrackedProcess: Identifiable, Codable, Equatable {
    var id: UUID { projectID }
    let projectID: UUID
    let projectName: String
    let pid: pid_t
    let port: Int?
}
