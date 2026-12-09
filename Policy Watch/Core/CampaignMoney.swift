import Foundation

/// One campaign-finance file made on your Mac by Tools/fec_totals.py.
struct MoneyFile: Codable {
    let source: String
    let cycle: Int
    let congress: Int
    let captured: String
    let members: [CampaignTotals]

    var isValid: Bool {
        !members.isEmpty && Set(members.map(\.id)).count == members.count
            && members.allSatisfy { $0.sourceURL != nil }
    }
}

/// One member's campaign totals for a two-year cycle, exactly as the FEC reports them.
/// A missing number stays missing. It is never shown as zero.
struct CampaignTotals: Codable, Hashable, Identifiable {
    let id: String
    let candidateId: String
    let name: String
    let receipts: Double?
    let disbursements: Double?
    let cashOnHand: Double?
    let individuals: Double?
    let committees: Double?
    let parties: Double?
    let candidate: Double?
    let coverageStart: String?
    let coverageEnd: String?
    let source: String

    /// Only the member's page on fec.gov is linked.
    var sourceURL: URL? { RosterRules.official(source, hosts: ["www.fec.gov"]) }

    /// Where the money came from, as shares of everything raised. Only parts the FEC lists.
    var shares: [CampaignShare] {
        guard let receipts, receipts > 0 else { return [] }
        let parts: [(String, Double?)] = [
            ("Individuals", individuals),
            ("PACs and other committees", committees),
            ("Party committees", parties),
            ("The candidate", candidate),
        ]
        return parts.compactMap { label, amount in
            guard let amount, amount > 0 else { return nil }
            return CampaignShare(label: label, dollars: amount, fraction: amount / receipts)
        }
    }
}

struct CampaignShare: Identifiable, Hashable {
    let label: String
    let dollars: Double
    let fraction: Double

    var id: String { label }
}

enum MoneyRules {
    /// $1,250,000 reads "$1,250,000". A missing number reads "Not reported".
    static func dollars(_ value: Double?) -> String {
        guard let value else { return "Not reported" }
        return value.formatted(.currency(code: "USD").precision(.fractionLength(0)))
    }

    /// "Jan 1, 2025 – Nov 23, 2026 · 2026 cycle"
    static func coverage(_ totals: CampaignTotals, cycle: Int) -> String {
        let start = RosterRules.longDate(totals.coverageStart)
        let end = RosterRules.longDate(totals.coverageEnd)
        let span = [start, end].compactMap { $0 }.joined(separator: " – ")
        return (span.isEmpty ? "" : span + " · ") + String(cycle) + " cycle"
    }
}

/// Where the app gets real campaign totals. Today: money files bundled with the app.
struct MoneyBook {
    let file: MoneyFile

    enum LoadError: Error {
        case missing
        case invalid
    }

    static let current: MoneyBook? = try? bundled()

    /// Every money-*.json in the bundle. The newest cycle wins, then the newest capture.
    static func bundled(in bundle: Bundle = .main) throws -> MoneyBook {
        let files = (bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("money-") }
        guard !files.isEmpty else { throw LoadError.missing }
        let books = files.compactMap { url in
            (try? Data(contentsOf: url)).flatMap { try? decode($0) }
        }
        guard let best = books.max(by: { left, right in
            (left.file.cycle, left.file.captured) < (right.file.cycle, right.file.captured)
        }) else { throw LoadError.invalid }
        return best
    }

    static func decode(_ data: Data) throws -> MoneyBook {
        let file = try JSONDecoder().decode(MoneyFile.self, from: data)
        guard file.isValid else { throw LoadError.invalid }
        return MoneyBook(file: file)
    }

    func totals(for official: Official) -> CampaignTotals? {
        guard official.fromRoster, official.chamber.castsRollCallVotes else { return nil }
        return file.members.first { $0.id == official.id }
    }
}
