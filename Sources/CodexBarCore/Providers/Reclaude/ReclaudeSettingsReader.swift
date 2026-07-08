import Foundation

public enum ReclaudeSettingsReader {
    public static let apiKeyEnvironmentKey = "RECLAUDE_API_KEY"
    public static let baseURLEnvironmentKey = "RECLAUDE_BASE_URL"

    /// Default host used when no base URL override is configured.
    public static let defaultBaseURL = URL(string: "https://www.reclaude.ai")!

    public static func apiKey(
        environment: [String: String] = ProcessInfo.processInfo.environment) -> String?
    {
        self.cleaned(environment[self.apiKeyEnvironmentKey])
    }

    /// Resolves the reclaude base URL, falling back to the public host.
    ///
    /// The endpoint host is user-configurable (self-hosted / proxy deployments), so a missing
    /// override is not an error — it means "use the canonical reclaude.ai host".
    public static func baseURL(
        environment: [String: String] = ProcessInfo.processInfo.environment) -> URL
    {
        guard let raw = self.cleaned(environment[self.baseURLEnvironmentKey]),
              let url = self.normalizedBaseURL(raw)
        else {
            return self.defaultBaseURL
        }
        return url
    }

    /// Resolves the base URL, preferring an explicit override string (e.g. the Settings field)
    /// over the environment override before falling back to the public host.
    public static func baseURL(
        override: String?,
        environment: [String: String] = ProcessInfo.processInfo.environment) -> URL
    {
        if let raw = self.cleaned(override), let url = self.normalizedBaseURL(raw) {
            return url
        }
        return self.baseURL(environment: environment)
    }

    /// Builds a user-facing page URL (e.g. `/app`, `/settings`) on the resolved reclaude host,
    /// honoring the same base-URL override the fetcher uses.
    public static func pageURL(
        path: String,
        override: String? = nil,
        environment: [String: String] = ProcessInfo.processInfo.environment) -> URL?
    {
        URL(string: self.baseURL(override: override, environment: environment).absoluteString + path)
    }

    /// Normalizes a user-entered base URL: adds an implicit https scheme and trims trailing slashes
    /// so the fetcher can append a fixed path without producing double slashes.
    static func normalizedBaseURL(_ raw: String) -> URL? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if !value.contains("://") {
            value = "https://\(value)"
        }
        while value.hasSuffix("/") {
            value = String(value.dropLast())
        }
        guard let url = URL(string: value), url.host != nil else { return nil }
        return url
    }

    static func cleaned(_ raw: String?) -> String? {
        guard var value = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        if (value.hasPrefix("\"") && value.hasSuffix("\"")) ||
            (value.hasPrefix("'") && value.hasSuffix("'"))
        {
            value = String(value.dropFirst().dropLast())
        }
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
