import Foundation

/// One bill file made on your Mac by Tools/federal_bills.py.
struct BillFile: Codable {
    let source: String
    let congress: Int
    let captured: String
    let bills: [BillItem]

    var isValid: Bool {
        !bills.isEmpty && Set(bills.map(\.id)).count == bills.count
            && bills.allSatisfy { BillRules.congressGov($0.source) != nil }
    }
}

/// One bill, exactly as the bill tool wrote it.
struct BillItem: Codable, Hashable, Identifiable {
    let id: String
    let label: String
    let title: String
    let shortTitle: String?
    let stage: String
    let summary: String?
    let lastDay: String?
    let lastAction: String?
    let introduced: String?
    let sponsor: String?
    let sponsorId: String?
    let policyArea: String?
    let source: String

    /// The same Policy the rest of the app already shows, saves and follows.
    var policy: Policy {
        let step = Stage(rawValue: stage) ?? .introduced
        return Policy(
            id: id,
            title: title,
            place: "Federal · Congress · " + label,
            stage: step,
            summary: summary ?? "No Congressional Research Service summary yet. Open the bill on "
                + "Congress.gov for its text.",
            next: BillRules.next(step),
            lastAction: lastAction.map { (lastDay.map { $0 + " · " } ?? "") + $0 },
            source: BillRules.congressGov(source),
            published: introduced,
            shortTitle: shortTitle,
            billNumber: label,
            sponsor: sponsor,
            introduced: introduced,
            policyArea: policyArea
        )
    }
}

enum BillRules {
    /// Only HTTPS links to www.congress.gov are used.
    static func congressGov(_ text: String) -> URL? {
        RosterRules.official(text, hosts: ["www.congress.gov"])
    }

    /// What generally comes next at each stage. Plain words, no prediction.
    static func next(_ stage: Stage) -> String {
        switch stage {
        case .introduced: "Next action has not been announced."
        case .inCommittee: "Committee action is the usual next step."
        case .pending: "Action in the other chamber, or a final vote, is the usual next step."
        case .enacted: "It became law. Check the law's text for effective dates."
        case .failed: "It failed. A new version could be introduced."
        case .published: "Check the published document for dates."
        }
    }

    /// "H.R. 1049", "HR 1049" and "H.R.1049" compare the same.
    static func key(_ label: String) -> String {
        label.filter { $0.isLetter || $0.isNumber }.uppercased()
    }
}

/// Where the app gets real federal bills. Today: bill files bundled with the app.
struct BillBook {
    let file: BillFile

    enum LoadError: Error {
        case missing
        case invalid
    }

    static let current: BillBook? = try? bundled()

    /// Every bills-*.json in the bundle. The newest Congress wins, then the newest capture.
    static func bundled(in bundle: Bundle = .main) throws -> BillBook {
        let files = (bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("bills-") }
        guard !files.isEmpty else { throw LoadError.missing }
        let books = files.compactMap { url in
            (try? Data(contentsOf: url)).flatMap { try? decode($0) }
        }
        guard let best = books.max(by: { left, right in
            (left.file.congress, left.file.captured) < (right.file.congress, right.file.captured)
        }) else { throw LoadError.invalid }
        return best
    }

    static func decode(_ data: Data) throws -> BillBook {
        let file = try JSONDecoder().decode(BillFile.self, from: data)
        guard file.isValid else { throw LoadError.invalid }
        return BillBook(file: file)
    }

    /// Newest action first.
    var policies: [Policy] {
        file.bills
            .sorted { ($0.lastDay ?? "", $0.id) > ($1.lastDay ?? "", $1.id) }
            .map(\.policy)
    }

    /// The bill a roll call was about, when the file has it.
    func policy(label: String) -> Policy? {
        let wanted = BillRules.key(label)
        return file.bills.first { BillRules.key($0.label) == wanted }?.policy
    }
}

/// One roll call on a bill, for Policy detail.
struct BillRollCall: Identifiable, Hashable {
    let chamber: String
    let vote: VoteItem

    var id: String { vote.id }
    var source: URL? { RosterRules.official(vote.source, hosts: VoteRules.hosts) }
}

extension VoteBook {
    /// Every House and Senate roll call on this bill, newest first.
    func rollCalls(label: String) -> [BillRollCall] {
        let wanted = BillRules.key(label)
        let house = file.house.votes.filter { BillRules.key($0.bill) == wanted }
            .map { BillRollCall(chamber: "House", vote: $0) }
        let senate = file.senate.votes.filter { BillRules.key($0.bill) == wanted }
            .map { BillRollCall(chamber: "Senate", vote: $0) }
        return (house + senate).sorted { ($0.vote.day, $0.id) > ($1.vote.day, $1.id) }
    }
}

extension Policy {
    /// Real bills from Congress.gov, newest action first. Empty without a bill file.
    static let federal: [Policy] = BillBook.current?.policies ?? []
}
