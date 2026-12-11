import Foundation

/// One state file made on your Mac by Tools/state_data.py.
struct StateFile: Codable {
    let source: String
    let jurisdiction: String
    let session: String
    let captured: String
    let legislators: [StateLegislator]
    let bills: [StateBill]

    var isValid: Bool {
        !legislators.isEmpty
            && Set(legislators.map(\.id)).count == legislators.count
            && Set(bills.map(\.id)).count == bills.count
            && legislators.allSatisfy { $0.chamber.isState && !$0.name.isEmpty }
            && bills.allSatisfy { StateRules.link($0.source) != nil }
    }

    /// Phase 22: the same file with each bill once (the first copy is kept). Open States can
    /// return one bill on two pages, and one repeat used to hide the whole state.
    var withoutRepeatedBills: StateFile {
        var seen = Set<String>()
        let unique = bills.filter { seen.insert($0.id).inserted }
        return StateFile(source: source, jurisdiction: jurisdiction, session: session,
                         captured: captured, legislators: legislators, bills: unique)
    }
}

/// One state legislator, exactly as the state tool wrote them.
struct StateLegislator: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let sortName: String
    let chamber: Chamber
    let district: String
    let party: String
    let photo: String?
    let source: String?

    /// The same profile template as everyone else. Votes and money stay empty for now.
    func official(in state: String) -> Official {
        Official(
            money: MoneyCandidate(id: id, name: name, office: chamber.rawValue, place: state,
                                  committee: "Not linked yet"),
            chamber: chamber,
            seat: state + " · District " + district,
            party: party,
            since: "year not listed",
            upcoming: "Term dates not listed",
            statements: [],
            votes: [],
            photo: RosterRules.gov(photo),
            photoCredit: RosterRules.gov(photo) == nil ? nil : state + " Legislature",
            source: source.flatMap(StateRules.link),
            sortName: sortName,
            fromRoster: true
        )
    }
}

/// One state bill, exactly as the state tool wrote it.
struct StateBill: Codable, Hashable, Identifiable {
    let id: String
    let label: String
    let title: String
    let stage: String
    let summary: String?
    let lastDay: String?
    let lastAction: String?
    let introduced: String?
    let sponsor: String?
    let source: String

    /// The same Policy the rest of the app already shows, saves and follows.
    func policy(in state: String) -> Policy {
        let step = Stage(rawValue: stage) ?? .introduced
        return Policy(
            id: id,
            title: title,
            place: state + " · State Legislature · " + label,
            stage: step,
            summary: summary ?? "No summary was published. Open the bill for its text.",
            next: BillRules.next(step),
            lastAction: lastAction.map { (lastDay.map { $0 + " · " } ?? "") + $0 },
            source: StateRules.link(source),
            published: introduced,
            billNumber: label,
            sponsor: sponsor,
            introduced: introduced,
            legislature: state + " Legislature"
        )
    }
}

enum StateRules {
    /// The legislature's own .gov page, or the record's page on Open States.
    static func link(_ text: String) -> URL? {
        RosterRules.gov(text) ?? RosterRules.official(text, hosts: ["openstates.org"])
    }
}

/// Where the app gets state legislators and bills. Today: state files bundled with the app.
struct StateBook {
    let file: StateFile

    /// Every valid state-*.json in the bundle, one per state, by state name.
    static let all: [StateBook] = bundled()

    static func bundled(in bundle: Bundle = .main) -> [StateBook] {
        let files = (bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("state-") }
        let books = files.compactMap { url in
            (try? Data(contentsOf: url)).flatMap { decode($0) }
        }
        return books.sorted { $0.file.jurisdiction < $1.file.jurisdiction }
    }

    /// nil for a file that doesn't look like the tool's output. Repeated bills are dropped
    /// first, so they can't hide the legislators.
    static func decode(_ data: Data) -> StateBook? {
        guard let raw = try? JSONDecoder().decode(StateFile.self, from: data) else {
            return nil
        }
        let file = raw.withoutRepeatedBills
        guard file.isValid else { return nil }
        return StateBook(file: file)
    }

    /// Senate first, then House, each by last name.
    var officials: [Official] {
        RosterRules.sorted(file.legislators.map { $0.official(in: file.jurisdiction) })
    }

    /// Newest action first.
    var policies: [Policy] {
        file.bills
            .sorted { ($0.lastDay ?? "", $0.id) > ($1.lastDay ?? "", $1.id) }
            .map { $0.policy(in: file.jurisdiction) }
    }
}

extension Official {
    /// Real state legislators from every bundled state file.
    static let state: [Official] = StateBook.all.flatMap(\.officials)
}

extension Policy {
    /// Real state bills from every bundled state file, newest action first.
    static let state: [Policy] = StateBook.all.flatMap(\.policies)
}
