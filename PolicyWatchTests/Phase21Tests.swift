import Foundation
import Testing
@testable import Policy_Watch

struct Phase21Tests {
    static let congress = URL(string: "https://www.congress.gov/")

    static func bill(_ id: String, place: String = "Federal · Congress",
                     stage: Stage = .pending, number: String? = nil,
                     sponsor: String? = nil, real: Bool = true) -> Policy {
        Policy(id: id, title: "Bill " + id, place: place, stage: stage, summary: "",
               next: "", source: real ? congress : nil, billNumber: number,
               sponsor: sponsor)
    }

    @Test func realBillsReplaceTheDemo() {
        let real = Self.bill("us-119-hr-1", number: "H.R. 1")
        let demo = Self.bill("demo-fed", place: "Federal · fictional", real: false)
        let list = BillsMath.bills(for: .federal, federal: [real], state: [], demo: [demo])
        #expect(list.map(\.id) == ["us-119-hr-1"])
        #expect(!BillsMath.isDemo(list))
    }

    @Test func demoFillsAnEmptyLevelWithoutDocuments() {
        let local = Self.bill("demo-bus", place: "Riverbend · Sample County", real: false)
        let fed = Self.bill("demo-fed", place: "Federal · fictional", real: false)
        var rule = Self.bill("fr-1", place: "Federal · Register", stage: .published)
        rule.documentType = "Rule"
        let demo = [local, fed, rule]
        #expect(BillsMath.bills(for: .local, federal: [], state: [], demo: demo)
            .map(\.id) == ["demo-bus"])
        #expect(BillsMath.bills(for: .federal, federal: [], state: [], demo: demo)
            .map(\.id) == ["demo-fed"])
        #expect(BillsMath.isDemo([local]))
    }

    @Test func searchReadsBillNumbersAnyWay() {
        let item = Self.bill("a", number: "H.R. 1049", sponsor: "Rep. Sample, Sam")
        for query in ["hr1049", "HR 1049", "h.r. 1049", "1049", "sample, sam", ""] {
            #expect(BillsMath.matches(item, query: query), "\(query)")
        }
        #expect(!BillsMath.matches(item, query: "S. 1049"))
    }

    @Test func stageChipsCountAndFilter() {
        let list = [Self.bill("a", stage: .pending), Self.bill("b", stage: .pending),
                    Self.bill("c", stage: .enacted)]
        #expect(BillsMath.chipLabel(nil, in: list) == "All")
        #expect(BillsMath.chipLabel(.pending, in: list) == "Pending 2")
        #expect(BillsMath.chipLabel(.failed, in: list) == "Failed 0")
        #expect(BillsMath.filter(list, query: "", stage: .enacted).map(\.id) == ["c"])
        #expect(!BillsMath.stages.contains(.published))
    }

    @Test func labelsReadPlainly() {
        #expect(BillsMath.countLabel(1) == "1 bill")
        #expect(BillsMath.countLabel(0) == "0 bills")
        #expect(BillsMath.sourceNote(level: .federal, isDemo: false, legislature: nil)
            == "From Congress.gov, newest action first.")
        #expect(BillsMath.sourceNote(level: .state, isDemo: false,
                                     legislature: "Michigan Legislature")
            .contains("Michigan Legislature"))
        #expect(BillsMath.sourceNote(level: .state, isDemo: true, legislature: nil)
            .hasPrefix("Demo bills"))
    }
}
