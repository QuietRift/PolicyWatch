import Foundation
import Testing
@testable import Policy_Watch

struct Phase14Tests {
    @Test func chamberChipsFilterByChamber() {
        #expect(ChamberFilter.all.includes(.president))
        #expect(ChamberFilter.senate.includes(.senate))
        #expect(!ChamberFilter.house.includes(.senate))
        #expect(ChamberFilter.president.includes(.president))
    }

    @Test func fundingSharesUseDisclosedReceiptsOnly() {
        let shares = LoFiMath.shares(MoneyCandidate.directory[0].entries(cycle: 2026))
        #expect(shares.map(\.kind) == [.individual, .committee])
        #expect(abs(shares[0].fraction - 0.2) < 0.001)
        #expect(abs(shares.map(\.fraction).reduce(0, +) - 1) < 0.001)
        #expect(LoFiMath.shares([]).isEmpty)
    }

    @Test func greetingFollowsTheHour() {
        #expect(LoFiMath.greeting(hour: 8) == "Good morning")
        #expect(LoFiMath.greeting(hour: 14) == "Good afternoon")
        #expect(LoFiMath.greeting(hour: 21) == "Good evening")
    }

    @Test func timelineEndsWithTheNextStep() {
        let bus = Policy.samples[0]
        let steps = LoFiMath.steps(for: bus, history: PolicyHistory.sample(for: bus))
        #expect(steps.count == 3)
        #expect(steps.first?.date == "Oct 28")
        #expect(steps.dropLast().allSatisfy { $0.done })
        #expect(steps.last?.done == false)
        let library = LoFiMath.steps(for: Policy.samples[1], history: nil)
        #expect(library.first?.date == "Oct. 30")
        #expect(library.first?.title == "Introduced at council")
    }

    @Test func exploreFiltersByTopicAndLevel() {
        let catalog = LoFiMath.unique(Policy.samples + Trending.demo.map(\.policy))
        let taxes = LoFiMath.explore(catalog, query: "", level: nil, topic: .taxes)
        #expect(taxes.contains { $0.id == "trend-fed-highway" })
        #expect(!taxes.contains { $0.id == "demo-library" })
        let local = LoFiMath.explore(catalog, query: "", level: .local, topic: nil)
        #expect(local.count == 3)
        #expect(local.allSatisfy { LoFiMath.billLevel(of: $0) == .local })
        #expect(LoFiMath.unique(Policy.samples + Policy.samples).count == 2)
    }
}
