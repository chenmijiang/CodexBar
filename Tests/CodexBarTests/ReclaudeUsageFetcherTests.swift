import Foundation
import Testing
@testable import CodexBarCore

@Suite(.serialized)
struct ReclaudeUsageFetcherTests {
    private static let samplePayload = """
    {"account_id":3623,"enabled":true,"notice_i18n_key":"billing:carpool_5h.notice_provisional",\
    "quota_usd":"80.00","resets_at_ms":1783452294231,"state":"active","status":"active",\
    "used_usd":"2.8191530000"}
    """

    @Test
    func `quota URL appends carpool path to the default base URL`() throws {
        let url = try #require(ReclaudeUsageFetcher.quotaURL(baseURL: ReclaudeSettingsReader.defaultBaseURL))
        #expect(url.absoluteString == "https://www.reclaude.ai/api/v1/carpool/quota")
    }

    @Test
    func `quota URL honors a custom base URL`() throws {
        let base = try #require(URL(string: "https://proxy.example.com"))
        let url = try #require(ReclaudeUsageFetcher.quotaURL(baseURL: base))
        #expect(url.absoluteString == "https://proxy.example.com/api/v1/carpool/quota")
    }

    @Test
    func `parses string-encoded quota and spend plus reset milliseconds`() throws {
        let snapshot = try ReclaudeUsageFetcher._parseSnapshotForTesting(Data(Self.samplePayload.utf8))

        #expect(snapshot.quotaUSD == 80)
        #expect(snapshot.usedUSD == 2.819153)
        #expect(snapshot.enabled == true)
        #expect(snapshot.resetsAt == Date(timeIntervalSince1970: 1_783_452_294.231))
    }

    private static let orgsPayload = """
    {"current_org_id":2574,"items":[\
    {"id":2045,"name":"jack_chenyuana@163.com","type":"personal","role":"owner",\
    "subscription_expires_at":null,"seat_count":1,"has_assigned_account":false,"account_email":null},\
    {"id":2574,"name":"System Carpool 20260515-071540","type":"team","role":"member",\
    "subscription_expires_at":1784249476484,"seat_count":1,"has_assigned_account":true,\
    "account_email":"christiana_voluptasfkh@songwriter.net"}]}
    """

    @Test
    func `orgs URL appends the orgs path to the base URL`() throws {
        let url = try #require(ReclaudeUsageFetcher.orgsURL(baseURL: ReclaudeSettingsReader.defaultBaseURL))
        #expect(url.absoluteString == "https://www.reclaude.ai/api/v1/orgs")
    }

    @Test
    func `parses the current org out of the orgs list`() throws {
        let org = try #require(
            ReclaudeUsageFetcher._parseCurrentOrgForTesting(Data(Self.orgsPayload.utf8)))

        #expect(org.id == 2574)
        #expect(org.name == "System Carpool 20260515-071540")
        #expect(org.type == "team")
        #expect(org.accountEmail == "christiana_voluptasfkh@songwriter.net")
        #expect(org.subscriptionExpiresAt == Date(timeIntervalSince1970: 1_784_249_476.484))
    }

    @Test
    func `current org parse yields nil when current id is absent from items`() throws {
        let payload = """
        {"current_org_id":999,"items":[\
        {"id":2045,"name":"personal","type":"personal","subscription_expires_at":null,"account_email":null}]}
        """
        #expect(try ReclaudeUsageFetcher._parseCurrentOrgForTesting(Data(payload.utf8)) == nil)
    }

    @Test
    func `usage snapshot maps spend against quota into a 5h window`() {
        let snapshot = ReclaudeUsageSnapshot(
            quotaUSD: 80,
            usedUSD: 2.819153,
            resetsAt: Date(timeIntervalSince1970: 1_783_452_294.231),
            enabled: true,
            updatedAt: Date(timeIntervalSince1970: 1_777_800_000))

        let usage = snapshot.toUsageSnapshot()

        #expect(usage.primary?.usedPercent == 2.819153 / 80 * 100)
        #expect(usage.primary?.windowMinutes == 300)
        #expect(usage.primary?.resetsAt == Date(timeIntervalSince1970: 1_783_452_294.231))
        #expect(usage.primary?.resetDescription == "$2.82 / $80.00")
        #expect(usage.providerCost?.used == 2.819153)
        #expect(usage.providerCost?.limit == 80)
        #expect(usage.providerCost?.currencyCode == "USD")
        #expect(usage.providerCost?.period == "5h window")
        #expect(usage.identity?.providerID == .reclaude)
        #expect(usage.identity?.loginMethod == "API key")
    }

    @Test
    func `current org surfaces type and id as identity and drives subscription expiry`() {
        let org = ReclaudeCurrentOrg(
            id: 2574,
            name: "System Carpool 20260515-071540",
            type: "team",
            subscriptionExpiresAt: Date(timeIntervalSince1970: 1_784_249_476.484),
            accountEmail: "christiana_voluptasfkh@songwriter.net")
        let snapshot = ReclaudeUsageSnapshot(
            quotaUSD: 80,
            usedUSD: 5,
            resetsAt: nil,
            currentOrg: org)

        let usage = snapshot.toUsageSnapshot()

        #expect(usage.identity?.accountEmail == "team · #2574")
        #expect(usage.subscriptionExpiresAt == Date(timeIntervalSince1970: 1_784_249_476.484))
    }

    @Test
    func `snapshot without current org leaves identity email and expiry empty`() {
        let usage = ReclaudeUsageSnapshot(quotaUSD: 80, usedUSD: 5, resetsAt: nil).toUsageSnapshot()
        #expect(usage.identity?.accountEmail == nil)
        #expect(usage.subscriptionExpiresAt == nil)
    }

    @Test
    func `usage snapshot treats a missing quota as fully consumed when spend exists`() {
        let snapshot = ReclaudeUsageSnapshot(quotaUSD: nil, usedUSD: 1.5, resetsAt: nil)
        let usage = snapshot.toUsageSnapshot()

        #expect(usage.primary?.usedPercent == 100)
        #expect(usage.primary?.resetDescription == "$1.50")
        #expect(usage.providerCost?.limit == 0)
    }

    @Test
    func `usage snapshot clamps spend above quota to 100 percent`() {
        let snapshot = ReclaudeUsageSnapshot(quotaUSD: 10, usedUSD: 25, resetsAt: nil)
        #expect(snapshot.toUsageSnapshot().primary?.usedPercent == 100)
    }
}

