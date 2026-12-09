import SwiftUI

/// The Bills tab: every bill the app has, by level, with search and stage filters.
/// Real bills show when their data file is in the app; otherwise the level shows the
/// labeled demo bills, never mixed with real ones.
struct BillsScreen: View {
    /// false when Dashboard pushes this screen, so the back button stays.
    var isRoot = true
    @State private var level: BillLevel
    @State private var query = ""
    @State private var stage: Stage?

    init(isRoot: Bool = true, level: BillLevel = .federal) {
        self.isRoot = isRoot
        _level = State(initialValue: level)
    }

    private var bills: [Policy] {
        BillsMath.bills(for: level, federal: Policy.federal, state: Policy.state,
                        demo: BillsMath.demo)
    }

    /// Search applied, stage not yet, so each stage chip can show its count.
    private var searched: [Policy] {
        BillsMath.filter(bills, query: query, stage: nil)
    }

    private var shown: [Policy] {
        BillsMath.filter(bills, query: query, stage: stage)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if isRoot {
                    LoFiTitle("Bills")
                        .padding(.top, 8)
                }
                LoFiSearchField(prompt: "Search by name, number or sponsor", text: $query)
                LoFiTabs(options: BillLevel.allCases, selection: $level) { $0.rawValue }
                LoFiChipPicker(options: BillsMath.stages, selection: $stage) { option in
                    BillsMath.chipLabel(option, in: searched)
                }
                listSection
            }
            .loFiScreen()
        }
        .background(LoFi.background)
        .navigationTitle("Bills")
        .toolbar(isRoot ? .hidden : .visible, for: .navigationBar)
        .onChange(of: level) { stage = nil }
    }

    private var listSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            LoFiHeader(BillsMath.countLabel(shown.count))
            Text(BillsMath.sourceNote(level: level, isDemo: BillsMath.isDemo(bills),
                                      legislature: bills.first?.legislature))
                .font(.caption)
                .foregroundStyle(LoFi.muted)
            if shown.isEmpty {
                LoFiNote(bills.isEmpty ? "No bills at this level yet."
                                       : "No bills match. Try another word or stage.")
            }
            LazyVStack(spacing: 8) {
                ForEach(shown) { item in
                    NavigationLink {
                        PolicyDetail(item: item)
                    } label: {
                        PolicyRow(item: item)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Small rules behind the Bills tab, kept out of the view so they can be tested.
enum BillsMath {
    /// The stage chips, in the order a bill moves. Published is for Federal Register
    /// documents, which aren't bills, so it isn't offered.
    static let stages: [Stage?] = [nil, .introduced, .inCommittee, .pending, .enacted, .failed]

    /// Every fictional bill: the sample local proposals and the demo ranking.
    static var demo: [Policy] {
        LoFiMath.unique(Policy.samples + Trending.demo.map(\.policy))
    }

    /// Real bills for the level when its data file is loaded, otherwise the demo bills
    /// for that level. Federal Register documents are never listed here.
    static func bills(for level: BillLevel, federal: [Policy], state: [Policy],
                      demo: [Policy]) -> [Policy] {
        let real: [Policy] = switch level {
        case .federal: federal
        case .state: state
        case .local: []
        }
        let source = real.isEmpty
            ? demo.filter { LoFiMath.billLevel(of: $0) == level }
            : real
        return LoFiMath.unique(source.filter { $0.documentType == nil })
    }

    static func isDemo(_ bills: [Policy]) -> Bool {
        bills.allSatisfy(\.isSample)
    }

    /// "HR 1049", "h.r.1049" and "H.R. 1049" all read "hr1049".
    static func squeeze(_ text: String) -> String {
        text.lowercased().filter { !$0.isWhitespace && $0 != "." }
    }

    static func matches(_ item: Policy, query: String) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return true }
        if LoFiMath.matches(item, query: term) { return true }
        let extra = [item.billNumber, item.sponsor, item.policyArea, item.legislature]
            .compactMap { $0 }
        if extra.contains(where: { $0.localizedCaseInsensitiveContains(term) }) { return true }
        guard let number = item.billNumber else { return false }
        let key = squeeze(term)
        return !key.isEmpty && squeeze(number).contains(key)
    }

    static func filter(_ bills: [Policy], query: String, stage: Stage?) -> [Policy] {
        bills.filter { item in
            (stage == nil || item.stage == stage) && matches(item, query: query)
        }
    }

    /// "All", or the stage with how many bills are in it, like "Pending 12".
    static func chipLabel(_ stage: Stage?, in bills: [Policy]) -> String {
        guard let stage else { return "All" }
        return stage.rawValue + " " + String(bills.filter { $0.stage == stage }.count)
    }

    static func countLabel(_ count: Int) -> String {
        count == 1 ? "1 bill" : String(count) + " bills"
    }

    /// The line under the count that says where the list comes from.
    static func sourceNote(level: BillLevel, isDemo: Bool, legislature: String?) -> String {
        if isDemo {
            return level == .local
                ? "Demo bills with fictional names. Real city records come in a later phase."
                : "Demo bills with fictional names. Real " + level.rawValue.lowercased()
                    + " bills show here once their data file is in the app."
        }
        switch level {
        case .federal:
            return "From Congress.gov, newest action first."
        case .state:
            return "From the " + (legislature ?? "state legislature")
                + " by way of Open States, newest action first."
        case .local:
            return "Newest action first."
        }
    }
}

#Preview {
    NavigationStack {
        BillsScreen()
    }
    .environmentObject(Feed())
    .environmentObject(Library())
}
