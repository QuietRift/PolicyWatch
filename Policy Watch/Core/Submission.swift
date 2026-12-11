import Foundation

/// Phase 22: one switch for the Swift Student Challenge build.
enum Submission {
    /// true while the app is being judged: developer screens, demo-only links and the
    /// Local / City level (fictional bills) are hidden, so every screen shows real records.
    /// Set to false after judging to bring them back.
    static let judging = true

    /// The bill levels the chips and tabs offer.
    static var billLevels: [BillLevel] {
        judging ? [.federal, .state] : BillLevel.allCases
    }
}
