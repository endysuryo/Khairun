import Foundation

/// Status eksekusi sebuah project pada Khairun.
enum RunState: Equatable {
    case stopped
    case starting
    case running
    case restarting(attempt: Int, maxAttempts: Int, lastExitCode: Int32)
    case crashed(Int32)

    /// Human-readable status text.
    var displayText: String {
        switch self {
        case .stopped:
            return "Stopped"
        case .starting:
            return "Starting..."
        case .running:
            return "Running"
        case .restarting(let attempt, let maxAttempts, _):
            return "Restarting (\(attempt)/\(maxAttempts))..."
        case .crashed(let code):
            return "Crashed (code \(code))"
        }
    }

    /// Menandakan proses sedang memulai, aktif berjalan, atau sedang menunggu auto-restart.
    var isActive: Bool {
        switch self {
        case .starting, .running, .restarting:
            return true
        case .stopped, .crashed:
            return false
        }
    }
}
