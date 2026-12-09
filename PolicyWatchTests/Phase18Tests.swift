import Foundation
import Testing
@testable import Policy_Watch

struct Phase18Tests {
    static let sample = """
    {"source": "OpenFEC API · candidates/totals", "cycle": 2026, "congress": 119,
     "captured": "2026-12-05T00:00:00+00:00", "members": [
      {"id": "H000001", "candidateId": "H0OH04001", "name": "PERSON, JAMIE R",
       "receipts": 1000000, "disbursements": 900000, "cashOnHand": 400000,
       "individuals": 600000, "committees": 300000, "parties": null, "candidate": 0,
       "coverageStart": "2025-01-01", "coverageEnd": "2026-11-23",
       "source": "https://www.fec.gov/data/candidate/H0OH04001/?cycle=2026"},
      {"id": "S000001", "candidateId": "S8MI00004", "name": "SANCHEZ, ALEX",
       "receipts": null, "disbursements": null, "cashOnHand": null,
       "individuals": null, "committees": null, "parties": null, "candidate": null,
       "coverageStart": null, "coverageEnd": null,
       "source": "https://www.fec.gov/data/candidate/S8MI00004/?cycle=2026"}]}
    """

    static func book() throws -> MoneyBook {
        try MoneyBook.decode(Data(sample.utf8))
    }

    static func member(_ id: String, _ chamber: Chamber, roster: Bool = true) -> Official {
        Official(money: MoneyCandidate(id: id, name: "Sample " + id, office: chamber.rawValue,
                                       place: "Ohio", committee: "Not linked yet"),
                 chamber: chamber, seat: "Ohio", party: "", since: "2023", upcoming: "",
                 statements: [], votes: [], fromRoster: roster)
    }

    @Test func totalsMatchByBioguideID() throws {
        let book = try Self.book()
        #expect(book.totals(for: Self.member("H000001", .house))?.candidateId == "H0OH04001")
        #expect(book.totals(for: Self.member("H999999", .house)) == nil)
    }

    @Test func onlyCongressGetsTotals() throws {
        let book = try Self.book()
        #expect(book.totals(for: Self.member("H000001", .cabinet)) == nil)
        #expect(book.totals(for: Self.member("H000001", .house, roster: false)) == nil)
    }

    @Test func sharesUseOnlyListedParts() throws {
        let totals = try #require(Self.book().totals(for: Self.member("H000001", .house)))
        #expect(totals.shares.map(\.label) == ["Individuals", "PACs and other committees"])
        #expect(totals.shares.first?.fraction == 0.6)
    }

    @Test func missingNumbersNeverReadAsZero() throws {
        let totals = try #require(Self.book().totals(for: Self.member("S000001", .senate)))
        #expect(MoneyRules.dollars(totals.receipts) == "Not reported")
        #expect(totals.shares.isEmpty)
        #expect(MoneyRules.dollars(0) == "$0")
        #expect(MoneyRules.dollars(1_250_000) == "$1,250,000")
    }

    @Test func coverageReadsPlainly() throws {
        let book = try Self.book()
        let totals = try #require(book.totals(for: Self.member("H000001", .house)))
        #expect(MoneyRules.coverage(totals, cycle: 2026)
                == "January 1, 2025 – November 23, 2026 · 2026 cycle")
        let empty = try #require(book.totals(for: Self.member("S000001", .senate)))
        #expect(MoneyRules.coverage(empty, cycle: 2026) == "2026 cycle")
    }

    @Test func onlyFecLinksAreAccepted() {
        let broken = Self.sample.replacingOccurrences(of: "https://www.fec.gov/data/candidate/S8MI00004",
                                                      with: "https://example.com/S8MI00004")
        #expect(throws: MoneyBook.LoadError.self) {
            try MoneyBook.decode(Data(broken.utf8))
        }
    }
}
