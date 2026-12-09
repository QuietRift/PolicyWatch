import Foundation

/// One roster snapshot made on your Mac by Tools/congress_roster.py.
struct RosterSnapshot: Codable {
    let source: String
    let congress: Int
    let captured: String
    let members: [RosterMember]

    func count(_ chamber: Chamber) -> Int {
        members.filter { $0.chamber == chamber }.count
    }

    /// Rejects files that don't look like the tool's output.
    var isValid: Bool {
        !members.isEmpty
            && Set(members.map(\.id)).count == members.count
            && count(.senate) <= 100 && count(.house) <= 441 && count(.president) <= 1
            && count(.cabinet) <= 25
            && members.allSatisfy { !$0.name.isEmpty && $0.sourceURL != nil }
    }
}

/// One real official, exactly as the roster tool wrote it.
struct RosterMember: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let sortName: String
    let chamber: Chamber
    let state: String
    let district: Int?
    let role: String
    let party: String
    let since: Int?
    let termEnds: String?
    let photo: String?
    let photoCredit: String?
    let source: String
    /// Order of succession. Only the President and the Cabinet have one.
    var rank: Int? = nil

    var seat: String {
        switch chamber {
        case .president:
            return "United States"
        case .cabinet:
            return role
        case .stateSenate, .stateHouse:
            return state
        case .senate:
            return state
        case .house:
            if role != "Representative" { return role + " · " + state }
            guard let district else { return state }
            return state + (district == 0 ? " · At-large" : ", District " + String(district))
        }
    }

    /// Only HTTPS portraits from a .gov site are loaded (Congress.gov, whitehouse.gov,
    /// a department's own site).
    var photoURL: URL? { RosterRules.gov(photo) }

    var sourceURL: URL? { RosterRules.gov(source) }

    var termText: String {
        if let day = RosterRules.longDate(termEnds) { return "Term ends " + day }
        return chamber == .cabinet ? "Serves at the President's pleasure" : "Term end not listed"
    }

    /// The same profile template as the fictional fixtures. Statements, votes and
    /// money stay empty until a reviewed source fills them in a later phase.
    var official: Official {
        Official(
            money: MoneyCandidate(id: id, name: name, office: chamber.rawValue,
                                  place: chamber == .president ? "Federal" : state,
                                  committee: "Not linked yet"),
            chamber: chamber,
            seat: seat,
            party: party,
            since: since.map { String($0) } ?? "year not listed",
            upcoming: termText,
            statements: [],
            votes: [],
            photo: photoURL,
            photoCredit: photoURL == nil ? nil : photoCredit,
            source: sourceURL,
            sortName: sortName,
            fromRoster: true,
            rank: rank
        )
    }
}

enum RosterRules {
    /// Only HTTPS links to the listed official hosts are used.
    static func official(_ text: String?, hosts: Set<String>) -> URL? {
        guard let text, let url = URL(string: text), url.scheme == "https",
              let host = url.host(), hosts.contains(host) else {
            return nil
        }
        return url
    }

    /// Any HTTPS link to a .gov site.
    static func gov(_ text: String?) -> URL? {
        guard let text, let url = URL(string: text), url.scheme == "https",
              let host = url.host(), host.hasSuffix(".gov") else {
            return nil
        }
        return url
    }

    /// "2027-01-03" reads "January 3, 2027". Anything else reads nil.
    static func longDate(_ day: String?) -> String? {
        guard let day else { return nil }
        let input = DateFormatter()
        input.locale = Locale(identifier: "en_US_POSIX")
        input.timeZone = TimeZone(identifier: "UTC")
        input.dateFormat = "yyyy-MM-dd"
        guard let date = input.date(from: day) else { return nil }
        let output = DateFormatter()
        output.locale = Locale(identifier: "en_US")
        output.timeZone = TimeZone(identifier: "UTC")
        output.dateFormat = "MMMM d, yyyy"
        return output.string(from: date)
    }

    /// Top down: the President, the Cabinet in order of succession, the Senate, then the
    /// House. Inside Congress, by last name.
    static func sorted(_ officials: [Official]) -> [Official] {
        officials.sorted { left, right in
            let a = (tier(left.chamber), left.rank ?? Int.max)
            let b = (tier(right.chamber), right.rank ?? Int.max)
            if a != b { return a < b }
            return (left.sortName ?? left.name) < (right.sortName ?? right.name)
        }
    }

