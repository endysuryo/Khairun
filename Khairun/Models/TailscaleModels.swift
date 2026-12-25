import Foundation

/// Supported HTTPS ports for Tailscale Funnel.
enum TailscaleFunnelPort: Int, Codable, CaseIterable, Identifiable, Hashable {
    case https443 = 443
    case https8443 = 8443
    case https10000 = 10000

    var id: Int { rawValue }

    var displayName: String {
        switch self {
        case .https443:
            return "443 (Default HTTPS)"
        case .https8443:
            return "8443"
        case .https10000:
            return "10000"
        }
    }

    func publicURL(dnsName: String) -> URL? {
        let trimmed = dnsName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
        guard !trimmed.isEmpty else { return nil }
        if self == .https443 {
            return URL(string: "https://\(trimmed)")
        }
        return URL(string: "https://\(trimmed):\(rawValue)")
    }
}

/// Local-only per-project Tailscale Funnel configuration (never exported to `khairun.json`).
struct TailscaleProjectConfig: Codable, Hashable {
    var autoExposeOnStart: Bool
    var preferredFunnelPort: TailscaleFunnelPort?

    init(
        autoExposeOnStart: Bool = false,
        preferredFunnelPort: TailscaleFunnelPort? = nil
    ) {
        self.autoExposeOnStart = autoExposeOnStart
        self.preferredFunnelPort = preferredFunnelPort
    }

    enum CodingKeys: String, CodingKey {
        case autoExposeOnStart
        case preferredFunnelPort
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        autoExposeOnStart = try container.decodeIfPresent(Bool.self, forKey: .autoExposeOnStart) ?? false
        preferredFunnelPort = try container.decodeIfPresent(TailscaleFunnelPort.self, forKey: .preferredFunnelPort)
    }
}

/// Overall state of the local Tailscale CLI & daemon connection.
enum TailscaleEnvironmentStatus: Equatable {
    case unknown
    case notInstalled
    case notRunning(detail: String?)
    case needsLogin(detail: String?)
    case missingDNS
    case ready(dnsName: String, tailnetName: String?, binaryPath: String)

    var isReady: Bool {
        if case .ready = self {
            return true
        }
        return false
    }

    var statusTitle: String {
        switch self {
        case .unknown:
            return "Checking…"
        case .notInstalled:
            return "Tailscale CLI Not Found"
        case .notRunning:
            return "Tailscale Not Running"
        case .needsLogin:
            return "Sign In Required"
        case .missingDNS:
            return "MagicDNS Not Configured"
        case .ready:
            return "Ready"
        }
    }

    var statusDescription: String {
        switch self {
        case .unknown:
            return "Checking local Tailscale installation and connection status."
        case .notInstalled:
            return "Install Tailscale for macOS (or set a custom CLI path below) to expose local servers via Funnel."
        case .notRunning(let detail):
            return detail ?? "Start the Tailscale app and connect to your tailnet to use Funnel."
        case .needsLogin(let detail):
            return detail ?? "Sign in to Tailscale to enable Funnel."
        case .missingDNS:
            return "Enable MagicDNS and HTTPS Certificates in the Tailscale Admin Console."
        case .ready(let dnsName, let tailnetName, _):
            if let tailnetName, !tailnetName.isEmpty {
                return "Connected to \(tailnetName) as \(dnsName)."
            }
            return "Connected as \(dnsName)."
        }
    }
}

/// Active Tailscale Funnel exposure managed by Khairun for a project.
struct TailscaleExposure: Identifiable, Equatable {
    let projectID: UUID
    let localPort: Int
    let localTarget: String
    let funnelPort: TailscaleFunnelPort
    let publicURL: URL
    let startedAt: Date

    var id: UUID { projectID }

    init(
        projectID: UUID,
        localPort: Int,
        localTarget: String? = nil,
        funnelPort: TailscaleFunnelPort,
        publicURL: URL,
        startedAt: Date
    ) {
        self.projectID = projectID
        self.localPort = localPort
        self.localTarget = localTarget ?? "http://127.0.0.1:\(localPort)"
        self.funnelPort = funnelPort
        self.publicURL = publicURL
        self.startedAt = startedAt
    }
}

/// Lifecycle state of a single project's Tailscale Funnel exposure.
enum TailscaleExposureState: Equatable {
    case inactive
    case starting
    case active(TailscaleExposure)
    case stopping
    case error(message: String, actionURL: URL?)

    var activeExposure: TailscaleExposure? {
        if case .active(let exposure) = self {
            return exposure
        }
        return nil
    }

    var isBusy: Bool {
        switch self {
        case .starting, .stopping:
            return true
        default:
            return false
        }
    }
}
