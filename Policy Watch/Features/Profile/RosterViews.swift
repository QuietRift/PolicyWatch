import SwiftUI

/// An official portrait from the roster, or initials while it loads or when there is none.
struct PortraitView: View {
    let official: Official
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let url = official.photo {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(width: size, height: size, alignment: .top)
                    case .failure:
                        initials
                    default:
                        Circle().fill(LoFi.placeholder)
                    }
                }
            } else {
                initials
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(LoFi.line, lineWidth: 1))
        .accessibilityHidden(true)
    }

    private var initials: some View {
        LoFiPlaceholder(size: size, circle: true, text: official.initials)
    }
}

/// One person in a list: photo, name and party, and the seat lined up under the name.
struct OfficialRow: View {
    let official: Official

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                PortraitView(official: official, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    NameAndParty(official: official, font: .subheadline)
                    Text(official.seat)
                        .font(.caption)
                        .foregroundStyle(LoFi.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(LoFi.muted)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
            Rectangle()
                .fill(LoFi.divider)
                .frame(height: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The name, then the party in slate. No party listed means no label.
struct NameAndParty: View {
    let official: Official
    var font: Font = .subheadline

    var body: some View {
        let party = RosterRules.partyLabel(official.party)
        (Text(official.name).font(font.weight(.semibold)).foregroundStyle(LoFi.ink)
            + Text(party.isEmpty ? "" : "  " + party).font(.caption).foregroundStyle(LoFi.secondary))
            .multilineTextAlignment(.leading)
    }
}

/// A bigger card for the three people a group shows on the All tab.
struct PoliticianCard: View {
    let official: Official
    @AppStorage("profile.follows.v1") private var followData = Data()

    private var follows: ProfileFollows { ProfileFollows.decode(followData) }
    private var following: Bool { follows.contains(official.id) }

    var body: some View {
        HStack(spacing: 14) {
            NavigationLink {
                ProfileScreen(official: official)
            } label: {
                HStack(spacing: 14) {
                    PortraitView(official: official, size: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        NameAndParty(official: official, font: .headline)
                        Text(official.seat)
                            .font(.footnote)
                            .foregroundStyle(LoFi.secondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            Button {
                var updated = follows
                updated.toggle(official.id)
                followData = updated.encoded()
            } label: {
                Image(systemName: following ? "checkmark" : "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LoFi.ink)
                    .frame(width: 36, height: 28)
                    .loFiCard(fill: LoFi.fill, radius: 14)
            }
            .buttonStyle(.plain)
            .accessibilityLabel((following ? "Unfollow " : "Follow ") + official.name)
        }
        .padding(14)
        .loFiCard()
    }
}

/// A group heading with its count and a See all button on the right.
struct GroupHeader: View {
    let title: String
    let count: Int
    let seeAll: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.title3.bold())
                .foregroundStyle(LoFi.ink)
                .accessibilityAddTraits(.isHeader)
            Text(String(count))
                .font(.footnote)
                .foregroundStyle(LoFi.secondary)
            Spacer()
            Button("See all", action: seeAll)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(LoFi.accent)
                .accessibilityLabel("See all " + title)
        }
        .padding(.top, 10)
    }
}

/// What the Politicians tab is built from, and what isn't loaded yet.
struct RosterSourceScreen: View {
    private let roster = Roster.current

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                LoFiTitle("Profile sources")
                if let snapshot = roster?.snapshot {
                    HStack(spacing: 10) {
                        LoFiStat(label: "Senate", value: String(snapshot.count(.senate)))
                        LoFiStat(label: "House", value: String(snapshot.count(.house)))
                        LoFiStat(label: "Executive", value: String(snapshot.count(.president)
                                                                + snapshot.count(.cabinet)))
                    }
                    LoFiNote(snapshot.source + " · Congress " + String(snapshot.congress)
                             + " · captured " + snapshot.captured
                             + ". Senate classes from senate.gov. The President and the Cabinet "
                             + "are typed and reviewed by hand from whitehouse.gov and each "
                             + "department's own site.")
                } else {
                    LoFiNote("No roster file found. Run Tools/congress_roster.py on your Mac "
                             + "and add the roster JSON to the PolicyWatch target.")
                }
                LoFiHeader("Portraits")
                Text("Each photo is the official portrait that Congress.gov, the White House or "
                     + "a federal department lists for that person. The credit under the photo on each profile is "
                     + "the credit that source gives. A missing photo shows initials.")
                    .font(.footnote)
                    .foregroundStyle(LoFi.ink)
                LoFiHeader("Not loaded yet")
                Text("Roll-call votes, campaign finance and reviewed statements are empty on "
                     + "real profiles for now. Each one arrives in its own phase, from its "
                     + "official source.")
                    .font(.footnote)
                    .foregroundStyle(LoFi.ink)
                VStack(alignment: .leading, spacing: 8) {
                    Link("Congress.gov API", destination: URL(string: "https://api.congress.gov/")!)
                    Link("Senate contact list", destination: URL(
                        string: "https://www.senate.gov/general/contact_information/senators_cfm.xml")!)
                    Link("Biographical Directory of Congress",
                         destination: URL(string: "https://bioguide.congress.gov/")!)
                }
                .font(.footnote)
            }
            .loFiScreen()
            .padding(.top, 8)
        }
        .background(LoFi.background)
        .navigationTitle("Profile sources")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The Phase 10 fixtures, kept for testing every profile state.
struct DemoProfilesScreen: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                LoFiTitle("Demo profiles")
                LoFiNote("Fictional people for testing the profile template. "
                         + "No real person is represented.")
                VStack(spacing: 0) {
                    ForEach(Official.directory) { official in
                        NavigationLink {
                            ProfileScreen(official: official)
                        } label: {
                            OfficialRow(official: official)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .loFiScreen()
            .padding(.top, 8)
        }
        .background(LoFi.background)
        .navigationTitle("Demo profiles")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        RosterSourceScreen()
    }
}
