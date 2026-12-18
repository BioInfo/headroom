import Testing
import Foundation
@testable import HeadroomKit

// Real `GET /v1/billing/budget` response captured 2026-12-02 (API-key auth).
private let mistralJSON = """
{"vibe_budget":{"usage_percentage":0.0,"initial_budget":300.0,"currency":"USD","reset_at":"2027-01-01T00:00:00Z","payg_enabled":false},
 "api_budget":{"usage_percentage":0.026530466666666665,"initial_budget":30.0,"currency":"USD","reset_at":"2027-01-01T00:00:00Z","payg_enabled":false},
 "usage_percentage":0.026530466666666665,"initial_budget":30.0,"currency":"USD","reset_at":"2027-01-01T00:00:00Z"}
"""

@Test func mistralParsesApiAndVibeBudgets() {
    let u = MistralCollector.parse(Data(mistralJSON.utf8), id: "mistral", displayName: "Mistral")
    #expect(u.status == .ok)
    #expect(u.metrics.map(\.label) == ["API credit", "Vibe credit"])
    #expect(abs((u.metrics[0].percentUsed ?? -1) - 0.026530466666666665) < 1e-12)
    #expect(u.metrics[0].limit == 30)
    #expect(abs((u.metrics[0].used ?? -1) - 0.00795914) < 1e-6)   // percent, not a fraction
    #expect(u.metrics[0].resetAt != nil)
    #expect(u.metrics[1].limit == 300)
}

@Test func mistralUnknownShapeIsErrorNotEmptyOk() {
    let u = MistralCollector.parse(Data(#"{"something":"else"}"#.utf8), id: "mistral", displayName: "Mistral")
    #expect(u.status == .error)
    let html = MistralCollector.parse(Data("<html></html>".utf8), id: "mistral", displayName: "Mistral")
    #expect(html.status == .error)
}
