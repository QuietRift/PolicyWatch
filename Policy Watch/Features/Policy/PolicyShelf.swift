import SwiftUI

/// The full watchlist (Home → See all), laid out like the Lo-Fi cards.
struct PolicyShelf: View {
    let shelf: Shelf
    @EnvironmentObject var feed: Feed
    @EnvironmentObject var library: Library
    @State private var query = ""

    private var records: [Policy] {
        let current = feed.items + Policy.federal + Policy.state + Policy.samples
        let selected: [Policy]
        if shelf == .explore {
            selected = current
        } else {
            selected = library.items(on: shelf).map { stored in
                current.first { $0.id == stored.id } ?? stored
            }
        }
        return selected.filter { LoFiMath.matches($0, query: query) }
    }

    private var emptyMessage: String {
        if !query.isEmpty {
            return "No matching records in the loaded catalog."
        }
        switch shelf {
        case .watch: return "Follow a policy to see its next action here."
        case .saved: return "Save a policy to keep it here."
        case .explore: return "No records loaded. Refresh Home and try again."
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                LoFiSearchField(prompt: "Title, agency, ID or place", text: $query)
                if records.isEmpty {
                    LoFiNote(emptyMessage)
                }
                ForEach(records) { item in
                    NavigationLink {
                        PolicyDetail(item: item)
                    } label: {
                        PolicyRow(item: item)
                    }
                    .buttonStyle(.plain)
                }
            }
            .loFiScreen()
            .padding(.top, 8)
        }
        .background(LoFi.background)
        .navigationTitle(shelf == .watch ? "Your watchlist" : shelf.title)
    }
}

enum SavedTab: String, CaseIterable, Identifiable {
    case bills = "Bills"
    case people = "People"

    var id: Self { self }
}

/// The Saved tab, laid out like the Lo-Fi wireframe.
/// The bell follows or unfollows a bill (Home → Your watchlist).
struct SavedScreen: View {
    @EnvironmentObject var feed: Feed
    @EnvironmentObject var library: Library
    @AppStorage("profile.follows.v1") private var followData = Data()
    @State private var tab = SavedTab.bills

    private var bills: [Policy] {
        let current = feed.items + Policy.federal + Policy.state + Policy.samples
        return library.items(on: .saved).map { stored in
            current.first { $0.id == stored.id } ?? stored
        }
    }

    private var people: [Official] {
        let follows = ProfileFollows.decode(followData)
        return Official.everyone.filter { follows.contains($0.id) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                LoFiTitle("Saved")
                    .padding(.top, 8)
                LoFiTabs(options: SavedTab.allCases, selection: $tab) { option in
                    option.rawValue + " ("
                        + String(option == .bills ? bills.count : people.count) + ")"
                }
                switch tab {
                case .bills: billsTab
                case .people: peopleTab
                }
            }
            .loFiScreen()
        }
        .background(LoFi.background)
        .navigationTitle("Saved")
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder private var billsTab: some View {
        if bills.isEmpty {
            LoFiNote("Tap the star on any bill to save it here.")
        }
        ForEach(bills) { item in
            billRow(item)
        }
        if !bills.isEmpty {
            Text("Tap the bell to follow or unfollow · Press and hold to remove")
                .font(.caption)
                .foregroundStyle(LoFi.muted)
        }
    }

    @ViewBuilder private var peopleTab: some View {
        if people.isEmpty {
            LoFiNote("Follow a politician from their profile to keep them here.")
        }
        ForEach(people) { official in
            NavigationLink {
                ProfileScreen(official: official)
            } label: {
                LoFiCardRow(title: official.name, subtitle: official.officeLine) {
                    PortraitView(official: official, size: 40)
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

    private func billRow(_ item: Policy) -> some View {
        let following = library.contains(item, on: .watch)
        return HStack(spacing: 12) {
            NavigationLink {
                PolicyDetail(item: item)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.headline)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LoFi.ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(LoFiMath.level(of: item) + " · " + (following ? "Following" : "Not following"))
                        .font(.caption)
                        .foregroundStyle(LoFi.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            Button {
                library.toggle(item, on: .watch)
            } label: {
                Image(systemName: following ? "bell.fill" : "bell.slash")
                    .font(.footnote)
                    .foregroundStyle(LoFi.ink)
                    .frame(width: 32, height: 32)
                    .loFiCard(fill: LoFi.placeholder, radius: 6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(following ? "Unfollow " + item.headline : "Follow " + item.headline)
        }
        .padding(12)
        .loFiCard()
        .contextMenu {
            Button("Remove from Saved", systemImage: "trash", role: .destructive) {
                library.toggle(item, on: .saved)
            }
        }
    }
}

#Preview {
    NavigationStack {
        SavedScreen()
    }
    .environmentObject(Feed())
    .environmentObject(Library())
}
