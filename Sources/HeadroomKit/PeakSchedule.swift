import Foundation

/// Whether a provider's plan burns quota faster right now, from published rules.
public struct PeakStatus: Sendable, Equatable {
    /// True inside a peak window, false outside one or when the plan has no peak, nil when unknown.
    public var inPeak: Bool?
    /// Quota multiplier now: the peak value in peak, 1.0 otherwise, nil when unknown.
    public var multiplier: Double?
    /// End of the current peak window, nil when not in peak.
    public var endsAt: Date?
    /// When off-peak resumes; equals `endsAt`, nil when not in peak.
    public var nextOffpeakAt: Date?
    /// Start of the next peak window, nil when in peak, no peak or unknown.
    public var nextPeakAt: Date?
    /// Model ids the rule covers, nil for all of the plan's models.
    public var models: [String]?
    /// URL of the published rule, nil for unknown providers.
    public var source: String?

    /// Memberwise initializer; every field defaults to nil.
    public init(
        inPeak: Bool? = nil, multiplier: Double? = nil, endsAt: Date? = nil,
        nextOffpeakAt: Date? = nil, nextPeakAt: Date? = nil, models: [String]? = nil,
        source: String? = nil
    ) {
        self.inPeak = inPeak
        self.multiplier = multiplier
        self.endsAt = endsAt
        self.nextOffpeakAt = nextOffpeakAt
        self.nextPeakAt = nextPeakAt
        self.models = models
        self.source = source
    }
}

/// Published peak windows per provider, kept as data in `entries`.
public enum PeakSchedule {
    struct Entry {
        let provider: String
        let timeZone: String
        /// Gregorian weekday numbers, 1 = Sunday.
        ///
        /// Empty means the provider has no peak.
        let weekdays: Set<Int>
        /// [start, end) minutes after local midnight.
        let windows: [Range<Int>]
        let multiplier: Double
        let models: [String]?
        let source: String
    }

    static let entries: [Entry] = [
        Entry(
            provider: "zai", timeZone: "Asia/Singapore", weekdays: [2, 3, 4, 5, 6],
            windows: [840..<1080], multiplier: 2.0, models: nil,
            source: "https://docs.z.ai/devpack/overview"),
        Entry(
            provider: "opencode", timeZone: "UTC", weekdays: [2, 3, 4, 5, 6],
            windows: [60..<240, 360..<600], multiplier: 2.0,
            models: ["deepseek-v4.1-flash", "deepseek-v4-pro", "deepseek-v4.1-flash-fast"],
            source: "https://opencode.ai/inference/go/v1/models"),
        Entry(
            provider: "claude", timeZone: "UTC", weekdays: [], windows: [], multiplier: 1.0,
            models: nil, source: "https://www.anthropic.com/news/higher-limits-spacex"),
    ]

    static let searchDays = 8

    /// The providers among `providers` that are in a peak window at `now`, keyed by provider id.
    public static func inPeak(_ providers: [String], at now: Date) -> [String: PeakStatus] {
        var hot: [String: PeakStatus] = [:]
        for provider in providers {
            let s = status(for: provider, at: now)
            if s.inPeak == true { hot[provider] = s }
        }
        return hot
    }

    /// Tooltip for a flame, such as "Peak hours: 2× quota until 6:00 PM".
    public static func helpText(
        for provider: String, _ status: PeakStatus, timeZone: TimeZone, locale: Locale
    ) -> String {
        var text = "Peak hours"
        if let m = status.multiplier {
            let n = m == m.rounded() ? String(Int(m)) : String(m)
            text += ": \(n)× quota"
        }
        if status.models != nil { text += " for DeepSeek models" }
        if let end = status.endsAt {
            let f = DateFormatter()
            f.locale = locale
            f.timeZone = timeZone
            f.dateStyle = .none
            f.timeStyle = .short
            let time = f.string(from: end).replacingOccurrences(of: "\u{202F}", with: " ")
            text += " until \(time)"
        }
        return text
    }

    /// Peak status for `provider` at `now`; all fields nil for a provider with no published rule.
    public static func status(for provider: String, at now: Date) -> PeakStatus {
        guard let entry = entries.first(where: { $0.provider == provider }) else {
            return PeakStatus()
        }
        var status = PeakStatus(
            inPeak: false, multiplier: 1.0, models: entry.models, source: entry.source)
        guard !entry.weekdays.isEmpty, let tz = TimeZone(identifier: entry.timeZone) else {
            return status
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let today = cal.startOfDay(for: now)

        for offset in 0...searchDays {
            guard let day = cal.date(byAdding: .day, value: offset, to: today),
                entry.weekdays.contains(cal.component(.weekday, from: day))
            else { continue }
            for w in entry.windows {
                guard let start = cal.date(byAdding: .minute, value: w.lowerBound, to: day),
                    let end = cal.date(byAdding: .minute, value: w.upperBound, to: day)
                else { continue }
                if start <= now && now < end {
                    status.inPeak = true
                    status.multiplier = entry.multiplier
                    status.endsAt = end
                    status.nextOffpeakAt = end
                    return status
                }
                if start > now {
                    status.nextPeakAt = start
                    return status
                }
            }
        }
        return status
    }
}
