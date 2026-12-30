import Foundation

nonisolated enum PlayStyle: String, CaseIterable, Identifiable, Sendable {
    case casual = "Casual"
    case competitive = "Competitive"
    case both = "Both"

    var id: String { rawValue }
}

/// Used by the Create lobby form and by player preferences.
nonisolated enum PlayRegion {
    static let all = ["Middle East", "Europe", "Asia Pacific", "Africa", "North America", "South America"]
}
