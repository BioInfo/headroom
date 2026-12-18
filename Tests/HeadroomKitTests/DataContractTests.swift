import Testing
import Foundation
@testable import HeadroomKit

private func dataDoc() throws -> String {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try String(contentsOf: root.appendingPathComponent("docs/DATA.md"), encoding: .utf8)
}

/// The keys written in backticks in the first column of the doc's markdown tables.
private func tableKeys(_ doc: String) -> Set<String> {
    var keys = Set<String>()
    for line in doc.split(separator: "\n") where line.hasPrefix("| `") {
        let cell = line.dropFirst(3)
        if let end = cell.firstIndex(of: "`") { keys.insert(String(cell[..<end])) }
    }
    return keys
}

@Suite struct DataContractTests {
    @Test func sampleDecodes() throws {
        let doc = try dataDoc()
        let start = try #require(doc.range(of: "```json\n"))
        let rest = doc[start.upperBound...]
        let end = try #require(rest.range(of: "```"))
        let sample = Data(rest[..<end.lowerBound].utf8)
        let decoded = try Meter.decode(sample)
        #expect(decoded.schema == 1)
        #expect(decoded.rows.count >= 2)
        #expect(decoded.rows.contains { $0.inPeak == nil })
        #expect(decoded.rows.contains { $0.inPeak != nil })
    }

    @Test func keyTableMatchesTheEncoder() throws {
        let documented = tableKeys(try dataDoc())
        let encoder = Meter.documentedKeys.top.union(Meter.documentedKeys.row).union(Meter.useNextKeys)
        #expect(encoder.subtracting(documented).isEmpty, "undocumented: \(encoder.subtracting(documented).sorted())")
        #expect(documented.subtracting(encoder).isEmpty, "documented but not written: \(documented.subtracting(encoder).sorted())")
    }

    @Test func encoderKeysAreTheOnesWritten() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let u = ProviderUsage(provider: "zai", displayName: "zai", plan: "max", metrics: [
            Metric(label: "Weekly", percentUsed: 10, unit: .percent, resetAt: now.addingTimeInterval(86400), windowDuration: 604800),
        ], lastUpdated: now)
        let doc = Meter.build(from: [u], now: now, host: "h", pollIntervals: [:])
        let obj = try #require(try JSONSerialization.jsonObject(with: Meter.encode(doc)) as? [String: Any])
        #expect(Set(obj.keys) == Meter.documentedKeys.top)
        let row = try #require((obj["rows"] as? [[String: Any]])?.first)
        #expect(Set(row.keys) == Meter.documentedKeys.row)
    }

    @Test func peakSourcesAreCited() throws {
        let doc = try dataDoc()
        for e in PeakSchedule.entries {
            #expect(doc.contains(e.source), "missing source for \(e.provider)")
        }
    }
}
