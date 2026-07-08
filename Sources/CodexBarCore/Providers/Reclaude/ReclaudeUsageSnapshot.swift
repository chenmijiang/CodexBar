import Foundation

public struct ReclaudeUsageSnapshot: Sendable, Equatable {
    /// reclaude exposes a rolling 5-hour "carpool" spend window (billing key `carpool_5h`).
    private static let windowMinutes = 5 * 60

    public let quotaUSD: Double?
    public let usedUSD: Double
    public let resetsAt: Date?
    public let enabled: Bool
    public let updatedAt: Date
    /// Enrichment from `/api/v1/orgs`: the carpool the quota reading belongs to. Best-effort, so it
    /// is `nil` whenever that call is unavailable — the usage reading stands on its own.
    public let currentOrg: ReclaudeCurrentOrg?

    public init(
        quotaUSD: Double?,
        usedUSD: Double,
        resetsAt: Date?,
        enabled: Bool = true,
        updatedAt: Date = Date(),
        currentOrg: ReclaudeCurrentOrg? = nil)
    {
        self.quotaUSD = quotaUSD
        self.usedUSD = usedUSD
        self.resetsAt = resetsAt
        self.enabled = enabled
        self.updatedAt = updatedAt
        self.currentOrg = currentOrg
    }

    /// Returns a copy carrying the resolved current carpool. Used to fold the best-effort orgs
    /// lookup into the authoritative quota snapshot without re-fetching.
    public func withCurrentOrg(_ org: ReclaudeCurrentOrg?) -> ReclaudeUsageSnapshot {
        ReclaudeUsageSnapshot(
            quotaUSD: self.quotaUSD,
            usedUSD: self.usedUSD,
            resetsAt: self.resetsAt,
            enabled: self.enabled,
            updatedAt: self.updatedAt,
            currentOrg: org)
    }

    /// Compact identity shown in the card header, e.g. `team · #2574`. The raw carpool `name` is
    /// intentionally omitted — for team carpools it is a timestamp label — while the numeric id is
    /// what the reclaude CLI uses to switch organizations, so it is the useful, stable handle.
    static func identityLabel(for org: ReclaudeCurrentOrg) -> String? {
        let type = org.type?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let type, !type.isEmpty {
            return "\(type) · #\(org.id)"
        }
        return "#\(org.id)"
    }

    public func toUsageSnapshot() -> UsageSnapshot {
        let used = max(0, self.usedUSD)
        let quota = self.quotaUSD.map { max(0, $0) }

        let usedPercent: Double
        if let quota, quota > 0 {
            usedPercent = (used / quota * 100).clamped(to: 0...100)
        } else {
            // No cap reported: treat any spend as fully consuming an unknown budget.
            usedPercent = used > 0 ? 100 : 0
        }

        let primary = RateWindow(
            usedPercent: usedPercent,
            windowMinutes: Self.windowMinutes,
            resetsAt: self.resetsAt,
            resetDescription: Self.spendDescription(used: used, quota: quota))

        return UsageSnapshot(
            primary: primary,
            secondary: nil,
            providerCost: self.providerCost(used: used, quota: quota),
            subscriptionExpiresAt: self.currentOrg?.subscriptionExpiresAt,
            updatedAt: self.updatedAt,
            identity: ProviderIdentitySnapshot(
                providerID: .reclaude,
                // The compact "type · #id" handle rides in the header's identity slot; the card has
                // no dedicated organization line and this is the field it renders there.
                accountEmail: self.currentOrg.flatMap(Self.identityLabel),
                // Deliberately omit the raw carpool name: for team carpools it is a timestamp label,
                // and the design surfaces only type + id. The "type · #id" handle above already
                // changes when the active carpool switches, so menu change-detection stays correct.
                accountOrganization: nil,
                loginMethod: "API key"))
    }

    private func providerCost(used: Double, quota: Double?) -> ProviderCostSnapshot? {
        guard used > 0 || (quota ?? 0) > 0 else { return nil }
        return ProviderCostSnapshot(
            used: used,
            limit: quota ?? 0,
            currencyCode: "USD",
            period: "5h window",
            resetsAt: self.resetsAt,
            updatedAt: self.updatedAt)
    }

    private static func spendDescription(used: Double, quota: Double?) -> String {
        guard let quota, quota > 0 else { return UsageFormatter.usdString(used) }
        return "\(UsageFormatter.usdString(used)) / \(UsageFormatter.usdString(quota))"
    }
}
