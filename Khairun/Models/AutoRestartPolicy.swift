import Foundation

/// Policy governing automatic restart attempts after an unexpected non-zero process exit.
struct AutoRestartPolicy: Codable, Hashable {
    var isEnabled: Bool
    var maxRetries: Int
    var baseDelaySeconds: Double
    var stableResetSeconds: Double

    static let disabled = AutoRestartPolicy(
        isEnabled: false,
        maxRetries: 3,
        baseDelaySeconds: 2.0,
        stableResetSeconds: 60.0
    )

    init(
        isEnabled: Bool = false,
        maxRetries: Int = 3,
        baseDelaySeconds: Double = 2.0,
        stableResetSeconds: Double = 60.0
    ) {
        self.isEnabled = isEnabled
        self.maxRetries = max(1, min(20, maxRetries))
        self.baseDelaySeconds = max(0.5, min(30.0, baseDelaySeconds))
        self.stableResetSeconds = max(5.0, stableResetSeconds)
    }

    enum CodingKeys: String, CodingKey {
        case isEnabled
        case maxRetries
        case baseDelaySeconds
        case stableResetSeconds
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let enabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        let retries = try container.decodeIfPresent(Int.self, forKey: .maxRetries) ?? 3
        let baseDelay = try container.decodeIfPresent(Double.self, forKey: .baseDelaySeconds) ?? 2.0
        let stableReset = try container.decodeIfPresent(Double.self, forKey: .stableResetSeconds) ?? 60.0
        self.init(
            isEnabled: enabled,
            maxRetries: retries,
            baseDelaySeconds: baseDelay,
            stableResetSeconds: stableReset
        )
    }

    /// Computes exponential backoff delay (capped at 30s) for a 1-based retry attempt.
    func delay(forAttempt attempt: Int) -> Double {
        let exponent = Double(max(0, attempt - 1))
        return min(30.0, baseDelaySeconds * pow(2.0, exponent))
    }
}
