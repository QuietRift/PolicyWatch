import SwiftUI

@main struct PolicyWatchApp: App {
    init() {
        // Portraits load from Congress.gov. A larger cache keeps them after the first view.
        URLCache.shared = URLCache(memoryCapacity: 20_000_000, diskCapacity: 150_000_000)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

#Preview {
    ContentView()
}
