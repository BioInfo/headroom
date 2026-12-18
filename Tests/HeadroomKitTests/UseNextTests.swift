import Testing
import Foundation
@testable import HeadroomKit

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private let hour: TimeInterval = 3600

private func row(_ id: String, used: Double, resetsIn: TimeInterval?, window: String = "weekly",
                 status: String = "ok", active: Bool = true, age: TimeInterval = 0,
                 inPeak: Bool? = nil, mult: Double? = nil) -> MeterRow {
    let provider = String(id.split(separator: ".")[0])
    return MeterRow(id: id, provider: provider, plan: nil, window: window, usedPct: used,
                    windowS: 604800, resetsAt: resetsIn.map { now.addingTimeInterval($0) }, active: active,
                    elapsedShare: nil, paceMargin: nil, projectedAtReset: nil, ts: now.addingTimeInterval(-age),
                    status: status, authoritative: true, staleAfterS: 900, inPeak: inPeak, peakMultiplier: mult)
}

@Suite struct UseNextTests {
    @Test func limitingRowIsTheTightestWindow() throws {
        let r = Meter.useNext(rows: [row("zai.5h", used: 10, resetsIn: 2 * hour, window: "5h"),
                                     row("zai.weekly", used: 60, resetsIn: 48 * hour)], now: now)
        let e = try #require(r.first)
        #expect(e.provider == "zai")
        #expect(e.limitingId == "zai.weekly")
        #expect(e.remainingPct == 40)
        #expect(abs(e.hoursToReset - 48) < 1e-9)
        #expect(abs(e.score - 0.40 / 48) < 1e-12)
    }

    @Test func useItOrLoseItRanksSoonResetsFirst() {
        let r = Meter.useNext(rows: [row("kimi.weekly", used: 70, resetsIn: 1 * hour),
                                     row("opencode.weekly", used: 20, resetsIn: 120 * hour)], now: now)
        #expect(r.map(\UseNextEntry.provider) == ["kimi", "opencode"])
    }

    @Test func peakMultiplierDividesTheScore() throws {
        let r = Meter.useNext(rows: [row("zai.weekly", used: 50, resetsIn: 10 * hour, inPeak: true, mult: 2),
                                     row("kimi.weekly", used: 50, resetsIn: 10 * hour)], now: now)
        #expect(r.map(\UseNextEntry.provider) == ["kimi", "zai"])
        let zai = try #require(r.last)
        #expect(zai.inPeak == true)
        #expect(zai.peakMultiplier == 2)
        #expect(abs(zai.score - 0.5 / 10 / 2) < 1e-12)
    }

    @Test func hoursFloorAtAQuarter() throws {
        let e = try #require(Meter.useNext(rows: [row("kimi.5h", used: 0, resetsIn: 60, window: "5h")], now: now).first)
        #expect(abs(e.score - 1.0 / 0.25) < 1e-12)
    }

    @Test func exhaustedStaleInactiveAndOddWindowsAreSkipped() {
        let r = Meter.useNext(rows: [
            row("claude.5h", used: 0, resetsIn: nil, window: "5h", active: false),
            row("claude.weekly", used: 99, resetsIn: 24 * hour),            // 1% left: exhausted
            row("kimi.weekly", used: 10, resetsIn: 24 * hour, age: 3600),   // stale
            row("codex.weekly", used: 10, resetsIn: 24 * hour, status: "error"),
            row("mistral.api-credit", used: 1, resetsIn: 24 * hour, window: "credit"),
            row("zai.weekly", used: 10, resetsIn: -hour),                    // reset already passed
        ], now: now)
        #expect(r.isEmpty)
    }

    @Test func tiesBreakByProviderId() {
        let r = Meter.useNext(rows: [row("zai.weekly", used: 50, resetsIn: 10 * hour),
                                     row("kimi.weekly", used: 50, resetsIn: 10 * hour)], now: now)
        #expect(r.map(\UseNextEntry.provider) == ["kimi", "zai"])
    }

    @Test func buildIncludesUseNextAndItRoundTrips() throws {
        let u = ProviderUsage(provider: "kimi", displayName: "Kimi", metrics: [
            Metric(label: "5h window", percentUsed: 10, unit: .percent, resetAt: now.addingTimeInterval(hour), windowDuration: 18000),
        ], lastUpdated: now)
        let d = Meter.build(from: [u], now: now, host: "h", pollIntervals: [:])
        #expect(d.useNext.map(\UseNextEntry.provider) == ["kimi"])
        let obj = try #require(try JSONSerialization.jsonObject(with: Meter.encode(d)) as? [String: Any])
        let first = try #require((obj["use_next"] as? [[String: Any]])?.first)
        for k in ["provider", "score", "limiting_id", "remaining_pct", "hours_to_reset", "in_peak", "peak_multiplier"] {
            #expect(first.keys.contains(k), "missing \(k)")
        }
        #expect(first["in_peak"] is NSNull)
        #expect(try Meter.decode(Meter.encode(d)).useNext.count == 1)
    }

    @Test func oldFilesWithoutUseNextDecode() throws {
        let old = #"{"schema":1,"written_at":"2026-12-17T08:31:00Z","host":"h","stale_after_s":900,"rows":[]}"#
        #expect(try Meter.decode(Data(old.utf8)).useNext.isEmpty)
    }
}
