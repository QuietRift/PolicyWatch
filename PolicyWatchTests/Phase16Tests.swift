import Foundation
import Testing
@testable import Policy_Watch

struct Phase16Tests {
    static let sample = """
    {"source": "Congress.gov API v3 · member/congress/119", "congress": 119,
     "captured": "2026-12-04T16:00:00+00:00", "members": [
      {"id": "H000001", "name": "Hana House", "sortName": "House, Hana",
       "chamber": "U.S. House", "state": "Ohio", "district": 4, "role": "Representative",
       "party": "Republican Party", "since": 2023, "termEnds": "2027-01-03",
       "photo": null, "photoCredit": null,
       "source": "https://bioguide.congress.gov/search/bio/H000001"},
      {"id": "CAB-STATE", "name": "Sam State", "sortName": "State, Sam",
       "chamber": "Cabinet", "state": "United States", "district": null,
       "role": "Secretary of State", "party": "", "since": 2025, "termEnds": null,
       "photo": "https://www.state.gov/p.jpg", "photoCredit": "U.S. Department of State",
       "source": "https://www.state.gov/", "rank": 2},
      {"id": "S000001", "name": "Alex Able", "sortName": "Able, Alex",
       "chamber": "U.S. Senate", "state": "Michigan", "district": null, "role": "Senator",
       "party": "Democratic Party", "since": 2019, "termEnds": "2031-01-03",
       "photo": null, "photoCredit": null,
       "source": "https://bioguide.congress.gov/search/bio/S000001"},
      {"id": "CAB-VP", "name": "Val Vice", "sortName": "Vice, Val",
       "chamber": "Cabinet", "state": "United States", "district": null,
       "role": "Vice President", "party": "Sample Party", "since": 2025,
       "termEnds": "2029-01-20", "photo": null, "photoCredit": null,
       "source": "https://www.whitehouse.gov/administration/", "rank": 1},
      {"id": "PRES-47", "name": "Pat President", "sortName": "President, Pat",
       "chamber": "President", "state": "United States", "district": null,
       "role": "President", "party": "Sample Party", "since": 2025,
       "termEnds": "2029-01-20", "photo": null, "photoCredit": null,
       "source": "https://www.whitehouse.gov/administration/", "rank": 0}
     ]}
    """

    static func officials() throws -> [Official] {
        try Roster.decode(Data(sample.utf8)).officials
    }

    @Test func topDownOrderFollowsSuccession() throws {
        let ids = try Self.officials().map(\.id)
        #expect(ids == ["PRES-47", "CAB-VP", "CAB-STATE", "S000001", "H000001"])
    }

    @Test func groupsSortPeopleIntoTiers() throws {
        let officials = try Self.officials()
        let executive = officials.filter { PoliticianGroup.executive.includes($0.chamber) }
        #expect(executive.map(\.id) == ["PRES-47", "CAB-VP", "CAB-STATE"])
        #expect(officials.filter { PoliticianGroup.senate.includes($0.chamber) }.count == 1)
        #expect(officials.filter { PoliticianGroup.local.includes($0.chamber) }.isEmpty)
        // Phase 20 added the state legislature as the last group.
        #expect(PoliticianGroup.sections == [.executive, .senate, .house, .local])
    }

    @Test func previewShowsThreeAndPinsFollowsInCongressOnly() throws {
        let officials = try Self.officials()
        var follows = ProfileFollows()
        follows.toggle("H000001")
        follows.toggle("CAB-STATE")
        let congress = RosterRules.preview(officials, follows: follows, pinFollowed: true)
        #expect(congress.map(\.id) == ["CAB-STATE", "H000001", "PRES-47"])
        let executive = RosterRules.preview(officials, follows: follows, pinFollowed: false)
        #expect(executive.map(\.id) == ["PRES-47", "CAB-VP", "CAB-STATE"])
    }

    @Test func cabinetSeatsAndTermsReadPlainly() throws {
        let officials = try Self.officials()
        let state = try #require(officials.first { $0.id == "CAB-STATE" })
        #expect(state.seat == "Secretary of State")
        #expect(state.upcoming == "Serves at the President's pleasure")
        #expect(state.photo?.host() == "www.state.gov")
        #expect(!state.chamber.castsRollCallVotes)
        let vice = try #require(officials.first { $0.id == "CAB-VP" })
        #expect(vice.upcoming == "Term ends January 20, 2029")
    }

    @Test func partyLabelsSitNextToNames() {
        #expect(RosterRules.partyLabel("Democratic Party") == "Democrat")
        #expect(RosterRules.partyLabel("Republican Party") == "Republican")
        #expect(RosterRules.partyLabel("Independent") == "Independent")
        #expect(RosterRules.partyLabel("") == "")
    }

    @Test func onlyGovLinksAreUsed() {
        #expect(RosterRules.gov("https://www.state.gov/p.jpg") != nil)
        #expect(RosterRules.gov("http://www.state.gov/p.jpg") == nil)
        #expect(RosterRules.gov("https://example.com/p.jpg") == nil)
        #expect(RosterRules.gov("https://state.gov.example.com/p.jpg") == nil)
    }
}
