import Foundation

/// One flat row per plan window, for the factory's subscription meter.
public struct MeterRow: Codable, Sendable, Equatable {
    public let id: String
    public let provider: String
    public let plan: String?
    public let window: String
    public let usedPct: Double
    public let windowS: Double?
    public let resetsAt: Date?
    public let active: Bool
    public let elapsedShare: Double?
    public let paceMargin: Double?
    public let projectedAtReset: Double?
    public let ts: Date
    public let status: String
    public let authoritative: Bool
    public let staleAfterS: Double
    /// Peak fields mirror `PeakStatus`; nil means the provider has no published rule.
    public let inPeak: Bool?
    /// Quota multiplier now (peak value in peak, 1.0 otherwise).
    public let peakMultiplier: Double?
    /// End of the current peak window.
    public let peakEndsAt: Date?
    /// When off-peak resumes.
    public let nextOffpeakAt: Date?
    /// Start of the next peak window.
    public let nextPeakAt: Date?
    /// Models the peak rule covers, nil for all.
    public let peakModels: [String]?

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, provider, plan, window, active, ts, status, authoritative
        case inPeak = "in_peak"
        case peakMultiplier = "peak_multiplier"
        case peakEndsAt = "peak_ends_at"
        case nextOffpeakAt = "next_offpeak_at"
        case nextPeakAt = "next_peak_at"
        case peakModels = "peak_models"
        case usedPct = "used_pct"
        case windowS = "window_s"
        case resetsAt = "resets_at"
        case elapsedShare = "elapsed_share"
        case paceMargin = "pace_margin"
        case projectedAtReset = "projected_at_reset"
        case staleAfterS = "stale_after_s"
    }

    public init(
        id: String, provider: String, plan: String?, window: String, usedPct: Double,
        windowS: Double?, resetsAt: Date?, active: Bool, elapsedShare: Double?,
        paceMargin: Double?, projectedAtReset: Double?, ts: Date, status: String,
        authoritative: Bool, staleAfterS: Double,
        inPeak: Bool? = nil, peakMultiplier: Double? = nil, peakEndsAt: Date? = nil,
        nextOffpeakAt: Date? = nil, nextPeakAt: Date? = nil, peakModels: [String]? = nil
    ) {
        self.id = id
        self.provider = provider
        self.plan = plan
        self.window = window
        self.usedPct = usedPct
        self.windowS = windowS
        self.resetsAt = resetsAt
        self.active = active
        self.elapsedShare = elapsedShare
        self.paceMargin = paceMargin
        self.projectedAtReset = projectedAtReset
        self.ts = ts
        self.status = status
        self.authoritative = authoritative
        self.staleAfterS = staleAfterS
        self.inPeak = inPeak
        self.peakMultiplier = peakMultiplier
        self.peakEndsAt = peakEndsAt
        self.nextOffpeakAt = nextOffpeakAt
        self.nextPeakAt = nextPeakAt
        self.peakModels = peakModels
    }

    /// Peak keys are optional so files written before they existed still decode.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        provider = try c.decode(String.self, forKey: .provider)
        plan = try c.decodeIfPresent(String.self, forKey: .plan)
        window = try c.decode(String.self, forKey: .window)
        usedPct = try c.decode(Double.self, forKey: .usedPct)
        windowS = try c.decodeIfPresent(Double.self, forKey: .windowS)
        resetsAt = try c.decodeIfPresent(Date.self, forKey: .resetsAt)
        active = try c.decode(Bool.self, forKey: .active)
        elapsedShare = try c.decodeIfPresent(Double.self, forKey: .elapsedShare)
        paceMargin = try c.decodeIfPresent(Double.self, forKey: .paceMargin)
        projectedAtReset = try c.decodeIfPresent(Double.self, forKey: .projectedAtReset)
        ts = try c.decode(Date.self, forKey: .ts)
        status = try c.decode(String.self, forKey: .status)
        authoritative = try c.decode(Bool.self, forKey: .authoritative)
        staleAfterS = try c.decode(Double.self, forKey: .staleAfterS)
        inPeak = try c.decodeIfPresent(Bool.self, forKey: .inPeak)
        peakMultiplier = try c.decodeIfPresent(Double.self, forKey: .peakMultiplier)
        peakEndsAt = try c.decodeIfPresent(Date.self, forKey: .peakEndsAt)
        nextOffpeakAt = try c.decodeIfPresent(Date.self, forKey: .nextOffpeakAt)
        nextPeakAt = try c.decodeIfPresent(Date.self, forKey: .nextPeakAt)
        peakModels = try c.decodeIfPresent([String].self, forKey: .peakModels)
    }

    /// Optionals are written as explicit `null`, so a reader can tell "no value" from a missing key.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(provider, forKey: .provider)
        try c.encode(plan, forKey: .plan)
        try c.encode(window, forKey: .window)
        try c.encode(usedPct, forKey: .usedPct)
        try c.encode(windowS, forKey: .windowS)
        try c.encode(resetsAt, forKey: .resetsAt)
        try c.encode(active, forKey: .active)
        try c.encode(elapsedShare, forKey: .elapsedShare)
        try c.encode(paceMargin, forKey: .paceMargin)
        try c.encode(projectedAtReset, forKey: .projectedAtReset)
        try c.encode(ts, forKey: .ts)
        try c.encode(status, forKey: .status)
        try c.encode(authoritative, forKey: .authoritative)
        try c.encode(staleAfterS, forKey: .staleAfterS)
        try c.encode(inPeak, forKey: .inPeak)
        try c.encode(peakMultiplier, forKey: .peakMultiplier)
        try c.encode(peakEndsAt, forKey: .peakEndsAt)
        try c.encode(nextOffpeakAt, forKey: .nextOffpeakAt)
        try c.encode(nextPeakAt, forKey: .nextPeakAt)
        try c.encode(peakModels, forKey: .peakModels)
    }
}

