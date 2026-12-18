import Foundation

/// How long to leave a provider alone after it answered HTTP 429.
///
/// A rate-limited provider must not be hammered: retrying on the next normal tick is how a
/// short throttle turns into a long ban. The response's `Retry-After` header is the server
/// saying when it will talk again, so we honour it, clamped to a sane band so a missing or
/// hostile value can neither spin us nor park us for a day.
public enum RateLimitBackoff {
    /// Hold when the server gives no usable hint.
    public static let defaultHold: TimeInterval = 900
    /// Never retry sooner than this, even if the server says so.
    public static let minHold: TimeInterval = 60
    /// Never hold longer than this, even if the server asks.
    public static let maxHold: TimeInterval = 21600

    /// When to poll a provider again, or `nil` when the response wasn't a 429.
    ///
    /// `retryAfter` is the raw `Retry-After` header: either whole seconds (`"120"`) or an
    /// IMF-fixdate (`"Wed, 21 Oct 2015 07:28:00 GMT"`). Anything else falls back to
    /// `defaultHold`.
    public static func until(statusCode: Int, retryAfter: String?, now: Date) -> Date? {
        guard statusCode == 429 else { return nil }
        guard let raw = retryAfter?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return now.addingTimeInterval(defaultHold)
        }
        let requested: TimeInterval
        if let seconds = TimeInterval(raw), seconds.isFinite {  // "nan" parses, and NaN survives min/max
            requested = seconds
        } else if let date = httpDate(raw) {
            requested = date.timeIntervalSince(now)
        } else {
            return now.addingTimeInterval(defaultHold)
        }
        let hold = min(max(requested, minHold), maxHold)
        return now.addingTimeInterval(hold)
    }

    /// Whether a provider should be polled now.
    ///
    /// A hold wins over everything, including `force`: a manual or wake refresh during a hold
    /// is exactly how a client gets 429'd again. Otherwise it's the usual cadence rule, with
    /// the 5 s slack the refresh loop already uses so a tick that lands a hair early isn't
    /// skipped.
    public static func isDue(
        lastCollected: Date?, interval: TimeInterval, holdUntil: Date?, force: Bool, now: Date
    ) -> Bool {
        if let holdUntil, now < holdUntil { return false }
        if force { return true }
        guard let lastCollected else { return true }
        return now.timeIntervalSince(lastCollected) >= interval - 5
    }

    // MARK: - IMF-fixdate

    /// The `Retry-After` header's date form is IMF-fixdate per RFC 7231.
    ///
    /// `en_US_POSIX` keeps it independent of the user's locale, and GMT of their time zone.
    static func httpDate(_ string: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "GMT")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return f.date(from: string)
    }
}
