import CodexBarCore
import Foundation
import Testing
@testable import CodexBar

struct ReclaudeMenuCardModelTests {
    private func makeModel(_ snapshot: UsageSnapshot, now: Date) throws -> UsageMenuCardView.Model {
        let metadata = try #require(ProviderDefaults.metadata[.reclaude])
        return UsageMenuCardView.Model.make(.init(
            provider: .reclaude,
            metadata: metadata,
            snapshot: snapshot,
            credits: nil,
            creditsError: nil,
            dashboard: nil,
            dashboardError: nil,
            tokenSnapshot: nil,
            tokenError: nil,
            account: AccountInfo(email: nil, plan: nil),
            isRefreshing: false,
            lastError: nil,
            usageBarsShowUsed: true,
            resetTimeDisplayStyle: .countdown,
            tokenCostUsageEnabled: false,
            showOptionalCreditsAndExtraUsage: true,
            hidePersonalInfo: false,
            now: now))
    }

    @Test
    func `card shows a single 5h window bar carrying the spend, with no duplicate cost section`() throws {
        let now = Date(timeIntervalSince1970: 1_777_800_000)
        let snapshot = ReclaudeUsageSnapshot(
            quotaUSD: 80,
            usedUSD: 6.83,
            resetsAt: now.addingTimeInterval(2 * 3600 + 14 * 60),
            currentOrg: ReclaudeCurrentOrg(
                id: 2574,
                name: "System Carpool 20260515-071540",
                type: "team",
                subscriptionExpiresAt: Date(timeIntervalSince1970: 1_784_249_476.484),
                accountEmail: "christiana_voluptasfkh@songwriter.net"))
            .toUsageSnapshot()

        let model = try self.makeModel(snapshot, now: now)

        // Exactly one usage bar — the duplicate "Extra usage" (providerCost) section is dropped.
        #expect(model.metrics.count == 1)
        #expect(model.providerCost == nil)

        // The spend rides on that single bar's detail line.
        let primary = try #require(model.metrics.first)
        #expect(primary.detailText == "$6.83 / $80.00")
        // The reset countdown still shows alongside the spend.
        #expect(primary.resetText != nil)
    }

    @Test
    func `card omits the reset line when no reset time is known instead of showing the spend`() throws {
        let now = Date(timeIntervalSince1970: 1_777_800_000)
        // 0% used → reclaude reports no active 5h window, so resets_at_ms is absent. The spend still
        // rides on resetDescription, and the reset line must not fall back to it.
        let snapshot = ReclaudeUsageSnapshot(quotaUSD: 80, usedUSD: 0, resetsAt: nil)
            .toUsageSnapshot()

        let model = try self.makeModel(snapshot, now: now)

        let primary = try #require(model.metrics.first)
        #expect(primary.detailText == "$0.00 / $80.00")
        #expect(primary.resetText == nil)
    }

    @Test
    func `card header surfaces the current carpool as type and id`() throws {
        let now = Date(timeIntervalSince1970: 1_777_800_000)
        let snapshot = ReclaudeUsageSnapshot(
            quotaUSD: 80,
            usedUSD: 6.83,
            resetsAt: now,
            currentOrg: ReclaudeCurrentOrg(
                id: 2574,
                name: "System Carpool 20260515-071540",
                type: "team",
                subscriptionExpiresAt: Date(timeIntervalSince1970: 1_784_249_476.484),
                accountEmail: "christiana_voluptasfkh@songwriter.net"))
            .toUsageSnapshot()

        let model = try self.makeModel(snapshot, now: now)

        #expect(model.providerName == "ReClaude")
        #expect(model.email == "team · #2574")
        // Subscription expiry renders as a usage note rather than a phantom usage bar.
        #expect(model.usageNotes.contains { $0.contains("2026") })
    }

    @Test
    func `card omits carpool identity when the orgs lookup was unavailable`() throws {
        let now = Date(timeIntervalSince1970: 1_777_800_000)
        let snapshot = ReclaudeUsageSnapshot(quotaUSD: 80, usedUSD: 6.83, resetsAt: now)
            .toUsageSnapshot()

        let model = try self.makeModel(snapshot, now: now)

        #expect(model.email == "")
        #expect(model.metrics.count == 1)
        #expect(model.providerCost == nil)
    }
}