/// One provider's place in the "use next" ranking.
public struct UseNextEntry: Codable, Sendable, Equatable {
    public let provider: String
    public let score: Double
    public let limitingId: String
    public let remainingPct: Double
    public let hoursToReset: Double
    public let inPeak: Bool?
    public let peakMultiplier: Double?

    enum CodingKeys: String, CodingKey, CaseIterable {
        case provider, score
        case limitingId = "limiting_id"
        case remainingPct = "remaining_pct"
        case hoursToReset = "hours_to_reset"
        case inPeak = "in_peak"
        case peakMultiplier = "peak_multiplier"
    }

    public init(
        provider: String, score: Double, limitingId: String, remainingPct: Double,
        hoursToReset: Double, inPeak: Bool?, peakMultiplier: Double?
    ) {
        self.provider = provider
        self.score = score
        self.limitingId = limitingId
        self.remainingPct = remainingPct
        self.hoursToReset = hoursToReset
        self.inPeak = inPeak
        self.peakMultiplier = peakMultiplier
    }

    /// Optionals are written as explicit `null`.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(provider, forKey: .provider)
        try c.encode(score, forKey: .score)
        try c.encode(limitingId, forKey: .limitingId)
        try c.encode(remainingPct, forKey: .remainingPct)
        try c.encode(hoursToReset, forKey: .hoursToReset)
        try c.encode(inPeak, forKey: .inPeak)
        try c.encode(peakMultiplier, forKey: .peakMultiplier)
    }
}

public struct MeterDocument: Codable, Sendable, Equatable {
    public let schema: Int
    public let writtenAt: Date
    public let host: String
    public let staleAfterS: Double
    public let rows: [MeterRow]
    public let useNext: [UseNextEntry]

    enum CodingKeys: String, CodingKey, CaseIterable {
        case schema, host, rows
        case writtenAt = "written_at"
        case staleAfterS = "stale_after_s"
        case useNext = "use_next"
    }

    public init(
        schema: Int, writtenAt: Date, host: String, staleAfterS: Double, rows: [MeterRow],
        useNext: [UseNextEntry] = []
    ) {
        self.schema = schema
        self.writtenAt = writtenAt
        self.host = host
        self.staleAfterS = staleAfterS
        self.rows = rows
        self.useNext = useNext
    }

    /// `use_next` is optional so files written before it existed still decode.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schema = try c.decode(Int.self, forKey: .schema)
        writtenAt = try c.decode(Date.self, forKey: .writtenAt)
        host = try c.decode(String.self, forKey: .host)
        staleAfterS = try c.decode(Double.self, forKey: .staleAfterS)
        rows = try c.decode([MeterRow].self, forKey: .rows)
        useNext = try c.decodeIfPresent([UseNextEntry].self, forKey: .useNext) ?? []
    }
}

public enum Meter {
    public static let schema = 1
    public static let defaultStaleAfter: TimeInterval = 900

    /// The JSON keys the encoder writes for a document and for a row, from the `CodingKeys`.
    public static var documentedKeys: (top: Set<String>, row: Set<String>) {
        (
            Set(MeterDocument.CodingKeys.allCases.map(\.stringValue)),
            Set(MeterRow.CodingKeys.allCases.map(\.stringValue))
        )
    }

    /// The JSON keys the encoder writes for a `use_next` entry.
    public static var useNextKeys: Set<String> {
        Set(UseNextEntry.CodingKeys.allCases.map(\.stringValue))
    }

    private static let useNextWindows: Set<String> = ["5h", "weekly", "monthly", "plan"]

    /// Ranks providers by remaining share per hour until the limiting window resets, peak discounted.
    public static func useNext(rows: [MeterRow], now: Date) -> [UseNextEntry] {
        func remaining(_ r: MeterRow) -> Double { max(100 - r.usedPct, 0) }
        var limiting: [String: MeterRow] = [:]
        for r in rows {
            guard r.status == "ok", r.active, now.timeIntervalSince(r.ts) <= r.staleAfterS,
                useNextWindows.contains(r.window), let reset = r.resetsAt, reset > now
            else { continue }
            if let cur = limiting[r.provider], let curReset = cur.resetsAt {
                let a = remaining(r)
                let b = remaining(cur)
                if a < b || (a == b && reset < curReset) { limiting[r.provider] = r }
            } else {
                limiting[r.provider] = r
            }
        }
        let entries: [UseNextEntry] = limiting.values.compactMap { r in
            let rem = remaining(r)
            guard rem >= 2, let reset = r.resetsAt else { return nil }
            let hours = reset.timeIntervalSince(now) / 3600
            let score = (rem / 100) / max(hours, 0.25) / (r.peakMultiplier ?? 1)
            return UseNextEntry(
                provider: r.provider, score: score, limitingId: r.id, remainingPct: rem,
                hoursToReset: hours, inPeak: r.inPeak, peakMultiplier: r.peakMultiplier)
        }
        return entries.sorted { $0.score != $1.score ? $0.score > $1.score : $0.provider < $1.provider }
    }

