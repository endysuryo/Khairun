import Foundation

/// Strategy used by `RunnerSession` to determine when a starting process is ready (`.running`).
enum ReadinessProbeKind: String, Codable, CaseIterable, Identifiable {
    case tcpPort = "tcpPort"
    case http = "http"
    case logRegex = "logRegex"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .tcpPort:
            return "TCP Port (Default)"
        case .http:
            return "HTTP Healthcheck"
        case .logRegex:
            return "Log Pattern (Regex)"
        }
    }
}

/// Configurable readiness check for transitioning `.starting` -> `.running` and unlocking DAG dependents.
struct ReadinessProbe: Codable, Hashable {
    var kind: ReadinessProbeKind
    /// Relative path (e.g. `/health`) or full URL (e.g. `http://localhost:{PORT}/health`).
    var httpPathOrURL: String
    var expectedStatusMin: Int
    var expectedStatusMax: Int
    /// Regular expression matched against plain-text log lines when `kind == .logRegex`.
    var logPattern: String

    static let `default` = ReadinessProbe(
        kind: .tcpPort,
        httpPathOrURL: "/health",
        expectedStatusMin: 200,
        expectedStatusMax: 399,
        logPattern: ""
    )

    init(
        kind: ReadinessProbeKind = .tcpPort,
        httpPathOrURL: String = "/health",
        expectedStatusMin: Int = 200,
        expectedStatusMax: Int = 399,
        logPattern: String = ""
    ) {
        self.kind = kind
        self.httpPathOrURL = httpPathOrURL
        self.expectedStatusMin = max(100, min(599, expectedStatusMin))
        self.expectedStatusMax = max(self.expectedStatusMin, min(599, expectedStatusMax))
        self.logPattern = logPattern
    }

    enum CodingKeys: String, CodingKey {
        case kind
        case httpPathOrURL
        case expectedStatusMin
        case expectedStatusMax
        case logPattern
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decodeIfPresent(ReadinessProbeKind.self, forKey: .kind) ?? .tcpPort
        let pathOrURL = try container.decodeIfPresent(String.self, forKey: .httpPathOrURL) ?? "/health"
        let minCode = try container.decodeIfPresent(Int.self, forKey: .expectedStatusMin) ?? 200
        let maxCode = try container.decodeIfPresent(Int.self, forKey: .expectedStatusMax) ?? 399
        let pattern = try container.decodeIfPresent(String.self, forKey: .logPattern) ?? ""
        self.init(
            kind: kind,
            httpPathOrURL: pathOrURL,
            expectedStatusMin: minCode,
            expectedStatusMax: maxCode,
            logPattern: pattern
        )
    }

    var isDefault: Bool {
        kind == .tcpPort
    }

    /// Resolves the full HTTP healthcheck URL using `activePort` when a relative path or `{PORT}` placeholder is used.
    func resolvedHTTPURL(activePort: Int?) -> URL? {
        let trimmed = httpPathOrURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = trimmed.isEmpty ? "/" : trimmed

        if target.hasPrefix("http://") || target.hasPrefix("https://") {
            let expanded = activePort.map { target.replacingOccurrences(of: "{PORT}", with: String($0)) } ?? target
            return URL(string: expanded)
        }

        guard let activePort else { return nil }
        let normalizedPath = target.hasPrefix("/") ? target : "/\(target)"
        return URL(string: "http://localhost:\(activePort)\(normalizedPath)")
    }
}