@Suite(.serialized)
struct ReclaudeSettingsReaderTests {
    @Test
    func `base URL defaults to the public host when unset`() {
        let url = ReclaudeSettingsReader.baseURL(environment: [:])
        #expect(url == ReclaudeSettingsReader.defaultBaseURL)
    }

    @Test
    func `base URL override strips trailing slashes`() {
        let url = ReclaudeSettingsReader.baseURL(
            environment: [ReclaudeSettingsReader.baseURLEnvironmentKey: "https://proxy.example.com/"])
        #expect(url.absoluteString == "https://proxy.example.com")
    }

    @Test
    func `base URL override adds an implicit https scheme`() {
        let url = ReclaudeSettingsReader.baseURL(
            environment: [ReclaudeSettingsReader.baseURLEnvironmentKey: "proxy.example.com"])
        #expect(url.absoluteString == "https://proxy.example.com")
    }

    @Test
    func `page URL builds settings and app paths on the default host`() throws {
        let settings = try #require(ReclaudeSettingsReader.pageURL(path: "/settings", environment: [:]))
        #expect(settings.absoluteString == "https://www.reclaude.ai/settings")
        let app = try #require(ReclaudeSettingsReader.pageURL(path: "/app", environment: [:]))
        #expect(app.absoluteString == "https://www.reclaude.ai/app")
    }

    @Test
    func `page URL prefers the explicit override over the environment`() throws {
        let url = try #require(
            ReclaudeSettingsReader.pageURL(
                path: "/app",
                override: "https://proxy.example.com/",
                environment: [ReclaudeSettingsReader.baseURLEnvironmentKey: "https://env.example.com"]))
        #expect(url.absoluteString == "https://proxy.example.com/app")
    }

    @Test
    func `page URL falls back to the environment when the override is blank`() throws {
        let url = try #require(
            ReclaudeSettingsReader.pageURL(
                path: "/settings",
                override: "   ",
                environment: [ReclaudeSettingsReader.baseURLEnvironmentKey: "https://env.example.com"]))
        #expect(url.absoluteString == "https://env.example.com/settings")
    }

    @Test
    func `api key is read from the environment and unquoted`() {
        let key = ReclaudeSettingsReader.apiKey(
            environment: [ReclaudeSettingsReader.apiKeyEnvironmentKey: "\"secret-token\""])
        #expect(key == "secret-token")
    }

    @Test
    func `token resolver reads the reclaude env key`() {
        let token = ProviderTokenResolver.reclaudeToken(
            environment: [ReclaudeSettingsReader.apiKeyEnvironmentKey: "secret-token"])
        #expect(token == "secret-token")
    }

    @Test
    func `config projects API key and optional base URL into the environment`() {
        let config = ProviderConfig(
            id: .reclaude,
            apiKey: "reclaude-token",
            enterpriseHost: "https://proxy.example.com")
        let environment = ProviderConfigEnvironment.applyProviderConfigOverrides(
            base: [:],
            provider: .reclaude,
            config: config)

        #expect(environment[ReclaudeSettingsReader.apiKeyEnvironmentKey] == "reclaude-token")
        #expect(environment[ReclaudeSettingsReader.baseURLEnvironmentKey] == "https://proxy.example.com")
        #expect(ProviderTokenResolver.reclaudeToken(environment: environment) == "reclaude-token")
        #expect(ReclaudeSettingsReader.baseURL(environment: environment).absoluteString == "https://proxy.example.com")
    }

    @Test
    @MainActor
    func `descriptor is registered under the reclaude id`() {
        let descriptor = ProviderDescriptorRegistry.descriptor(for: .reclaude)
        #expect(descriptor.metadata.displayName == "ReClaude")
        #expect(descriptor.branding.iconResourceName == "ProviderIcon-reclaude")
    }
}
