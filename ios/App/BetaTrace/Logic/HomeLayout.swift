import Foundation

/// Cards the user can put on Home, in the order chosen under Edit Home. Persisted as "a,b,c" (@AppStorage "homeCards").
/// The Dexcom problem line isn't a card: it always shows when there's a problem.
enum HomeCard: String, CaseIterable, Identifiable, Sendable {
    case glucose, insights, logAgain, today, timeInRange, lastMeal, recentInsulin, recent
    var id: Self { self }

    /// The layout before Home was editable; a fresh install (no saved key) gets this.
    static let defaults: [HomeCard] = [.glucose, .logAgain, .insights, .today, .recent]
    static let defaultsRaw = encode(defaults)

    /// Unknown names (a card dropped in a later version) and repeats are skipped.
    static func decode(_ raw: String) -> [HomeCard] {
        var seen = Set<HomeCard>()
        return raw.split(separator: ",").compactMap { HomeCard(rawValue: String($0)) }.filter { seen.insert($0).inserted }
    }

    static func encode(_ cards: [HomeCard]) -> String { cards.map(\.rawValue).joined(separator: ",") }
}