    private static let genericLabels: Set<String> = ["5h window", "weekly", "monthly", "plan window"]

    public static func build(
        from usages: [ProviderUsage], now: Date, host: String,
        pollIntervals: [String: TimeInterval]
    ) -> MeterDocument {
        var rows: [MeterRow] = []
        var seen = Set<String>()

        func add(_ row: MeterRow) {
            let peak = PeakSchedule.status(for: row.provider, at: now)
            var id = row.id
            var n = 2
            while seen.contains(id) {
                id = "\(row.id)-\(n)"
                n += 1
            }
            seen.insert(id)
            rows.append(
                MeterRow(
                    id: id, provider: row.provider, plan: row.plan, window: row.window,
                    usedPct: row.usedPct, windowS: row.windowS, resetsAt: row.resetsAt,
                    active: row.active, elapsedShare: row.elapsedShare,
                    paceMargin: row.paceMargin, projectedAtReset: row.projectedAtReset,
                    ts: row.ts, status: row.status, authoritative: row.authoritative,
                    staleAfterS: row.staleAfterS, inPeak: peak.inPeak,
                    peakMultiplier: peak.multiplier, peakEndsAt: peak.endsAt,
                    nextOffpeakAt: peak.nextOffpeakAt, nextPeakAt: peak.nextPeakAt,
                    peakModels: peak.models))
        }

        for u in usages {
            let stale = max(defaultStaleAfter, 2 * (pollIntervals[u.provider] ?? 0))
            var providerRows: [MeterRow] = []
            for m in u.metrics where !m.unlimited {
                guard let used = m.severityFraction else { continue }
                let (window, key) = windowAndKey(m)
                var elapsed: Double?
                if let reset = m.resetAt, let dur = m.windowDuration, dur > 0 {
                    elapsed = min(max(now.timeIntervalSince(reset.addingTimeInterval(-dur)) / dur, 0), 1)
                }
                let projected = elapsed.flatMap { $0 >= PaceStatus.minElapsed ? used / $0 : nil }
                providerRows.append(
                    MeterRow(
                        id: "\(u.provider).\(key)", provider: u.provider, plan: u.plan, window: window,
                        usedPct: used * 100, windowS: m.windowDuration, resetsAt: m.resetAt, active: true,
                        elapsedShare: elapsed, paceMargin: elapsed.map { $0 - used },
                        projectedAtReset: projected, ts: u.lastUpdated, status: u.status.rawValue,
                        authoritative: m.authoritative, staleAfterS: stale))
            }
            if u.provider == "claude", u.status == .ok, !providerRows.contains(where: { $0.id == "claude.5h" }) {
                providerRows.insert(
                    MeterRow(
                        id: "claude.5h", provider: "claude", plan: u.plan, window: "5h", usedPct: 0,
                        windowS: 18000, resetsAt: nil, active: false, elapsedShare: nil, paceMargin: nil,
                        projectedAtReset: nil, ts: u.lastUpdated, status: u.status.rawValue,
                        authoritative: true, staleAfterS: stale), at: 0)
            }
            providerRows.forEach(add)
        }
        return MeterDocument(
            schema: schema, writtenAt: now, host: host,
            staleAfterS: defaultStaleAfter, rows: rows, useNext: useNext(rows: rows, now: now))
    }

    private static func windowAndKey(_ m: Metric) -> (window: String, key: String) {
        let label = m.label.lowercased()
        if genericLabels.contains(label) {
            let w: String
            switch m.windowDuration {
            case 18000: w = "5h"
            case 604800: w = "weekly"
            case let d? where (2_500_000...2_700_000).contains(d): w = "monthly"
            case nil: w = "plan"
            default: w = "other"
            }
            if w != "other" { return (w, w) }
        }
        let window = (m.unit == .usd && m.windowDuration == nil) ? "credit" : "other"
        return (window, slug(m.label))
    }

    private static func slug(_ s: String) -> String {
        let parts = s.lowercased().split { !($0.isLetter || $0.isNumber) }
        return parts.isEmpty ? "meter" : parts.joined(separator: "-")
    }

    private static func encoder() -> JSONEncoder {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return enc
    }

    public static func encode(_ doc: MeterDocument) throws -> Data {
        try encoder().encode(doc)
    }

    public static func decode(_ data: Data) throws -> MeterDocument {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try dec.decode(MeterDocument.self, from: data)
    }
}
