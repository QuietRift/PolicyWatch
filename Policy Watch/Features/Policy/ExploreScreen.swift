import SwiftUI

/// Explore, laid out like the Lo-Fi wireframe: search, level chips, topics,
/// your city and recently updated.
struct ExploreScreen: View {
    /// false when Home pushes this screen, so the back button stays.
    var isRoot = true
    @EnvironmentObject var feed: Feed
    @State private var query = ""
    @State private var level: BillLevel?
    @State private var topic: Topic?

    private var catalog: [Policy] {
        LoFiMath.unique(feed.items + Policy.federal + Policy.state + Policy.samples + Trending.demo.map(\.policy))
    }

    private var results: [Policy] {
        LoFiMath.explore(catalog, query: query, level: level, topic: topic)
    }

    private var isFiltering: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || level != nil || topic != nil
    }

    private var recent: [Policy] {
        Array((feed.items.isEmpty ? Policy.samples : feed.items).prefix(3))
    }

    private let levels: [BillLevel?] = [nil] + Submission.billLevels.map { Optional($0) }

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                LoFiTitle("Explore")
                    .padding(.top, 8)
                LoFiSearchField(prompt: "Search all bills and policies", text: $query)
                LoFiChipPicker(options: levels, selection: $level) { $0?.rawValue ?? "All" }
                if isFiltering {
                    resultsSection
                } else {
                    topicsSection
                    citySection
                    recentSection
                }
            }
            .loFiScreen()
        }
        .background(LoFi.background)
        .navigationTitle("Explore")
        .toolbar(isRoot ? .hidden : .visible, for: .navigationBar)
    }

    private var resultsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            LoFiHeader(title: String(results.count) + " results") {
                if let topic {
                    Button {
                        self.topic = nil
                    } label: {
                        LoFiChip(title: topic.rawValue + "  ✕", selected: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear topic " + topic.rawValue)
                }
            }
            if results.isEmpty {
                LoFiNote("No matching records in the loaded catalog.")
            }
            ForEach(results) { item in
                NavigationLink {
                    PolicyDetail(item: item)
                } label: {
                    PolicyRow(item: item)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var topicsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            LoFiHeader("Topics")
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(Topic.allCases) { item in
                    Button {
                        topic = item
                    } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            LoFiPlaceholder(size: 24)
                            Text(item.rawValue)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(LoFi.ink)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
                        .loFiCard(fill: LoFi.bar)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Topic: " + item.rawValue)
                }
            }
        }
    }

    private var citySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            LoFiHeader("Your city")
            NavigationLink {
                CityGovernmentScreen()
            } label: {
                LoFiCardRow(title: "City of Detroit", subtitle: "Officials · Ordinances · Meetings") {
                    LoFiPlaceholder(size: 42)
                } trailing: {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(LoFi.muted)
                }
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
        }
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoFiHeader("Recently updated")
                .padding(.bottom, 6)
            ForEach(recent) { item in
                NavigationLink {
                    PolicyDetail(item: item)
                } label: {
                    LoFiListRow(item.headline + " · " + LoFiMath.level(of: item), showsChevron: true)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

#Preview {
    NavigationStack {
        ExploreScreen()
    }
    .environmentObject(Feed())
    .environmentObject(Library())
}
