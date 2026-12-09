import Foundation
import Testing
@testable import Policy_Watch

struct Phase19Tests {
    static let sample = """
    {"source": "Congress.gov API v3 · bill", "congress": 119,
     "captured": "2026-12-05T00:00:00+00:00", "bills": [
      {"id": "us-119-hr-1049", "label": "H.R. 1049", "title": "To require a sample thing.",
       "shortTitle": "Sample Act", "stage": "Enacted", "summary": "This bill caps costs.",
       "lastDay": "2026-11-20", "lastAction": "Became Public Law No: 119-88.",
       "introduced": "2025-02-03", "sponsor": "Rep. Person, Jamie R. [R-OH-4]",
       "sponsorId": "H000001", "policyArea": "Health",
       "source": "https://www.congress.gov/bill/119th-congress/house-bill/1049"},
      {"id": "us-119-s-5", "label": "S. 5", "title": "A bill to do a sample thing.",
       "shortTitle": null, "stage": "In committee", "summary": null,
       "lastDay": "2025-01-09", "lastAction": "Read twice and referred to the Committee on Finance.",
       "introduced": "2025-01-08", "sponsor": null, "sponsorId": null, "policyArea": null,
       "source": "https://www.congress.gov/bill/119th-congress/senate-bill/5"}]}
    """

    static let votes = """
    {"source": "Clerk of the U.S. House and U.S. Senate roll-call votes", "congress": 119,
     "captured": "2026-12-05T00:00:00+00:00",
     "house": {"votes": [
        {"id": "H-2025-17", "day": "2025-03-01", "bill": "H.R. 1049", "title": "Sample Act",
         "question": "On Passage", "result": "Passed",
         "source": "https://clerk.house.gov/evs/2025/roll017.xml"}],
      "positions": {"H000001": "Y"}},
     "senate": {"votes": [
        {"id": "S-119-2-40", "day": "2026-10-01", "bill": "H.R.1049", "title": "Sample Act",
         "question": "On Passage of the Bill", "result": "Bill Passed",
         "source": "https://www.senate.gov/legislative/LIS/roll_call_votes/vote1192/vote_119_2_00040.htm"}],
      "positions": {"S000001": "N"}}}
    """

    static func book() throws -> BillBook {
        try BillBook.decode(Data(sample.utf8))
    }

    @Test func billsBecomePoliciesTheAppAlreadyShows() throws {
        let policies = try Self.book().policies
        #expect(policies.map(\.id) == ["us-119-hr-1049", "us-119-s-5"])
        let law = policies[0]
        #expect(law.headline == "Sample Act")
        #expect(law.stage == .enacted)
        #expect(law.isCongressBill && !law.isSample)
        #expect(LoFiMath.billLevel(of: law) == .federal)
        #expect(law.lastAction == "2026-11-20 · Became Public Law No: 119-88.")
        #expect(law.source?.host() == "www.congress.gov")
    }

    @Test func missingSummaryIsSaidPlainly() throws {
        let bill = try Self.book().policies[1]
        #expect(bill.headline == "A bill to do a sample thing.")
        #expect(bill.summary.hasPrefix("No Congressional Research Service summary yet"))
        #expect(bill.next == "Committee action is the usual next step.")
    }

    @Test func searchFindsBillNumbers() throws {
        let policies = try Self.book().policies
        #expect(LoFiMath.explore(policies, query: "H.R. 1049", level: nil, topic: nil).count == 1)
        #expect(LoFiMath.explore(policies, query: "", level: .state, topic: nil).isEmpty)
    }

    @Test func labelsMatchHoweverTheyAreWritten() throws {
        #expect(BillRules.key("H.R. 1049") == BillRules.key("HR 1049"))
        #expect(BillRules.key("H.R.1049") == "HR1049")
        #expect(try Self.book().policy(label: "H.R.1049")?.id == "us-119-hr-1049")
        #expect(try Self.book().policy(label: "PN12") == nil)
    }

    @Test func rollCallsOnABillComeFromBothChambers() throws {
        let book = try VoteBook.decode(Data(Self.votes.utf8))
        let calls = book.rollCalls(label: "H.R. 1049")
        #expect(calls.map(\.chamber) == ["Senate", "House"])
        #expect(calls.allSatisfy { $0.source != nil })
    }

    @Test func onlyCongressGovLinksAreAccepted() {
        let broken = Self.sample.replacingOccurrences(of: "https://www.congress.gov/bill/119th-congress/senate-bill/5",
                                                      with: "https://example.com/s5")
        #expect(throws: BillBook.LoadError.self) {
            try BillBook.decode(Data(broken.utf8))
        }
    }
}
