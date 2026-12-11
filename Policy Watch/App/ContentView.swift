import SwiftUI

/// Phase 22: the feed starts from the bundled Federal Register snapshot, and a first launch
/// follows a few real bills, so every tab works offline from the first second.
struct ContentView: View {
    @StateObject private var feed = Feed(bundled: Feed.bundledSnapshot())
    @StateObject private var library = Library(starters: Library.starters)

    var body: some View {
        TabView {
            NavigationStack {
                HomeScreen()
            }
            .tabItem { Label("Dashboard", systemImage: "square.grid.2x2") }
            NavigationStack {
                MoneyDirectory()
            }
            .tabItem { Label("Politicians", systemImage: "building.columns") }
            NavigationStack {
                BillsScreen()
            }
            .tabItem { Label("Bills", systemImage: "doc.text") }
            NavigationStack {
                ExploreScreen()
            }
            .tabItem { Label("Explore", systemImage: "magnifyingglass") }
            NavigationStack {
                SavedScreen()
            }
            .tabItem { Label("Saved", systemImage: "bookmark") }
        }
        .environmentObject(feed)
        .environmentObject(library)
        .tint(Palette.ink)
        .preferredColorScheme(.light)
    }
}

#Preview {
    ContentView()
}
