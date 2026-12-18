import Testing
import Foundation
@testable import HeadroomKit

// The factory's subscription meter. Rows are built from [ProviderUsage]; the
// builder is pure (now, host and poll intervals are inputs) so every field is checkable.

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private let hour: TimeInterval = 3600
private let week: TimeInterval = 7 * 86400

private func usage(_ provider: String, plan: String? = nil, status: Status = .ok,
                   updated: Date = now, _ metrics: [Metric]) -> ProviderUsage {
    ProviderUsage(provider: provider, displayName: provider, plan: plan, metrics: metrics,
                  status: status, lastUpdated: updated)
}

private func build(_ u: [ProviderUsage], intervals: [String: TimeInterval] = [:]) -> MeterDocument {
    Meter.build(from: u, now: now, host: "macbook", pollIntervals: intervals)
}

private func row(_ d: MeterDocument, _ id: String) -> MeterRow? { d.rows.first { $0.id == id } }

@Suite struct MeterTests {
    @Test func meterMapsCanonicalWindowsToIds() throws {
        let d = build([usage("opencode", plan: "Go", [
            Metric(label: "5h window", percentUsed: 10, unit: .percent, resetAt: now.addingTimeInterval(2 * hour), windowDuration: 5 * hour),
            Metric(label: "Weekly", percentUsed: 3, unit: .percent, resetAt: now.addingTimeInterval(3 * 86400), windowDuration: week),
            Metric(label: "Monthly", percentUsed: 36, unit: .percent, resetAt: now.addingTimeInterval(10 * 86400), windowDuration: 2_592_000),
        ])])
        #expect(d.schema == 1)
        #expect(d.host == "macbook")
        #expect(d.staleAfterS == 900)
        #expect(d.rows.map(\.id) == ["opencode.5h", "opencode.weekly", "opencode.monthly"])
        #expect(d.rows.map(\.window) == ["5h", "weekly", "monthly"])
        let w = try #require(row(d, "opencode.weekly"))
        #expect(w.provider == "opencode")
        #expect(w.plan == "Go")
        #expect(w.windowS == week)
        #expect(w.active)
        #expect(w.status == "ok")
        #expect(w.ts == now)
    }

    @Test func meterNonCanonicalLabelsUseSlugIds() throws {
        let d = build([
            usage("claude", plan: "max", [
                Metric(label: "5h window", percentUsed: 1, unit: .percent, resetAt: now.addingTimeInterval(hour), windowDuration: 5 * hour),
                Metric(label: "Weekly", percentUsed: 13, unit: .percent, resetAt: now.addingTimeInterval(86400), windowDuration: week),
                Metric(label: "Weekly (Fable)", percentUsed: 0, unit: .percent, resetAt: now.addingTimeInterval(86400), windowDuration: week),
            ]),
            usage("mistral", plan: "API", [
                Metric(label: "API credit", used: 0.1, limit: 30, unit: .usd),
            ]),
            usage("zai", plan: "max", [
                Metric(label: "Web search", used: 55, limit: 4000, unit: .requests, resetAt: now.addingTimeInterval(86400), windowDuration: 2_629_800),
                Metric(label: "Weekly", percentUsed: 35, unit: .percent, resetAt: now.addingTimeInterval(86400), windowDuration: week),
            ]),
        ])
        #expect(row(d, "claude.weekly-fable")?.window == "other")
        #expect(row(d, "claude.weekly") != nil)
        #expect(row(d, "mistral.api-credit")?.window == "credit")
        #expect(row(d, "zai.web-search")?.window == "other")
        #expect(row(d, "zai.weekly")?.usedPct == 35)
        #expect(Set(d.rows.map(\.id)).count == d.rows.count)   // ids unique
    }

