import Foundation
import Testing
@testable import Policy_Watch

struct Phase20Tests {
    static let sample = """
    {"source": "Open States API v3", "jurisdiction": "Michigan", "session": "2025-2026",
     "captured": "2026-12-05T00:00:00+00:00",
     "legislators": [
      {"id": "ocd-person/2", "name": "Riley Brook", "sortName": "Brook, Riley",
       "chamber": "State House", "district": "4", "party": "Republican Party",
       "photo": "https://misenategop.com/brook.jpg", "source": "https://openstates.org/person/riley-brook/"},
      {"id": "ocd-person/1", "name": "Jordan Lake", "sortName": "Lake, Jordan",
       "chamber": "State Senate", "district": "12", "party": "Democratic Party",
       "photo": "https://senate.michigan.gov/photos/lake.jpg",
       "source": "https://senate.michigan.gov/lake"}],
     "bills": [
      {"id": "ocd-bill/9", "label": "HB 4001", "title": "Sample roads bill", "stage": "Enacted",
       "summary": "Moves funds to roads.", "lastDay": "2026-11-12",
       "lastAction": "Approved by Governor", "introduced": "2025-01-28", "sponsor": "Pat Lead",
       "source": "https://www.legislature.mi.gov/Bills/Bill?ObjectName=2025-HB-4001"}]}
    """

    static func book() throws -> StateBook {
        try #require(StateBook.decode(Data(sample.utf8)))
    }

    @Test func senateComesBeforeHouse() throws {
        let people = try Self.book().officials
        #expect(people.map(\.name) == ["Jordan Lake", "Riley Brook"])
        #expect(people.allSatisfy { $0.chamber.isState && $0.fromRoster })
        #expect(people[0].seat == "Michigan · District 12")
    }

    @Test func onlyGovPhotosAreUsed() throws {
        let people = try Self.book().officials
        #expect(people[0].photo?.host() == "senate.michigan.gov")
        #expect(people[0].photoCredit == "Michigan Legislature")
        #expect(people[1].photo == nil && people[1].photoCredit == nil)
        #expect(people[1].source?.host() == "openstates.org")
    }

    @Test func stateLegislatorsJoinTheStateGroupOnly() throws {
        let lake = try Self.book().officials[0]
        #expect(PoliticianGroup.local.includes(lake.chamber))
        #expect(!PoliticianGroup.senate.includes(lake.chamber))
        #expect(PoliticianGroup.sections.last == .local)
        #expect(!lake.chamber.castsRollCallVotes)
        #expect(lake.withRecordedVotes().votes.isEmpty)
    }

    @Test func stateBillsAreStateLevelPolicies() throws {
        let bill = try #require(Self.book().policies.first)
        #expect(bill.isStateBill && !bill.isCongressBill)
        #expect(LoFiMath.billLevel(of: bill) == .state)
        #expect(bill.stage == .enacted)
        #expect(bill.legislature == "Michigan Legislature")
        #expect(LoFiMath.explore([bill], query: "HB 4001", level: .state, topic: nil).count == 1)
    }

    @Test func federalBillsStayFederal() {
        let federal = Policy(id: "us-119-hr-1", title: "T", place: "Federal · Congress · H.R. 1",
                             stage: .introduced, summary: "S", next: "N", billNumber: "H.R. 1")
        #expect(federal.isCongressBill && !federal.isStateBill)
    }

    @Test func badFilesAreSkipped() {
        let broken = Self.sample.replacingOccurrences(of: "\"State House\"", with: "\"U.S. House\"")
        #expect(StateBook.decode(Data(broken.utf8)) == nil)
        let badLink = Self.sample.replacingOccurrences(
            of: "https://www.legislature.mi.gov/Bills/Bill?ObjectName=2025-HB-4001",
            with: "https://example.com/hb4001")
        #expect(StateBook.decode(Data(badLink.utf8)) == nil)
    }
}
