import Foundation

public enum ReclaudeProviderDescriptor {
    public static let descriptor: ProviderDescriptor = Self.makeDescriptor()

    static func makeDescriptor() -> ProviderDescriptor {
        ProviderDescriptor(
            id: .reclaude,
            metadata: ProviderMetadata(
                id: .reclaude,
                displayName: "ReClaude",
                sessionLabel: "5h window",
                weeklyLabel: "Spend",
                opusLabel: nil,
                supportsOpus: false,
                supportsCredits: false,
                creditsHint: "Reads carpool spend and quota from the reclaude quota API.",
                toggleTitle: "Show reclaude usage",
                cliName: "reclaude",
                defaultEnabled: false,
                isPrimaryProvider: false,
                usesAccountFallback: false,
                dashboardURL: "https://www.reclaude.ai",
                statusPageURL: nil),
            branding: ProviderBranding(
                iconStyle: .reclaude,
                iconResourceName: "ProviderIcon-reclaude",
                color: ProviderColor(red: 0.85, green: 0.52, blue: 0.28)),
            tokenCost: ProviderTokenCostConfig(
                supportsTokenCost: false,
                noDataMessage: { "reclaude spend is reported by the provider API." }),
            fetchPlan: .apiToken(
                strategyID: "reclaude.api",
                resolveToken: { ProviderTokenResolver.reclaudeToken(environment: $0) },
                missingCredentialsError: { ReclaudeUsageError.missingCredentials },
                loadUsage: { apiKey, context in
                    let baseURL = ReclaudeSettingsReader.baseURL(environment: context.env)
                    // The two calls are independent (quota takes no org parameter), so fan them out.
                    // Quota is authoritative; the orgs lookup only enriches the header and never throws.
                    async let quota = ReclaudeUsageFetcher.fetchUsage(apiKey: apiKey, baseURL: baseURL)
                    async let currentOrg = ReclaudeUsageFetcher.fetchCurrentOrg(
                        apiKey: apiKey,
                        baseURL: baseURL)
                    return try await quota.withCurrentOrg(currentOrg).toUsageSnapshot()
                }),
            cli: ProviderCLIConfig(
                name: "reclaude",
                versionDetector: nil))
    }
}