    static func tier(_ chamber: Chamber) -> Int {
        switch chamber {
        case .president: 0
        case .cabinet: 1
        case .senate: 2
        case .house: 3
        case .stateSenate: 4
        case .stateHouse: 5
        }
    }

    /// The few people a group shows on the All tab. The executive keeps the order of
    /// succession; Senate and House put people you follow first.
    static func preview(_ officials: [Official], follows: ProfileFollows, pinFollowed: Bool,
                        limit: Int = 3) -> [Official] {
        guard pinFollowed else { return Array(officials.prefix(limit)) }
        let pinned = officials.filter { follows.contains($0.id) }
        let rest = officials.filter { !follows.contains($0.id) }
        return Array((pinned + rest).prefix(limit))
    }

    /// "Democratic Party" reads Democrat next to a name. Blank stays blank.
    static func partyLabel(_ party: String) -> String {
        switch party {
        case "Democratic Party", "Democratic": "Democrat"
        case "Republican Party", "Republican": "Republican"
        default: party
        }
    }

    /// Name, chamber, state, district or party. An empty search matches everyone.
    static func matches(_ official: Official, _ query: String) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return true }
        return [official.name, official.chamber.rawValue, official.seat, official.party]
            .contains { $0.localizedCaseInsensitiveContains(term) }
    }
}

/// Where the app gets real officials. Today: roster files bundled with the app.
struct Roster {
    let snapshot: RosterSnapshot

    enum LoadError: Error {
        case missing
        case invalid
    }

    /// Loaded once. nil when no valid roster file is in the app target.
    static let current: Roster? = try? bundled()

    /// Every roster-*.json in the bundle. The newest Congress wins, then the newest capture.
    static func bundled(in bundle: Bundle = .main) throws -> Roster {
        let files = (bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("roster-") }
        guard !files.isEmpty else { throw LoadError.missing }
        let rosters = files.compactMap { url in
            (try? Data(contentsOf: url)).flatMap { try? decode($0) }
        }
        guard let best = newest(rosters) else { throw LoadError.invalid }
        return best
    }

    static func decode(_ data: Data) throws -> Roster {
        let snapshot = try JSONDecoder().decode(RosterSnapshot.self, from: data)
        guard snapshot.isValid else { throw LoadError.invalid }
        return Roster(snapshot: snapshot)
    }

    static func newest(_ rosters: [Roster]) -> Roster? {
        rosters.max { left, right in
            (left.snapshot.congress, left.snapshot.captured)
                < (right.snapshot.congress, right.snapshot.captured)
        }
    }

    var officials: [Official] {
        RosterRules.sorted(snapshot.members.map(\.official))
    }
}

/// The chips on the Politicians tab, top down.
enum PoliticianGroup: String, CaseIterable, Identifiable {
    case all = "All"
    case executive = "Executive"
    case senate = "Senate"
    case house = "House"
    case local = "State & local"

    var id: Self { self }

    /// The groups the All tab shows, top down. State and local comes last.
    static let sections: [PoliticianGroup] = [.executive, .senate, .house, .local]

    var title: String {
        switch self {
        case .all: "Everyone"
        case .executive: "President and Cabinet"
        case .senate: "U.S. Senate"
        case .house: "U.S. House"
        case .local: StateBook.all.first.map { $0.file.jurisdiction + " Legislature" }
            ?? "State and local"
        }
    }

    func includes(_ chamber: Chamber) -> Bool {
        switch self {
        case .all: true
        case .executive: chamber == .president || chamber == .cabinet
        case .senate: chamber == .senate
        case .house: chamber == .house
        case .local: chamber.isState
        }
    }
}

extension Official {
    /// Real Congress, the President and the Cabinet, built once from the bundled roster.
    static let roster: [Official] = Roster.current?.officials ?? []

    /// Everyone a follow can point to: the real roster, state legislators, then the
    /// fictional fixtures.
    static var everyone: [Official] { roster + state + directory }
}
