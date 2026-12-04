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
                        LoFiStat(label: "President", value: String(snapshot.count(.president)))
                    }
                    LoFiNote(snapshot.source + " · Congress " + String(snapshot.congress)
                             + " · captured " + snapshot.captured
                             + ". Senate classes from senate.gov. The President's entry is "
                             + "typed and reviewed by hand from whitehouse.gov.")
                } else {
                    LoFiNote("No roster file found. Run Tools/congress_roster.py on your Mac "
                             + "and add the roster JSON to the PolicyWatch target.")
                }
                LoFiHeader("Portraits")
                Text("Each photo is the official portrait that Congress.gov or the White House "
                     + "lists for that person. The credit under the photo on each profile is "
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
                            LoFiListRow(title: official.name + " · " + official.chamber.rawValue,
                                        showsChevron: true) {
                                PortraitView(official: official, size: 28)
                            }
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
