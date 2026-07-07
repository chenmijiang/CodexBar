import Foundation

public struct ReclaudeUsageSnapshot: Sendable, Equatable {
    /// reclaude exposes a rolling 5-hour "carpool" spend window (billing key `carpool_5h`).
    private static let windowMinutes = 5 * 60

    public let quotaUSD: Double?
    public let usedUSD: Double
    public let resetsAt: Date?
    public let enabled: Bool
    public let updatedAt: Date

    public init(
        quotaUSD: Double?,
        usedUSD: Double,
        resetsAt: Date?,
        enabled: Bool = true,
        updatedAt: Date = Date())
    {
        self.quotaUSD = quotaUSD
        self.usedUSD = usedUSD
        self.resetsAt = resetsAt
        self.enabled = enabled
        self.updatedAt = updatedAt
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
            updatedAt: self.updatedAt,
            identity: ProviderIdentitySnapshot(
                providerID: .reclaude,
                accountEmail: nil,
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
