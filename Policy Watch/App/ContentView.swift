import SwiftUI

/// Phase 21: Home is now Dashboard, Bills has its own tab, and Profile opens from the
/// avatar on Dashboard instead of a tab.
struct ContentView: View {
    @StateObject private var feed = Feed()
    @StateObject private var library = Library()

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
