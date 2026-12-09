import Foundation

/// One vote file made on your Mac by Tools/roll_calls.py.
struct VoteFile: Codable {
    let source: String
    let congress: Int
    let captured: String
    let house: ChamberVotes
    let senate: ChamberVotes

    var isValid: Bool {
        house.isValid && senate.isValid && !(house.votes.isEmpty && senate.votes.isEmpty)
    }
}

/// Every roll call in one chamber, oldest first, and one letter per vote for each member.
struct ChamberVotes: Codable {
    let votes: [VoteItem]
    let positions: [String: String]

    /// Vote IDs are unique, and every member's letters line up with the vote list.
    var isValid: Bool {
        Set(votes.map(\.id)).count == votes.count
            && positions.values.allSatisfy { $0.count == votes.count }
    }
}

/// One roll call, exactly as the vote tool wrote it.
struct VoteItem: Codable, Hashable {
    let id: String
    let day: String
    let bill: String
    let title: String
    let question: String
    let result: String
    let source: String
}

enum VoteRules {
    /// Only links to the House Clerk and the Senate are used.
    static let hosts: Set<String> = ["clerk.house.gov", "www.senate.gov"]

    /// Y yes, N no, P present, X did not vote. "-" means not a member then.
    static func choice(_ letter: Character) -> VoteChoice? {
        switch letter {
        case "Y": .yes
        case "N": .no
        case "P": .abstained
        case "X": .absent
        default: nil
        }
    }

    /// One member's votes, newest first. Votes taken before they joined are left out.
    static func record(_ id: String, in chamber: ChamberVotes) -> [RollCallVote] {
        guard let letters = chamber.positions[id] else { return [] }
        let votes = zip(chamber.votes, letters).compactMap { item, letter -> RollCallVote? in
            guard let picked = choice(letter) else { return nil }
            return RollCallVote(id: item.id, day: item.day, bill: item.bill, title: item.title,
                                question: item.question, choice: picked, result: item.result,
                                topic: nil,
                                source: RosterRules.official(item.source, hosts: hosts))
        }
        return Array(votes.reversed())
    }
}

/// Where the app gets real roll-call votes. Today: vote files bundled with the app.
struct VoteBook {
    let file: VoteFile

    enum LoadError: Error {
        case missing
        case invalid
    }

    /// Loaded the first time a profile opens. nil when no valid vote file is in the app.
    static let current: VoteBook? = try? bundled()

    /// Every votes-*.json in the bundle. The newest Congress wins, then the newest capture.
    static func bundled(in bundle: Bundle = .main) throws -> VoteBook {
        let files = (bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("votes-") }
        guard !files.isEmpty else { throw LoadError.missing }
        let books = files.compactMap { url in
            (try? Data(contentsOf: url)).flatMap { try? decode($0) }
        }
        guard let best = books.max(by: { left, right in
            (left.file.congress, left.file.captured) < (right.file.congress, right.file.captured)
        }) else { throw LoadError.invalid }
        return best
    }

    static func decode(_ data: Data) throws -> VoteBook {
        let file = try JSONDecoder().decode(VoteFile.self, from: data)
        guard file.isValid else { throw LoadError.invalid }
        return VoteBook(file: file)
    }

    func votes(for official: Official) -> [RollCallVote] {
        switch official.chamber {
        case .house: VoteRules.record(official.id, in: file.house)
        case .senate: VoteRules.record(official.id, in: file.senate)
        case .president, .cabinet, .stateSenate, .stateHouse: []
        }
    }

    /// The newest vote in the file, as "December 4, 2026".
    var throughText: String? {
        let days = (file.house.votes + file.senate.votes).map(\.day)
        return RosterRules.longDate(days.max())
    }
}

extension Official {
    /// A copy with this member's real roll-call votes. Fixtures, the President and
    /// the Cabinet come back unchanged.
    func withRecordedVotes(_ book: VoteBook? = VoteBook.current) -> Official {
        guard fromRoster, chamber.castsRollCallVotes, votes.isEmpty, let book else { return self }
        var copy = self
        copy.votes = book.votes(for: self)
        return copy
    }
}
