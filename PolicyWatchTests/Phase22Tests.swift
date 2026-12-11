import Foundation
import Testing
@testable import Policy_Watch

/// Phase 22: offline judging build. Sample bytes only; not real records.
@MainActor
struct Phase22Tests {
    static let michigan = """
    {"source": "Open States API v3", "jurisdiction": "Michigan", "session": "2025-2026",
     "captured": "2026-12-11T12:00:00+00:00",
     "legislators": [{"id": "ocd-person/1", "name": "Pat Doe", "sortName": "Doe, Pat",
       "chamber": "State Senate", "district": "1", "party": "Democratic Party",
       "photo": null, "source": null}],
     "bills": [
      {"id": "ocd-bill/1", "label": "HB 1", "title": "One", "stage": "Introduced",
       "source": "https://legislature.mi.gov/Bills/Bill?ObjectName=2026-HB-1"},
      {"id": "ocd-bill/1", "label": "HB 1", "title": "One", "stage": "Introduced",
       "source": "https://legislature.mi.gov/Bills/Bill?ObjectName=2026-HB-1"},
      {"id": "ocd-bill/2", "label": "SB 2", "title": "Two", "stage": "In committee",
       "source": "https://legislature.mi.gov/Bills/Bill?ObjectName=2026-SB-2"}]}
    """

    static let register = Data("""
    {"source": "Federal Register API v1", "captured": "2026-12-11T12:00:00Z",
     "results": [{"document_number": "TEST-0002", "title": "Snapshot rule", "type": "Rule",
       "publication_date": "2026-12-10",
       "html_url": "https://www.federalregister.gov/d/TEST-0002",
       "pdf_url": null, "abstract": null, "agencies": [{"name": "Test Agency"}]}]}
    """.utf8)

    @Test func repeatedStateBillsNoLongerHideLegislators() throws {
        let book = try #require(StateBook.decode(Data(Self.michigan.utf8)))
        #expect(book.file.bills.map(\.id) == ["ocd-bill/1", "ocd-bill/2"])
        #expect(book.officials.count == 1)
    }

    @Test func freshInstallShowsTheBundledSnapshot() {
        let feed = Feed(source: FakeSource(fails: true), defaults: scratchDefaults(),
                        bundled: Self.register)
        #expect(feed.items.map(\.id) == ["fr-TEST-0002"])
        #expect(feed.checked != nil)
        #expect(feed.problem == nil)
    }

    @Test func offlineRefreshKeepsTheSnapshot() async {
        let feed = Feed(source: FakeSource(fails: true), defaults: scratchDefaults(),
                        bundled: Self.register)
        await feed.refresh()
        #expect(feed.items.count == 1)
        #expect(feed.problem != nil)
    }

    @Test func startersAreFollowedOnlyOnFirstLaunch() {
        let defaults = scratchDefaults()
        let bill = Policy.samples[0]
        let first = Library(defaults: defaults, starters: [bill])
        #expect(first.items(on: .watch).map(\.id) == [bill.id])
        first.toggle(bill, on: .watch)
        let again = Library(defaults: defaults, starters: [bill])
        #expect(again.items(on: .watch).isEmpty)
    }

    @Test func judgingBuildShowsOnlyRealLevels() {
        #expect(Submission.judging, "Set Submission.judging back to true before you submit.")
        #expect(Submission.billLevels == [.federal, .state])
    }
}
