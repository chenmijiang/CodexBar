import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Raw carpool quota payload. `quota_usd`/`used_usd` arrive as decimal strings, so they are decoded
/// as strings and coerced to `Double` during mapping to avoid precision surprises.
public struct ReclaudeQuotaResponse: Decodable, Sendable, Equatable {
    public let accountID: Int?
    public let enabled: Bool?
    public let quotaUSD: String?
    public let usedUSD: String?
    public let resetsAtMS: Int64?
    public let state: String?
    public let status: String?

    enum CodingKeys: String, CodingKey {
        case accountID = "account_id"
        case enabled
        case quotaUSD = "quota_usd"
        case usedUSD = "used_usd"
        case resetsAtMS = "resets_at_ms"
        case state
        case status
    }
}

public enum ReclaudeUsageError: LocalizedError, Sendable, Equatable {
    case missingCredentials
    case invalidURL
    case networkError(String)
    case apiError(Int)
    case parseFailed(String)

    public var errorDescription: String? {
        switch self {
        case .missingCredentials:
            "Missing reclaude API key. Set apiKey in ~/.codexbar/config.json or RECLAUDE_API_KEY."
        case .invalidURL:
            "reclaude base URL is invalid."
        case let .networkError(message):
            "reclaude network error: \(message)"
        case let .apiError(statusCode):
            "reclaude API error: HTTP \(statusCode)"
        case let .parseFailed(message):
            "Failed to parse reclaude response: \(message)"
        }
    }
}

public enum ReclaudeUsageFetcher {
    static let quotaPath = "/api/v1/carpool/quota"
    private static let timeoutSeconds: TimeInterval = 15

    public static func quotaURL(baseURL: URL) -> URL? {
        URL(string: baseURL.absoluteString + Self.quotaPath)
    }

    public static func fetchUsage(
        apiKey: String,
        baseURL: URL = ReclaudeSettingsReader.defaultBaseURL,
        session transport: any ProviderHTTPTransport = ProviderHTTPClient.shared) async throws -> ReclaudeUsageSnapshot
    {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ReclaudeUsageError.missingCredentials
        }
        guard let url = Self.quotaURL(baseURL: baseURL) else {
            throw ReclaudeUsageError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = Self.timeoutSeconds
        request.setValue("Bearer \(trimmed)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let response: ProviderHTTPResponse
        do {
            response = try await transport.response(for: request)
        } catch {
            throw ReclaudeUsageError.networkError(error.localizedDescription)
        }

        guard response.statusCode == 200 else {
            throw ReclaudeUsageError.apiError(response.statusCode)
        }

        return try self.parseSnapshot(response.data)
    }

    static func _parseSnapshotForTesting(_ data: Data) throws -> ReclaudeUsageSnapshot {
        try self.parseSnapshot(data)
    }

    private static func parseSnapshot(_ data: Data) throws -> ReclaudeUsageSnapshot {
        let decoded: ReclaudeQuotaResponse
        do {
            decoded = try JSONDecoder().decode(ReclaudeQuotaResponse.self, from: data)
        } catch {
            throw ReclaudeUsageError.parseFailed(error.localizedDescription)
        }

        return ReclaudeUsageSnapshot(
            quotaUSD: Self.decimal(decoded.quotaUSD),
            usedUSD: Self.decimal(decoded.usedUSD) ?? 0,
            resetsAt: decoded.resetsAtMS.map { Date(timeIntervalSince1970: Double($0) / 1000) },
            enabled: decoded.enabled ?? true,
            updatedAt: Date())
    }

    private static func decimal(_ raw: String?) -> Double? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        return Double(raw)
    }
}