    @Test func meterPlanWindowWithoutDurationIsPlan() throws {
        let d = build([usage("kimi", plan: "Allegretto", [
            Metric(label: "Plan window", percentUsed: 2, unit: .percent, resetAt: now.addingTimeInterval(86400)),
        ])])
        let r = try #require(row(d, "kimi.plan"))
        #expect(r.window == "plan")
        #expect(r.windowS == nil)
        #expect(r.elapsedShare == nil)
        #expect(r.paceMargin == nil)
        #expect(r.projectedAtReset == nil)
    }

    @Test func meterKimiSevenDayPlanWindowIsWeekly() throws {
        let d = build([usage("kimi", plan: "Allegretto", [
            Metric(label: "Plan window", percentUsed: 2, unit: .percent, resetAt: now.addingTimeInterval(4 * 86400), windowDuration: week),
        ])])
        #expect(row(d, "kimi.weekly")?.window == "weekly")
    }

    @Test func meterPaceFields() throws {
        // Weekly window, 3 days left of 7 → 4/7 elapsed; 20% used.
        let d = build([usage("zai", [
            Metric(label: "Weekly", percentUsed: 20, unit: .percent, resetAt: now.addingTimeInterval(3 * 86400), windowDuration: week),
        ])])
        let r = try #require(row(d, "zai.weekly"))
        let elapsed = 4.0 / 7.0
        #expect(abs((r.elapsedShare ?? -1) - elapsed) < 1e-9)
        #expect(abs((r.paceMargin ?? -1) - (elapsed - 0.20)) < 1e-9)       // positive = under pace
        #expect(abs((r.projectedAtReset ?? -1) - (0.20 / elapsed)) < 1e-9)
    }

    @Test func meterUsedPctIsNotClamped() throws {
        let d = build([usage("claude", [
            Metric(label: "Weekly", used: 120, limit: 100, unit: .usd, resetAt: now.addingTimeInterval(86400), windowDuration: week),
        ])])
        #expect(row(d, "claude.weekly")?.usedPct == 120)
    }

    @Test func meterProjectionNullTooEarlyInWindow() throws {
        // 1 minute into a 5h window: below PaceStatus.minElapsed.
        let d = build([usage("claude", [
            Metric(label: "5h window", percentUsed: 1, unit: .percent, resetAt: now.addingTimeInterval(5 * hour - 60), windowDuration: 5 * hour),
        ])])
        let r = try #require(row(d, "claude.5h"))
        #expect(r.elapsedShare != nil)
        #expect(r.projectedAtReset == nil)
    }

    @Test func meterSynthesizesInactiveClaude5h() throws {
        let d = build([usage("claude", plan: "max", [
            Metric(label: "Weekly", percentUsed: 13, unit: .percent, resetAt: now.addingTimeInterval(86400), windowDuration: week),
        ])])
        let r = try #require(row(d, "claude.5h"))
        #expect(r.active == false)
        #expect(r.usedPct == 0)
        #expect(r.resetsAt == nil)
        #expect(r.windowS == 5 * hour)
        #expect(r.window == "5h")
        #expect(r.status == "ok")
        #expect(row(d, "claude.weekly")?.active == true)
    }

    @Test func meterDoesNotSynthesizeClaude5hWhenNotOk() throws {
        let d = build([usage("claude", status: .needsLogin, [])])
        #expect(row(d, "claude.5h") == nil)
    }

    @Test func meterSkipsUnlimitedMeters() throws {
        let d = build([usage("minimax", [
            Metric(label: "Weekly", unit: .percent, windowDuration: week, unlimited: true),
            Metric(label: "5h window", percentUsed: 5, unit: .percent, resetAt: now.addingTimeInterval(hour), windowDuration: 5 * hour),
        ])])
        #expect(d.rows.map(\.id) == ["minimax.5h"])
    }

    @Test func meterTsAndStatusPassThroughForStaleReadings() throws {
        let old = now.addingTimeInterval(-3 * hour)
        let d = build([usage("kimi", status: .stale, updated: old, [
            Metric(label: "5h window", percentUsed: 5, unit: .percent, resetAt: now.addingTimeInterval(hour), windowDuration: 5 * hour),
        ])])
        let r = try #require(row(d, "kimi.5h"))
        #expect(r.ts == old)
        #expect(r.status == "stale")
        #expect(d.writtenAt == now)
    }

