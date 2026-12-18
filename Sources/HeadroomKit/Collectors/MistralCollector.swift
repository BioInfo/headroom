import Foundation

/// Mistral API credit headroom collector — API key, no browser.
///
///   GET https://api.mistral.ai/v1/billing/budget   header  Authorization: Bearer <Mistral key>
///
/// Documented (beta Billing API, needs the `see_org_inference_usage` permission, which an
/// org-admin API key has; verified live 2026-12-02):
///   `{"vibe_budget":{"usage_percentage":0.0,"initial_budget":300.0,"currency":"USD",
///                    "reset_at":"…Z","payg_enabled":false},
///     "api_budget":{"usage_percentage":0.0265,"initial_budget":30.0,…}, …}`
/// `usage_percentage` is already 0-100 (0.0265 = 0.0265%, about $0.008 of $30). The budget
/// is the plan's included credit for the billing period, not prepaid promo credit (that
/// balance has no API). A shape change lands as `.error`, never as an empty-but-ok card.
public struct MistralCollector: Collector {
    public let id = "mistral"
    public let displayName = "Mistral"
    public let cadence: RefreshCadence = .relaxed  // remote API call

    /// Keychain service for the pasted API key (Headroom-owned).
    public static let keyService = "Headroom-mistral-key"

    private let budgetURL = URL(string: "https://api.mistral.ai/v1/billing/budget")!
    private let session: URLSession
    private let tokenOverride: String?

    public init(session: URLSession = .shared, token: String? = nil) {
        self.session = session
        self.tokenOverride = token
    }

    private func resolveToken() -> String? {
        if let tokenOverride { return tokenOverride }
        return LocalKey.resolve(
            storedService: Self.keyService,
            envNames: ["MISTRAL_API_KEY"],
            filePaths: [])
    }

    public func collect() async throws -> ProviderUsage {
        guard let key = resolveToken(), !key.isEmpty else { return needsLogin() }
        var req = URLRequest(url: budgetURL)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: req)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 429 {
            var held = ProviderUsage(provider: id, displayName: displayName, status: .error)
            held.retryAfter = RateLimitBackoff.until(
                statusCode: code,
                retryAfter: (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After"),
                now: Date())
            return held
        }
        if code == 401 || code == 403 { return needsLogin() }
        guard code == 200 else {
            return ProviderUsage(provider: id, displayName: displayName, status: .error)
        }
        return Self.parse(data, id: id, displayName: displayName)
    }

    static func parse(_ data: Data, id: String, displayName: String) -> ProviderUsage {
        guard let resp = try? JSONDecoder().decode(Response.self, from: data) else {
            return ProviderUsage(provider: id, displayName: displayName, status: .error)
        }
        var metrics: [Metric] = []
        func add(_ b: Budget?, _ label: String) {
            guard let b, let pct = b.usage_percentage, let cap = b.initial_budget, cap > 0 else { return }
            metrics.append(
                Metric(
                    label: label, used: pct / 100 * cap, limit: cap,
                    percentUsed: pct, unit: .usd,
                    resetAt: ClaudeCollector.parseISO(b.reset_at),
                    windowDuration: 30 * 86400))
        }
        add(resp.api_budget, "API credit")
        add(resp.vibe_budget, "Vibe credit")
        guard !metrics.isEmpty else {
            return ProviderUsage(provider: id, displayName: displayName, status: .error)
        }
        return ProviderUsage(
            provider: id, displayName: displayName, plan: "API",
            metrics: metrics, status: .ok)
    }

    struct Response: Decodable {
        let api_budget: Budget?
        let vibe_budget: Budget?
    }
    struct Budget: Decodable {
        let usage_percentage: Double?
        let initial_budget: Double?
        let reset_at: String?
    }
}
