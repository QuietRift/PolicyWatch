import SwiftUI

enum CityTab: String, CaseIterable, Identifiable {
    case officials = "Officials"
    case ordinances = "Ordinances"
    case meetings = "Meetings"

    var id: Self { self }
}

/// One city's government, laid out like the Lo-Fi wireframe.
/// The name and .gov site come from the Phase 12 registry file when it is in the app.
/// Officials, ordinances and meetings are fictional samples until a later phase.
struct CityGovernmentScreen: View {
    var cityName = "Detroit"
    @State private var tab = CityTab.officials

    private static let directory = try? CityDirectory.bundled()

    private var entry: CityEntry? {
        let cities = Self.directory?.matching(cityName, kind: .city) ?? []
        return cities.first { $0.name.localizedCaseInsensitiveContains(cityName) } ?? cities.first
    }

    /// The main .gov site, opened only over HTTPS (see CityDomain.website).
    private var website: URL? {
        guard let entry else { return nil }
        let main = entry.domains.first { $0.domain == entry.primary }
        return main?.website ?? entry.domains.first?.website
    }

    private var officials: [MoneyCandidate] {
        MoneyCandidate.directory.filter { $0.place.localizedCaseInsensitiveContains(cityName) }
    }

    private var ordinances: [Policy] {
        LoFiMath.unique(Policy.samples + Trending.ranked(.local).map(\.policy))
    }

    private var meetings: [TimelineEvent] {
        PolicyHistory.sample(for: Policy.samples[0])?.events ?? []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                LoFiTabs(options: CityTab.allCases, selection: $tab) { $0.rawValue }
                switch tab {
                case .officials: officialsTab
                case .ordinances: ordinancesTab
                case .meetings: meetingsTab
                }
                Text(entry == nil
                     ? "City name only. Add cities-MI.json to the app to show the .gov site."
                     : "Name and website: .gov registry snapshot. Everything else on this "
                        + "screen is a fictional sample.")
                    .font(.caption)
                    .foregroundStyle(LoFi.muted)
#if DEBUG
                NavigationLink {
                    CityDirectoryScreen()
                } label: {
                    Text("All Michigan governments (test) ›")
                        .font(.footnote)
                        .foregroundStyle(LoFi.secondary)
                }
#endif
            }
            .loFiScreen()
            .padding(.top, 8)
        }
        .background(LoFi.background)
        .navigationTitle(entry?.name ?? "City of " + cityName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("")
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            LoFiPlaceholder(size: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text(entry?.name ?? "City of " + cityName)
                    .font(.title2.bold())
                    .foregroundStyle(LoFi.ink)
                    .accessibilityAddTraits(.isHeader)
                if let entry, let site = website {
                    Link(entry.state + " · " + entry.primary + " ↗", destination: site)
                        .font(.footnote)
                        .foregroundStyle(LoFi.secondary)
                } else {
                    Text("Michigan")
                        .font(.footnote)
                        .foregroundStyle(LoFi.secondary)
                }
            }
        }
    }

    @ViewBuilder private var officialsTab: some View {
        LoFiLabel("City Council · fictional sample")
        if officials.isEmpty {
            LoFiNote("No officials loaded for this city yet.")
        }
        ForEach(officials) { person in
            NavigationLink {
                MoneyOnlyProfile(person: person)
            } label: {
                LoFiCardRow(title: person.name, subtitle: person.office) {
                    LoFiPlaceholder(size: 40, circle: true)
                } trailing: {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(LoFi.muted)
                }
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
        }
        LoFiNote("Mayor and full council rosters come from city records in a later phase.")
    }

    @ViewBuilder private var ordinancesTab: some View {
        LoFiLabel("Local proposals · fictional samples")
        ForEach(ordinances) { item in
            NavigationLink {
                PolicyDetail(item: item)
            } label: {
                PolicyRow(item: item)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private var meetingsTab: some View {
        LoFiLabel("Recent committee actions · fictional sample")
        if meetings.isEmpty {
            LoFiNote("No meetings loaded.")
        }
        ForEach(meetings) { event in
            LoFiCardRow(title: event.text, subtitle: event.date) {
                LoFiPlaceholder(size: 32)
            } trailing: {
                EmptyView()
            }
            .accessibilityElement(children: .combine)
        }
        LoFiNote("Agendas usually live on a separate city system. Linking them comes in a "
                 + "later phase.")
    }
}

#Preview {
    NavigationStack {
        CityGovernmentScreen()
    }
    .environmentObject(Library())
}
