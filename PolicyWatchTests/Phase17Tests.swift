import Foundation
import Testing
@testable import Policy_Watch

struct Phase17Tests {
    static let sample = """
    {"source": "Clerk of the U.S. House and U.S. Senate roll-call votes", "congress": 119,
     "captured": "2026-12-05T00:00:00+00:00",
     "house": {"votes": [
        {"id": "H-2025-17", "day": "2025-01-09", "bill": "H.R. 5", "title": "Sample Act",
         "question": "On Passage", "result": "Passed",
         "source": "https://clerk.house.gov/evs/2025/roll017.xml"},
        {"id": "H-2025-40", "day": "2025-02-12", "bill": "H.Res. 9", "title": "Sample Rule",
         "question": "On Agreeing to the Resolution", "result": "Passed",
         "source": "https://example.com/roll040.xml"},
        {"id": "H-2026-3", "day": "2026-01-14", "bill": "H.R. 77", "title": "Later Act",
         "question": "On Passage", "result": "Failed",
         "source": "https://clerk.house.gov/evs/2026/roll003.xml"}],
      "positions": {"H000001": "YNX", "H000002": "--P"}},
     "senate": {"votes": [
        {"id": "S-119-1-5", "day": "2025-01-20", "bill": "PN12", "title": "Sample Nomination",
         "question": "On the Nomination", "result": "Confirmed",
         "source": "https://www.senate.gov/legislative/LIS/roll_call_votes/vote1191/vote_119_1_00005.htm"}],
      "positions": {"S000001": "Y"}}}
    """

    static func book() throws -> VoteBook {
        try VoteBook.decode(Data(sample.utf8))
    }

    static func member(_ id: String, _ chamber: Chamber) -> Official {
        Official(money: MoneyCandidate(id: id, name: "Sample " + id, office: chamber.rawValue,
                                       place: "Ohio", committee: "Not linked yet"),
                 chamber: chamber, seat: "Ohio", party: "", since: "2023", upcoming: "",
                 statements: [], votes: [], fromRoster: true)
    }

    @Test func recordIsNewestFirstWithEveryChoice() throws {
        let votes = try Self.book().votes(for: Self.member("H000001", .house))
        #expect(votes.map(\.id) == ["H-2026-3", "H-2025-40", "H-2025-17"])
        #expect(votes.map(\.choice) == [.absent, .no, .yes])
        #expect(votes.allSatisfy { $0.topic == nil })
    }

    @Test func votesBeforeJoiningAreLeftOut() throws {
        let late = try Self.book().votes(for: Self.member("H000002", .house))
        #expect(late.map(\.id) == ["H-2026-3"])
        #expect(late.first?.choice == .abstained)
        #expect(ProfileMath.castText(late) == "1 of 1")
    }

    @Test func countsUseTheFullRecord() throws {
        let votes = try Self.book().votes(for: Self.member("H000001", .house))
        #expect(ProfileMath.castText(votes) == "2 of 3")
        #expect(ProfileMath.missedText(votes) == "1 (33%)")
    }

    @Test func onlyClerkAndSenateLinksAreUsed() throws {
        let votes = try Self.book().votes(for: Self.member("H000001", .house))
        #expect(votes.first { $0.id == "H-2025-17" }?.source?.host() == "clerk.house.gov")
        #expect(votes.first { $0.id == "H-2025-40" }?.source == nil)
        let senate = try Self.book().votes(for: Self.member("S000001", .senate))
        #expect(senate.first?.source?.host() == "www.senate.gov")
    }

    @Test func fixturesAndTheCabinetAreLeftAlone() throws {
        let book = try Self.book()
        #expect(Official.vale.withRecordedVotes(book).votes == Official.vale.votes)
        #expect(Self.member("CAB-STATE", .cabinet).withRecordedVotes(book).votes.isEmpty)
        #expect(Self.member("H000001", .house).withRecordedVotes(book).votes.count == 3)
        #expect(Self.member("H000001", .house).withRecordedVotes(nil).votes.isEmpty)
    }

    @Test func misalignedFilesAreRejected() {
        let broken = Self.sample.replacingOccurrences(of: "\"YNX\"", with: "\"YN\"")
        #expect(throws: VoteBook.LoadError.self) {
            try VoteBook.decode(Data(broken.utf8))
        }
    }

    @Test func throughDateReadsPlainly() throws {
        #expect(try Self.book().throughText == "January 14, 2026")
    }
}
