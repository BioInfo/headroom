import Testing
import Foundation
@testable import HeadroomKit

// 2026-12-17 is a Thursday. z.ai's peak is 14:00-18:00 Singapore (06:00-10:00 UTC) on weekdays;
// OpenCode Go's DeepSeek peak is 01:00-04:00 and 06:00-10:00 UTC on weekdays.

private func utc(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }

@Suite struct PeakScheduleTests {
    @Test func zaiInPeak() {
        let s = PeakSchedule.status(for: "zai", at: utc("2026-12-17T07:00:00Z"))
        #expect(s.inPeak == true)
        #expect(s.multiplier == 2.0)
        #expect(s.endsAt == utc("2026-12-17T10:00:00Z"))
        #expect(s.nextOffpeakAt == utc("2026-12-17T10:00:00Z"))
        #expect(s.nextPeakAt == nil)
        #expect(s.models == nil)
        #expect(s.source?.contains("docs.z.ai") == true)
    }

    @Test func zaiWindowIsEndExclusive() {
        #expect(PeakSchedule.status(for: "zai", at: utc("2026-12-17T06:00:00Z")).inPeak == true)
        #expect(PeakSchedule.status(for: "zai", at: utc("2026-12-17T10:00:00Z")).inPeak == false)
    }

    @Test func zaiOffPeakPointsAtTomorrow() {
        let s = PeakSchedule.status(for: "zai", at: utc("2026-12-17T11:00:00Z"))
        #expect(s.inPeak == false)
        #expect(s.multiplier == 1.0)
        #expect(s.endsAt == nil)
        #expect(s.nextOffpeakAt == nil)
        #expect(s.nextPeakAt == utc("2026-12-18T06:00:00Z"))
    }

    @Test func zaiFridayEveningNextPeakIsMonday() {
        let s = PeakSchedule.status(for: "zai", at: utc("2026-12-18T11:00:00Z"))
        #expect(s.nextPeakAt == utc("2026-12-21T06:00:00Z"))
    }

    @Test func zaiWeekendIsOffPeak() {
        let s = PeakSchedule.status(for: "zai", at: utc("2026-12-19T07:00:00Z"))
        #expect(s.inPeak == false)
        #expect(s.multiplier == 1.0)
    }

    @Test func opencodeFirstWindowAndModels() {
        let s = PeakSchedule.status(for: "opencode", at: utc("2026-12-17T02:00:00Z"))
        #expect(s.inPeak == true)
        #expect(s.multiplier == 2.0)
        #expect(s.endsAt == utc("2026-12-17T04:00:00Z"))
        #expect(Set(s.models ?? []) == ["deepseek-v4.1-flash", "deepseek-v4-pro", "deepseek-v4.1-flash-fast"])
        #expect(s.source?.contains("opencode.ai") == true)
    }

    @Test func opencodeGapBetweenWindows() {
        let s = PeakSchedule.status(for: "opencode", at: utc("2026-12-17T05:00:00Z"))
        #expect(s.inPeak == false)
        #expect(s.nextPeakAt == utc("2026-12-17T06:00:00Z"))
        let second = PeakSchedule.status(for: "opencode", at: utc("2026-12-17T09:30:00Z"))
        #expect(second.inPeak == true)
        #expect(second.endsAt == utc("2026-12-17T10:00:00Z"))
    }

    @Test func claudeHasNoPeak() {
        for t in ["2026-12-17T15:00:00Z", "2026-12-19T03:00:00Z"] {
            let s = PeakSchedule.status(for: "claude", at: utc(t))
            #expect(s.inPeak == false)
            #expect(s.multiplier == 1.0)
            #expect(s.nextPeakAt == nil)
            #expect(s.source?.contains("anthropic.com") == true)
        }
    }

    @Test func unknownProvidersAreNilNotFalse() {
        for p in ["kimi", "codex", "mistral", "minimax", "grok", "something-new"] {
            let s = PeakSchedule.status(for: p, at: utc("2026-12-17T07:00:00Z"))
            #expect(s.inPeak == nil, "\(p)")
            #expect(s.multiplier == nil, "\(p)")
            #expect(s.nextPeakAt == nil, "\(p)")
            #expect(s.source == nil, "\(p)")
        }
    }
}
