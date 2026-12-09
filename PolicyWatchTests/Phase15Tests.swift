import Foundation
import Testing
@testable import Policy_Watch

struct Phase15Tests {
    /// A tiny roster shaped exactly like Tools/congress_roster.py output.
    static let sample = """
    {"source": "Congress.gov API v3 · member/congress/119", "congress": 119,
     "captured": "2026-12-04T16:00:00+00:00", "members": [
      {"id": "PRES-47", "name": "Sample President", "sortName": "President, Sample",
       "chamber": "President", "state": "United States", "district": null,
       "role": "President", "party": "Sample Party", "since": 2025,
       "termEnds": "2029-01-20", "photo": "https://www.whitehouse.gov/p.jpg",
       "photoCredit": "Official White House portrait",
       "source": "https://www.whitehouse.gov/administration/"},
      {"id": "A000001", "name": "Alex Able", "sortName": "Able, Alex",
       "chamber": "U.S. Senate", "state": "Michigan", "district": null,
       "role": "Senator", "party": "Democratic Party", "since": 2019,
       "termEnds": "2031-01-03", "photo": "https://www.congress.gov/img/member/a000001_200.jpg",
       "photoCredit": "Courtesy U.S. Senate Historical Office",
       "source": "https://bioguide.congress.gov/search/bio/A000001"},
      {"id": "B000002", "name": "Jamie R. Baker", "sortName": "Baker, Jamie R.",
       "chamber": "U.S. House", "state": "Wyoming", "district": 0,
       "role": "Representative", "party": "Republican Party", "since": 2023,
       "termEnds": "2027-01-03", "photo": "https://example.com/b.jpg",
       "photoCredit": "Unknown", "source": "https://bioguide.congress.gov/search/bio/B000002"},
      {"id": "C000003", "name": "Lee Cruz", "sortName": "Cruz, Lee",
       "chamber": "U.S. House", "state": "Puerto Rico", "district": 0,
       "role": "Resident Commissioner", "party": "Democratic Party", "since": 2025,
       "termEnds": "2029-01-03", "photo": null, "photoCredit": null,
       "source": "https://bioguide.congress.gov/search/bio/C000003"}
     ]}
    """

    static func roster(_ text: String = sample) throws -> Roster {
        try Roster.decode(Data(text.utf8))
    }

    @Test func sampleRosterLoadsAndSortsPresidentFirst() throws {
        let officials = try Self.roster().officials
        #expect(officials.map(\.id) == ["PRES-47", "A000001", "B000002", "C000003"])
        #expect(officials.allSatisfy { $0.fromRoster })
        #expect(officials.allSatisfy { $0.statements.isEmpty && $0.votes.isEmpty })
    }

    @Test func seatsReadInPlainWords() throws {
        let members = try Self.roster().snapshot.members
        #expect(members[1].seat == "Michigan")
        #expect(members[2].seat == "Wyoming · At-large")
        #expect(members[3].seat == "Resident Commissioner · Puerto Rico")
        #expect(members[0].termText == "Term ends January 20, 2029")
        #expect(RosterRules.longDate("not a date") == nil)
    }

    @Test func photosLoadOnlyFromOfficialHosts() throws {
        let officials = try Self.roster().officials
        #expect(officials[0].photo?.host() == "www.whitehouse.gov")
        #expect(officials[1].photo?.host() == "www.congress.gov")
        #expect(officials[2].photo == nil)
        #expect(officials[2].photoCredit == nil)
        #expect(officials[3].photo == nil)
        #expect(RosterRules.official("http://www.congress.gov/a.jpg", hosts: ["www.congress.gov"]) == nil)
    }

    @Test func badRostersAreRejected() {
        let duplicate = Self.sample.replacingOccurrences(of: "B000002", with: "A000001")
        #expect(throws: Roster.LoadError.self) { try Self.roster(duplicate) }
        let offHost = Self.sample.replacingOccurrences(
            of: "https://bioguide.congress.gov/search/bio/C000003", with: "https://example.com")
        #expect(throws: Roster.LoadError.self) { try Self.roster(offHost) }
        #expect(throws: (any Error).self) { try Self.roster("{}") }
    }

    @Test func newestCongressWins() throws {
        let old = try Self.roster()
        let newer = try Self.roster(Self.sample.replacingOccurrences(
            of: "\"congress\": 119", with: "\"congress\": 120"))
        #expect(Roster.newest([old, newer])?.snapshot.congress == 120)
        #expect(Roster.newest([]) == nil)
    }

    @Test func searchCoversNameStateAndParty() throws {
        let officials = try Self.roster().officials
        #expect(officials.filter { RosterRules.matches($0, "michigan") }.map(\.id) == ["A000001"])
        #expect(officials.filter { RosterRules.matches($0, "Republican") }.map(\.id) == ["B000002"])
        #expect(officials.filter { RosterRules.matches($0, "  ") }.count == 4)
    }

    @Test func initialsUseFirstAndLastName() {
        #expect(Official.vale.initials == "AV")
        let real = Official(money: MoneyCandidate(id: "X", name: "Jesús G. \"Chuy\" García",
                                                  office: "", place: "", committee: ""),
                            chamber: .house, seat: "", party: "", since: "", upcoming: "",
                            statements: [], votes: [])
        #expect(real.initials == "JG")
    }

    @Test func fixturesStayFictional() {
        #expect(Official.directory.allSatisfy { !$0.fromRoster && $0.photo == nil })
        #expect(Official.everyone.suffix(3).map(\.id) == Official.directory.map(\.id))
    }
}
