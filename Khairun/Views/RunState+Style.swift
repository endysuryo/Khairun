import SwiftUI

extension RunState {
    var statusColor: Color {
        switch self {
        case .stopped:
            return .secondary
        case .starting:
            return .orange
        case .running:
            return .green
        case .restarting:
            return .orange
        case .crashed:
            return .red
        }
    }
}
