import SwiftUI

/// The Politicians tab, laid out like the Lo-Fi wireframe.
struct MoneyDirectory: View {
    @State private var query = ""
    @State private var chamber = ChamberFilter.all
    @AppStorage("profile.follows.v1") private var followData = Data()

    private var follows: ProfileFollows { ProfileFollows.decode(followData) }

    private var term: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var officials: [Official] {
        Official.directory
            .filter { official in
                chamber.includes(official.chamber)
                    && (term.isEmpty || [official.name, official.chamber.rawValue, official.seat]
                        .contains { $0.localizedCaseInsensitiveContains(term) })
            }
            .sorted { $0.name < $1.name }
    }

    private var followed: [Official] {
        officials.filter { follows.contains($0.id) }
    }

    /// State and local fixtures stay money-only until a later phase.
    private var moneyOnly: [MoneyCandidate] {
        guard chamber == .all else { return [] }
        let federal = Set(Official.directory.map(\.id))
        return MoneyCandidate.directory.filter { person in
            !federal.contains(person.id)
                && (term.isEmpty || [person.name, person.office, person.place]
                    .contains { $0.localizedCaseInsensitiveContains(term) })
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                LoFiTitle("Politicians")
                    .padding(.top, 8)
                LoFiSearchField(prompt: "Search by name, state or district", text: $query)
                LoFiChipPicker(options: ChamberFilter.allCases, selection: $chamber) { $0.rawValue }
                LoFiLabel("Following")
                    .padding(.top, 6)
                if followed.isEmpty {
                    LoFiNote("Open a profile and tap Follow to keep that person here.")
                }
                ForEach(followed) { official in
                    card(official)
                }
                LoFiLabel("All members (A–Z) · fictional profiles")
                    .padding(.top, 6)
                VStack(spacing: 0) {
                    ForEach(officials) { official in
                        NavigationLink {
                            ProfileScreen(official: official)
                        } label: {
                            LoFiListRow(title: official.name + " · " + official.chamber.rawValue,
                                        showsChevron: true) {
                                LoFiPlaceholder(size: 28, circle: true, text: official.initials)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                if officials.isEmpty {
                    LoFiNote("No matching profiles.")
                }
                if !moneyOnly.isEmpty {
                    LoFiLabel("State and local · Follow the Money only")
                        .padding(.top, 6)
                    VStack(spacing: 0) {
                        ForEach(moneyOnly) { person in
                            NavigationLink {
                                MoneyOnlyProfile(person: person)
                            } label: {
                                LoFiListRow(title: person.name + " · " + person.office,
                                            showsChevron: true) {
                                    LoFiPlaceholder(size: 28, circle: true)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                NavigationLink {
                    FederalSample()
                } label: {
                    Text("Federal source sample ›")
                        .font(.footnote)
                        .foregroundStyle(LoFi.secondary)
                }
                .padding(.top, 6)
            }
            .loFiScreen()
        }
        .background(LoFi.background)
        .navigationTitle("Politicians")
        .toolbar(.hidden, for: .navigationBar)
    }

    /// A followed person: photo, name, office and a follow toggle.
    private func card(_ official: Official) -> some View {
        HStack(spacing: 12) {
            NavigationLink {
                ProfileScreen(official: official)
            } label: {
                HStack(spacing: 12) {
                    LoFiPlaceholder(size: 44, circle: true, text: official.initials)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(official.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(LoFi.ink)
                        Text(official.officeLine)
                            .font(.caption)
                            .foregroundStyle(LoFi.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            Button {
                toggle(official.id)
            } label: {
                Image(systemName: follows.contains(official.id) ? "checkmark" : "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LoFi.ink)
                    .frame(width: 36, height: 28)
                    .loFiCard(fill: LoFi.fill, radius: 14)
            }
            .buttonStyle(.plain)
            .accessibilityLabel((follows.contains(official.id) ? "Unfollow " : "Follow ")
                                + official.name)
        }
        .padding(12)
        .loFiCard()
    }

    private func toggle(_ id: String) {
        var updated = follows
        updated.toggle(id)
        followData = updated.encoded()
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
