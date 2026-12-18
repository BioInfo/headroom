import Foundation
import Testing

@testable import HeadroomKit

// Every request answers 429 with `Retry-After: 120`. No mutable state, so parallel tests share it safely.
private final class TooManyRequests: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let resp = HTTPURLResponse(
            url: request.url!, statusCode: 429, httpVersion: "HTTP/1.1",
            headerFields: ["Retry-After": "120"])!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("{}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

private func session429() -> URLSession {
    let cfg = URLSessionConfiguration.ephemeral
    cfg.protocolClasses = [TooManyRequests.self]
    return URLSession(configuration: cfg)
}

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

// MARK: until

@Test func backoffNilWhenNot429() {
    let ok: Date? = RateLimitBackoff.until(statusCode: 200, retryAfter: "120", now: t0)
    let server: Date? = RateLimitBackoff.until(statusCode: 500, retryAfter: nil, now: t0)
    #expect(ok == nil)
    #expect(server == nil)
}

@Test func backoffHonoursRetryAfterSeconds() {
    let d: Date? = RateLimitBackoff.until(statusCode: 429, retryAfter: "120", now: t0)
    #expect(d == t0.addingTimeInterval(120))
}

@Test func backoffDefaultsWhenHeaderMissingOrBad() {
    let missing: Date? = RateLimitBackoff.until(statusCode: 429, retryAfter: nil, now: t0)
    let empty: Date? = RateLimitBackoff.until(statusCode: 429, retryAfter: "", now: t0)
    let junk: Date? = RateLimitBackoff.until(statusCode: 429, retryAfter: "soon", now: t0)
    let expected: Date = t0.addingTimeInterval(RateLimitBackoff.defaultHold)
    #expect(RateLimitBackoff.defaultHold == 900)
    #expect(missing == expected)
    #expect(empty == expected)
    #expect(junk == expected)
}

// A non-finite number ("nan", "inf") parses as a Double; NaN slips through min/max and makes a Date
// no hold check can compare against. Treat every non-finite value as unparseable.
@Test func backoffDefaultsOnNonFiniteSeconds() {
    let expected: Date = t0.addingTimeInterval(RateLimitBackoff.defaultHold)
    for raw in ["nan", "NaN", "inf", "-inf", "infinity"] {
        let d: Date? = RateLimitBackoff.until(statusCode: 429, retryAfter: raw, now: t0)
        #expect(d == expected, "Retry-After: \(raw)")
    }
}

@Test func backoffClampsSeconds() {
    let short: Date? = RateLimitBackoff.until(statusCode: 429, retryAfter: "5", now: t0)
    let long: Date? = RateLimitBackoff.until(statusCode: 429, retryAfter: "999999", now: t0)
    let minHold: TimeInterval = RateLimitBackoff.minHold
    let maxHold: TimeInterval = RateLimitBackoff.maxHold
    #expect(minHold == 60)
    #expect(maxHold == 21600)
    #expect(short == t0.addingTimeInterval(60))
    #expect(long == t0.addingTimeInterval(21600))
}

@Test func backoffParsesHTTPDate() {
    // 2015-10-21 07:28:00 GMT = 1445412480.
    let target = Date(timeIntervalSince1970: 1_445_412_480)
    let now = target.addingTimeInterval(-300)
    let d: Date? = RateLimitBackoff.until(statusCode: 429, retryAfter: "Wed, 21 Oct 2015 07:28:00 GMT", now: now)
    #expect(d == target)
    // A date already past clamps up to the minimum hold.
    let late: Date? = RateLimitBackoff.until(
        statusCode: 429, retryAfter: "Wed, 21 Oct 2015 07:28:00 GMT",
        now: target.addingTimeInterval(10))
    #expect(late == target.addingTimeInterval(10 + 60))
}

// MARK: isDue

@Test func isDueRespectsHoldEvenWhenForced() {
    let held: Bool = RateLimitBackoff.isDue(
        lastCollected: nil, interval: 600,
        holdUntil: t0.addingTimeInterval(30), force: true, now: t0)
    let expired: Bool = RateLimitBackoff.isDue(
        lastCollected: t0, interval: 600,
        holdUntil: t0.addingTimeInterval(-1), force: true, now: t0)
    #expect(held == false)
    #expect(expired == true)
}

@Test func isDueKeepsTheCadenceRule() {
    let never: Bool = RateLimitBackoff.isDue(lastCollected: nil, interval: 600, holdUntil: nil, force: false, now: t0)
    let recent: Bool = RateLimitBackoff.isDue(
        lastCollected: t0.addingTimeInterval(-100), interval: 600,
        holdUntil: nil, force: false, now: t0)
    let slack: Bool = RateLimitBackoff.isDue(
        lastCollected: t0.addingTimeInterval(-596), interval: 600,
        holdUntil: nil, force: false, now: t0)
    let forced: Bool = RateLimitBackoff.isDue(lastCollected: t0, interval: 600, holdUntil: nil, force: true, now: t0)
    #expect(never == true)
    #expect(recent == false)
    #expect(slack == true)
    #expect(forced == true)
}

// MARK: ProviderUsage.retryAfter

@Test func retryAfterIsOptionalInJSON() throws {
    var u = ProviderUsage(provider: "x", displayName: "X", status: .error)
    let none: Date? = u.retryAfter
    #expect(none == nil)
    let plain = String(decoding: try JSONEncoder().encode(u), as: UTF8.self)
    #expect(!plain.contains("retryAfter"))
    u.retryAfter = t0
    let back = try JSONDecoder().decode(ProviderUsage.self, from: try JSONEncoder().encode(u))
    let decoded: Date? = back.retryAfter
    #expect(decoded == t0)
}

// MARK: collectors on 429

private func expectHeld(_ u: ProviderUsage, before: Date, after: Date) {
    let hold: Date? = u.retryAfter
    #expect(u.status == .error)
    #expect(hold != nil)
    if let hold {
        #expect(hold >= before.addingTimeInterval(119))
        #expect(hold <= after.addingTimeInterval(121))
    }
}

@Test func kimiBacksOffOn429() async throws {
    let before = Date()
    let u = try await KimiCollector(session: session429(), token: "t").collect()
    expectHeld(u, before: before, after: Date())
}

@Test func miniMaxBacksOffOn429() async throws {
    let before = Date()
    let u = try await MiniMaxCollector(session: session429(), key: "k").collect()
    expectHeld(u, before: before, after: Date())
}

@Test func mistralBacksOffOn429() async throws {
    let before = Date()
    let u = try await MistralCollector(session: session429(), token: "t").collect()
    expectHeld(u, before: before, after: Date())
}

@Test func openCodeBacksOffOn429() async throws {
    let before = Date()
    let u = try await OpenCodeCollector(session: session429(), token: "t").collect()
    expectHeld(u, before: before, after: Date())
}

@Test func codexBacksOffOn429() async throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("hr-006-codex-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let auth = dir.appendingPathComponent("auth.json")
    try Data(#"{"tokens":{"access_token":"t","account_id":"a"}}"#.utf8).write(to: auth)
    let before = Date()
    let u = try await CodexCollector(authPath: auth, session: session429()).collect()
    expectHeld(u, before: before, after: Date())
}

@Test func claudeBacksOffOn429() async throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("hr-006-claude-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let path = dir.appendingPathComponent(".credentials.json")
    try Data(#"{"claudeAiOauth":{"accessToken":"t","subscriptionType":"max","expiresAt":4102444800000}}"#.utf8)
        .write(to: path)
    let before = Date()
    let u = try await ClaudeCollector(
        credentialsPath: path,
        keychainService: "Headroom-no-such-service-\(UUID().uuidString)",
        session: session429()
    ).collect()
    expectHeld(u, before: before, after: Date())
}
