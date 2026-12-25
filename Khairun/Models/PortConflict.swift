import Darwin
import Foundation

/// Informasi bentrok port TCP sebelum project dijalankan.
struct PortConflict: Equatable {
    let port: Int
    let pid: pid_t
    let processName: String
    let isOwnedByKhairun: Bool
}