    @Test func meterPerRowStaleAfterFromPollInterval() throws {
        let m = Metric(label: "5h window", percentUsed: 5, unit: .percent, resetAt: now.addingTimeInterval(hour), windowDuration: 5 * hour)
        let d = build([usage("kimi", [m]), usage("opencode", [m])], intervals: ["kimi": 900, "opencode": 120])
        #expect(row(d, "kimi.5h")?.staleAfterS == 1800)       // 2 × 900
        #expect(row(d, "opencode.5h")?.staleAfterS == 900)    // floor is the top-level 900
    }

    @Test func meterEncodesSnakeCaseIsoAndExplicitNulls() throws {
        let d = build([usage("claude", plan: "max", [
            Metric(label: "Weekly", percentUsed: 13, unit: .percent, resetAt: now.addingTimeInterval(86400), windowDuration: week),
        ])])
        let data = try Meter.encode(d)
        let obj = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(obj["schema"] as? Int == 1)
        #expect(obj["stale_after_s"] as? Double == 900 || obj["stale_after_s"] as? Int == 900)
        #expect((obj["written_at"] as? String)?.hasSuffix("Z") == true)
        let rows = try #require(obj["rows"] as? [[String: Any]])
        let five = try #require(rows.first { $0["id"] as? String == "claude.5h" })
        for key in ["id", "provider", "plan", "window", "used_pct", "window_s", "resets_at", "active",
                    "elapsed_share", "pace_margin", "projected_at_reset", "ts", "status",
                    "authoritative", "stale_after_s"] {
            #expect(five.keys.contains(key), "missing key \(key)")
        }
        #expect(five["resets_at"] is NSNull)
        // And it decodes back.
        let back = try Meter.decode(data)
        #expect(back.rows.count == d.rows.count)
    }

    @Test func meterRowsCarryPeakFields() throws {
        let peakNow = ISO8601DateFormatter().date(from: "2026-12-17T07:00:00Z")!
        let m = Metric(label: "Weekly", percentUsed: 35, unit: .percent,
                       resetAt: peakNow.addingTimeInterval(86400), windowDuration: week)
        let d = Meter.build(from: [usage("zai", updated: peakNow, [m]), usage("kimi", updated: peakNow, [m]),
                                   usage("claude", updated: peakNow, [m])],
                            now: peakNow, host: "macbook", pollIntervals: [:])
        let zai = try #require(row(d, "zai.weekly"))
        #expect(zai.inPeak == true)
        #expect(zai.peakMultiplier == 2.0)
        #expect(zai.peakEndsAt == ISO8601DateFormatter().date(from: "2026-12-17T10:00:00Z"))
        #expect(zai.nextOffpeakAt == zai.peakEndsAt)
        #expect(zai.nextPeakAt == nil)
        #expect(zai.peakModels == nil)
        #expect(row(d, "kimi.weekly")?.inPeak == nil)
        #expect(row(d, "claude.weekly")?.inPeak == false)
        #expect(row(d, "claude.5h")?.inPeak == false)

        let obj = try #require(try JSONSerialization.jsonObject(with: Meter.encode(d)) as? [String: Any])
        let rows = try #require(obj["rows"] as? [[String: Any]])
        let kimi = try #require(rows.first { $0["id"] as? String == "kimi.weekly" })
        for key in ["in_peak", "peak_multiplier", "peak_ends_at", "next_offpeak_at", "next_peak_at", "peak_models"] {
            #expect(kimi[key] is NSNull, "kimi \(key) should be explicit null")
        }
        #expect(try Meter.decode(Meter.encode(d)).rows.first { $0.id == "zai.weekly" }?.inPeak == true)
    }
}
