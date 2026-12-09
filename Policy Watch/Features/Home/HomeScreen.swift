import SwiftUI

/// The Dashboard tab (the file keeps its Phase 14 name): greeting, profile avatar, search,
/// watchlist and the bills row. Phase 21 removed the app name and the Profile tab.
struct HomeScreen: View {
    @EnvironmentObject var feed: Feed
    @EnvironmentObject var library: Library
    @State private var level = BillLevel.federal

    private var followed: [Policy] { library.items(on: .watch) }

    private var watchlist: [Policy] {
        Watchlist.preview(followed: followed,
                          current: feed.items + Policy.federal + Policy.state + Policy.samples)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                NavigationLink {
                    ExploreScreen(isRoot: false)
                } label: {
                    LoFiSearchPill(prompt: "Search bills, politicians, cities")
                }
                .buttonStyle(.plain)
                watchlistSection
                trendingSection
                feedStatus
            }
            .loFiScreen()
        }
        .background(LoFi.background)
        .navigationTitle("Dashboard")
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: Policy.self) { item in
            PolicyDetail(item: item)
        }
        .navigationDestination(for: TrendingBill.self) { bill in
            PolicyDetail(item: bill.policy)
        }
        .refreshable { await feed.refresh() }
        .task {
            if feed.checked == nil { await feed.refresh() }
        }
    }

    /// The greeting is the screen title. The avatar opens Profile.
    private var header: some View {
        HStack(alignment: .center) {
            LoFiTitle(LoFiMath.greeting(hour: Calendar.current.component(.hour, from: .now)))
            Spacer()
            NavigationLink {
                Preferences()
            } label: {
                ProfileAvatar()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Profile")
            .accessibilityHint("Opens your profile, reminders and workspace")
        }
        .padding(.top, 8)
    }

    private var watchlistSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            LoFiHeader(title: "Your watchlist") {
                if Watchlist.showsSeeAll(followed.count) {
                    NavigationLink("See all ›") {
                        PolicyShelf(shelf: .watch)
                    }
                    .font(.subheadline)
                    .foregroundStyle(LoFi.secondary)
                    .accessibilityLabel("See all " + String(followed.count))
                    .accessibilityHint("Opens your full watchlist")
                }
            }
            if watchlist.isEmpty {
                LoFiNote("Follow a policy to see its next action here.")
            }
            ForEach(watchlist) { item in
                NavigationLink(value: item) {
                    PolicyRow(item: item)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// Phase 19 and 20: Federal and State show real bills by latest action. There are no
    /// real search counts, so real bills are never shown as "most searched".
    private var realBills: [Policy] {
        switch level {
        case .federal: Policy.federal
        case .state: Policy.state
        case .local: []
        }
    }

    private var showsReal: Bool { !realBills.isEmpty }

    private var realHeading: String {
        level == .federal ? "Latest action in Congress"
            : "Latest action in the " + (Policy.state.first?.legislature ?? "legislature")
    }

    private var trendingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            LoFiHeader(showsReal ? realHeading : "Most searched bills")
            LoFiChipPicker(options: BillLevel.allCases, selection: $level) { $0.rawValue }
            VStack(spacing: 0) {
                if showsReal {
                    ForEach(realBills.prefix(5)) { item in
                        NavigationLink(value: item) {
                            LoFiListRow(item.headline, showsChevron: true)
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    ForEach(Array(Trending.ranked(level).enumerated()), id: \.element.id) { index, bill in
                        NavigationLink(value: bill) {
                            LoFiListRow(String(index + 1) + ". " + bill.policy.headline,
                                        showsChevron: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            NavigationLink {
                BillsScreen(isRoot: false, level: level)
            } label: {
                Text("See all " + level.rawValue + " bills ›")
                    .font(.subheadline)
                    .foregroundStyle(LoFi.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the full bill list")
            Text(showsReal
                 ? "Real bills, newest action first. Search counts aren't collected, so this "
                     + "isn't a popularity ranking."
                 : "Demo ranking with fictional bills. Not real search data.")
                .font(.caption)
                .foregroundStyle(LoFi.muted)
        }
    }

    /// Kept small at the bottom: when records were checked, and a way to retry.
    private var feedStatus: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let checked = feed.checked {
                Text("Records last checked "
                     + checked.formatted(date: .abbreviated, time: .shortened) + ".")
            }
            if let problem = feed.problem {
                Text(problem)
            }
            Button(refreshLabel) {
                Task { await feed.refresh() }
            }
            .disabled(feed.loading)
        }
        .font(.caption)
        .foregroundStyle(LoFi.muted)
        .padding(.top, 4)
    }

    private var refreshLabel: String {
        if feed.loading { return "Checking…" }
        return feed.problem == nil ? "Refresh records" : "Try again"
    }
}

/// The circle at the top right of Dashboard. A person glyph shows it can be tapped.
struct ProfileAvatar: View {
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            LoFiPlaceholder(size: size, circle: true)
            Image(systemName: "person.fill")
                .font(.system(size: size * 0.42))
                .foregroundStyle(LoFi.secondary)
        }
        .frame(width: 44, height: 44)
        .contentShape(Circle())
    }
}

/// One record as a wireframe card: icon, short name, place, and the colored status badge.
struct PolicyRow: View {
    let item: Policy

    var body: some View {
        HStack(spacing: 12) {
            LoFiPlaceholder(size: 36)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.headline)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LoFi.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    Text(item.isSample ? LoFiMath.level(of: item) + " · Sample"
                                       : LoFiMath.level(of: item))
                        .font(.caption)
                        .foregroundStyle(LoFi.secondary)
                        .lineLimit(1)
                    StageBadge(label: item.stage.rawValue, stage: item.stage)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(LoFi.muted)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .loFiCard()
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        HomeScreen()
    }
    .environmentObject(Feed())
    .environmentObject(Library())
}
