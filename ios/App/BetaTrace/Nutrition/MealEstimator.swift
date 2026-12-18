import Foundation

// Estimator pipeline (§3.9, owner F). Foundation only, so LogicCheck can compile it.
// Every gram comes from foods.json; the model (FoodPicker) may only choose ids + serving counts.

extension NutritionMatcher {
    /// Bundle.main foods.json; LogicCheck loads by path with NutritionMatcher.load(_:) and passes `matcher:` explicitly.
    static let shared: NutritionMatcher = Bundle.main.url(forResource: "foods", withExtension: "json")
        .flatMap { try? NutritionMatcher.load($0) } ?? NutritionMatcher(foods: [])
}

extension MealItem {
    /// nil if the food id no longer exists (caller keeps the stored FoodPortion and shows "Unknown food").
    init?(_ p: FoodPortion, matcher: NutritionMatcher = .shared) {
        guard let f = matcher.food(p.foodId) else { return nil }
        self.init(food: f, servings: p.servings)
    }
    var portion: FoodPortion { .init(foodId: food.id, servings: servings) }

    static let servingRange = 0.25...12.0
    /// Breakdown stepper: ±0.5 with a 0.25 floor, so 0.25 → 0.5 → 1 and 1 → 0.5 → 0.25.
    static func stepUp(_ s: Double) -> Double { min(servingRange.upperBound, s < 0.5 ? 0.5 : s + 0.5) }
    static func stepDown(_ s: Double) -> Double { max(servingRange.lowerBound, s - 0.5) }
}

extension Array where Element == MealItem {
    /// Same food twice → one row with summed servings (MealItem.id is food.id; ForEach needs unique ids).
    func merged() -> [MealItem] {
        reduce(into: []) { out, i in
            if let k = out.firstIndex(where: { $0.id == i.id }) {
                out[k].servings += i.servings
                out[k].assumedPortion = out[k].assumedPortion || i.assumedPortion
            } else { out.append(i) }
        }
    }
}

struct MealEstimate: Equatable, Sendable {
    var items: [MealItem]
    var totals: MealTotals { MealTotals(items) }
    var lowConfidence: Bool              // match.lowConfidence || any item.assumedPortion || model fell back with >1 candidate
    var unmatched: [String]
    var usedModel: Bool
    var suggestedName: String            // "White bread" / "White bread, Peanut butter" (≤120)
}

enum MealEstimator {
    /// Text only, synchronous, no model: "2 slices toast with pb". nil when nothing matched.
    static func fromText(_ text: String, matcher: NutritionMatcher = .shared) -> MealEstimate? {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let m = matcher.parse(text)
        return make(m, items: m.items)
    }

    /// Photo (+ typed name as note, primary signal): Vision labels → matcher.match → FoodPicker.pick when modelAvailable
    /// (else the deterministic items). nil = "Couldn't recognise food". Throws on Vision failure or cancellation.
    /// Callers pass modelAvailable = coach.isReady(store.aiProfile).
    static func fromPhoto(_ jpeg: Data, note: String, modelAvailable: Bool, matcher: NutritionMatcher = .shared) async throws -> MealEstimate? {
        let labels = try await AICore.foodLabels(jpeg)
        try Task.checkCancellation()
        let m = matcher.match(labels: labels, note: note)
        guard modelAvailable, !m.candidates.isEmpty else { return make(m, items: m.items) }
        do {
            let picked = try await FoodPicker.pick(m, labels: labels, note: note, matcher: matcher)
            try Task.checkCancellation()
            if !picked.isEmpty { return make(m, items: picked, usedModel: true) }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()   // ponytail: any model error falls back to the table result; the cause isn't shown
        }
        return make(m, items: m.items, modelFellBack: true)
    }

    /// Pure assembly, shared by both paths (LogicCheck tests this directly).
    static func make(_ m: MealMatch, items: [MealItem], usedModel: Bool = false, modelFellBack: Bool = false) -> MealEstimate? {
        let items = items.merged()
        guard !items.isEmpty else { return nil }
        return MealEstimate(
            items: items,
            lowConfidence: m.lowConfidence || items.contains { $0.assumedPortion } || (modelFellBack && m.candidates.count > 1),
            unmatched: m.unmatched,
            usedModel: usedModel,
            suggestedName: String(items.map(\.food.name).joined(separator: ", ").prefix(120)))
    }
}
