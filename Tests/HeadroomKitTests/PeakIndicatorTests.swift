import Testing
import Foundation
@testable import HeadroomKit

private func utc(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }
private let posix = Locale(identifier: "en_US_POSIX")

@Suite struct PeakIndicatorTests {
    @Test func onlyProvidersInPeakAreReturned() {
        // Thursday 07:00 UTC: z.ai peak (15:00 Singapore) and OpenCode's second DeepSeek window.
        let all = ["claude", "zai", "kimi", "opencode", "codex"]
        let hot = PeakSchedule.inPeak(all, at: utc("2026-12-17T07:00:00Z"))
        #expect(Set(hot.keys) == ["zai", "opencode"])
        #expect(hot["zai"]?.inPeak == true)
        #expect(hot["claude"] == nil)
        #expect(hot["kimi"] == nil)
    }

    @Test func claudeNeverLightsDuringTheOldGuessWindow() {
        // Thursday 10:00 ET = 15:00 UTC: inside the old 08:00-14:00 ET guess, outside every published rule.
        let hot = PeakSchedule.inPeak(["claude", "claude-acct-personal", "zai", "opencode"], at: utc("2026-12-17T15:00:00Z"))
        #expect(hot.isEmpty)
    }

    @Test func helpTextForAWholePlanRule() {
        let at = utc("2026-12-17T07:00:00Z")
        let s = PeakSchedule.status(for: "zai", at: at)
        let text = PeakSchedule.helpText(for: "zai", s, timeZone: TimeZone(identifier: "America/New_York")!, locale: posix)
        #expect(text == "Peak hours: 2× quota until 5:00 AM")
    }

    @Test func helpTextNamesTheModelsWhenScoped() {
        let at = utc("2026-12-17T02:00:00Z")
        let s = PeakSchedule.status(for: "opencode", at: at)
        let text = PeakSchedule.helpText(for: "opencode", s, timeZone: TimeZone(identifier: "UTC")!, locale: posix)
        #expect(text == "Peak hours: 2× quota for DeepSeek models until 4:00 AM")
    }

    @Test func helpTextHasNoDashes() {
        let s = PeakSchedule.status(for: "zai", at: utc("2026-12-17T07:00:00Z"))
        let text = PeakSchedule.helpText(for: "zai", s, timeZone: .gmt, locale: posix)
        #expect(!text.contains("-") && !text.contains("–") && !text.contains("—"))
    }
}
