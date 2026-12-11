import SwiftUI

/// The Politicians tab, top down: President and Cabinet, Senate, House, then the state
/// legislature. On All, each group shows three bigger cards and a See all button.
/// Real people come from the bundled roster (Roster.swift) and state files (StateRecord.swift).
struct MoneyDirectory: View {
    @State private var query = ""
    @State private var group = PoliticianGroup.all
    @AppStorage("profile.follows.v1") private var followData = Data()

    private var follows: ProfileFollows { ProfileFollows.decode(followData) }

    /// Without a roster file, the fictional fixtures fill the list so the tab still works.
    private var source: [Official] {
        (Official.roster.isEmpty ? RosterRules.sorted(Official.directory) : Official.roster)
            + Official.state
    }

    /// Phase 20: real state legislators replace the fictional state and local samples.
    private var hasStateData: Bool { !Official.state.isEmpty }

    private var searching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func members(of group: PoliticianGroup) -> [Official] {
        source.filter { group.includes($0.chamber) }
    }

    private var results: [Official] {
        source.filter { group.includes($0.chamber) && RosterRules.matches($0, query) }
    }

    private var followed: [Official] {
        Official.everyone.filter { follows.contains($0.id) }
    }

    /// State and local fixtures, shown only when no state file is in the app.
    private var moneyOnly: [MoneyCandidate] {
        let federal = Set(Official.directory.map(\.id))
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return MoneyCandidate.directory.filter { person in
            !federal.contains(person.id)
                && (term.isEmpty || [person.name, person.office, person.place]
                    .contains { $0.localizedCaseInsensitiveContains(term) })
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                LoFiTitle("Politicians")
                    .padding(.top, 8)
                LoFiSearchField(prompt: "Search by name, state, district or office", text: $query)
                LoFiChipPicker(options: PoliticianGroup.allCases, selection: $group) { $0.rawValue }
                if Official.roster.isEmpty {
                    LoFiNote("Roster file missing. Showing fictional profiles. "
                             + "See Profile sources below.")
                }
                if group == .local && !hasStateData {
                    localList
                } else if searching || group != .all {
                    fullList
                } else {
                    overview
                }
                VStack(alignment: .leading, spacing: 8) {
                    footerLink("Profile sources ›") { RosterSourceScreen() }
                    if !Submission.judging {
                        if !Official.roster.isEmpty {
                            footerLink("Demo profiles ›") { DemoProfilesScreen() }
                        }
                        footerLink("Federal source sample ›") { FederalSample() }
                    }
                }
                .padding(.top, 10)
            }
            .loFiScreen()
        }
        .background(LoFi.background)
        .navigationTitle("Politicians")
        .toolbar(.hidden, for: .navigationBar)
    }

    /// The All tab: following, then three people per group, top down.
    @ViewBuilder private var overview: some View {
        if !followed.isEmpty {
            LoFiLabel("Following")
                .padding(.top, 6)
            ForEach(followed) { official in
                PoliticianCard(official: official)
            }
        }
        ForEach(PoliticianGroup.sections.filter { $0 != .local || hasStateData }) { section in
            let everyone = members(of: section)
            GroupHeader(title: section.title, count: everyone.count) {
                group = section
            }
            if everyone.isEmpty {
                LoFiNote("No one loaded for this group yet.")
            }
            ForEach(RosterRules.preview(everyone, follows: follows,
                                        pinFollowed: section != .executive)) { official in
                PoliticianCard(official: official)
            }
        }
        if !hasStateData {
            GroupHeader(title: PoliticianGroup.local.title, count: moneyOnly.count) {
                group = .local
            }
            ForEach(moneyOnly.prefix(3)) { person in
                localCard(person)
            }
            LoFiNote("State and local people are fictional samples until state data arrives.")
        }
    }

    /// One group, or search results, as compact rows.
    @ViewBuilder private var fullList: some View {
        LoFiLabel((searching ? "Results" : group.title) + " · " + String(results.count))
            .padding(.top, 6)
        LazyVStack(spacing: 0) {
            ForEach(results) { official in
                NavigationLink {
                    ProfileScreen(official: official)
                } label: {
                    OfficialRow(official: official)
                }
                .buttonStyle(.plain)
            }
        }
        if results.isEmpty {
            LoFiNote("No matching profiles.")
        }
    }

    @ViewBuilder private var localList: some View {
        LoFiLabel("State and local · Follow the Money only")
            .padding(.top, 6)
        ForEach(moneyOnly) { person in
            localCard(person)
        }
        if moneyOnly.isEmpty {
            LoFiNote("No matching profiles.")
        }
        LoFiNote("State and local people are fictional samples until state data arrives.")
    }

    private func localCard(_ person: MoneyCandidate) -> some View {
        NavigationLink {
            MoneyOnlyProfile(person: person)
        } label: {
            HStack(spacing: 14) {
                LoFiPlaceholder(size: 64, circle: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(person.name)
                        .font(.headline)
                        .foregroundStyle(LoFi.ink)
                    Text(person.office + " · " + person.place)
                        .font(.footnote)
                        .foregroundStyle(LoFi.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(LoFi.muted)
                    .accessibilityHidden(true)
            }
            .padding(14)
            .loFiCard()
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }

    private func footerLink<Destination: View>(
        _ title: String,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink(destination: destination()) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(LoFi.secondary)
        }
    }
}

/// State and local people: money only until full profiles cover them.
struct MoneyOnlyProfile: View {
    let person: MoneyCandidate

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    LoFiPlaceholder(size: 64, circle: true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(person.name)
                            .font(.title2.bold())
                            .foregroundStyle(LoFi.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text(person.office + " · " + person.place)
                            .font(.footnote)
                            .foregroundStyle(LoFi.secondary)
                    }
                }
                Text("Demo committee · " + person.committee)
                    .font(.subheadline)
                    .foregroundStyle(LoFi.ink)
                LoFiNote("Full profiles cover Congress and the President for now.")
                NavigationLink {
                    FundingScreen(person: person)
                } label: {
                    Text("Funding ›")
                }
                .buttonStyle(LoFiSecondaryButtonStyle())
            }
            .loFiScreen()
            .padding(.top, 8)
        }
        .background(LoFi.background)
        .navigationTitle(person.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
