import Foundation

// STUB (hour-1, §3.9). Owner F: real pipeline. Foundation only, so LogicCheck can compile it.
extension NutritionMatcher {
    /// Bundle.main foods.json; LogicCheck loads by path with NutritionMatcher.load(_:).
    static let shared: NutritionMatcher = Bundle.main.url(forResource: "foods", withExtension: "json")
        .flatMap { try? NutritionMatcher.load($0) } ?? NutritionMatcher(foods: [])
}

extension MealItem {
    /// nil if the food id no longer exists.
    init?(_ p: FoodPortion, matcher: NutritionMatcher = .shared) {
        guard let f = matcher.food(p.foodId) else { return nil }
        self.init(food: f, servings: p.servings)
    }
    var portion: FoodPortion { .init(foodId: food.id, servings: servings) }
}

extension Array where Element == MealItem {
    /// Same food twice → one row with summed servings.
    func merged() -> [MealItem] {
        reduce(into: []) { out, i in
            if let k = out.firstIndex(where: { $0.id == i.id }) { out[k].servings += i.servings } else { out.append(i) }
        }
    }
}

struct MealEstimate: Equatable, Sendable {
    var items: [MealItem]
    var totals: MealTotals { MealTotals(items) }
    var lowConfidence: Bool
    var unmatched: [String]
    var usedModel: Bool
    var suggestedName: String
}

enum MealEstimator {
    /// Text only, synchronous, no model. nil when nothing matched.
    static func fromText(_ text: String) -> MealEstimate? { nil }
    /// Photo (+ typed name as note). nil = "Couldn't recognise food".
    static func fromPhoto(_ jpeg: Data, note: String, modelAvailable: Bool) async throws -> MealEstimate? { nil }
}
