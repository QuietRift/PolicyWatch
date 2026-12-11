import Foundation
import Combine

enum Shelf: String {
    case watch, saved, explore

    var title: String {
        switch self {
        case .watch: "Watch"
        case .saved: "Saved"
        case .explore: "Explore"
        }
    }
}

@MainActor
final class Library: ObservableObject {
    @Published private(set) var shelves: [String: [Policy]] = [:]
    private let defaults: UserDefaults
    private let key = "policyWatch.library.v2"
    private let startedKey = "policyWatch.library.started.v1"

    /// Phase 22: on the very first launch, follow `starters` so Your watchlist isn't empty.
    /// After that the person's own choices win, even if they unfollow every starter.
    init(defaults: UserDefaults = .standard, starters: [Policy] = []) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key),
           let stored = try? JSONDecoder().decode([String: [Policy]].self, from: data) {
            shelves = stored
        } else if !starters.isEmpty, !defaults.bool(forKey: startedKey) {
            shelves[Shelf.watch.rawValue] = starters
            save()
        }
        defaults.set(true, forKey: startedKey)
    }

    /// The first two real federal bills and the first real state bill, in the order the Bills tab lists them.
    static var starters: [Policy] {
        Array(Policy.federal.prefix(2)) + Array(Policy.state.prefix(1))
    }

    func items(on shelf: Shelf) -> [Policy] {
        shelves[shelf.rawValue, default: []]
    }

    func contains(_ item: Policy, on shelf: Shelf) -> Bool {
        items(on: shelf).contains { $0.id == item.id }
    }

    func toggle(_ item: Policy, on shelf: Shelf) {
        guard shelf != .explore else { return }
        var rows = items(on: shelf)
        if contains(item, on: shelf) {
            rows.removeAll { $0.id == item.id }
        } else {
            rows.append(item)
        }
        shelves[shelf.rawValue] = rows
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(shelves) {
            defaults.set(data, forKey: key)
        }
    }
}
