#if canImport(FoundationModels)
import FoundationModels

/// The on-device model only CHOOSES from candidate ids and a serving count. It never outputs grams of carbs.
@available(iOS 26.0, macOS 26.0, *)
enum FoodPicker {
    static func pick(_ m: MealMatch, labels: [(String, Float)], note: String, matcher: NutritionMatcher) async throws -> [MealItem] {
        guard !m.candidates.isEmpty else { return [] }   // no table match -> UI asks user to type carbs
        let item = DynamicGenerationSchema(name: "Item", properties: [
            .init(name: "foodId", description: "Exactly one id from CANDIDATES",
                  schema: DynamicGenerationSchema(name: "FoodId", anyOf: m.candidates.map(\.id))),
            .init(name: "servings", description: "How many of that food's listed serving: 0.5, 1, 2…",
                  schema: DynamicGenerationSchema(type: Double.self, guides: [.range(0.25...6)])),
        ])
        let root = DynamicGenerationSchema(name: "Meal", properties: [
            .init(name: "items", schema: DynamicGenerationSchema(arrayOf: item, minimumElements: 1, maximumElements: 6)),
        ])
        let schema = try GenerationSchema(root: root, dependencies: [])
        let list = m.candidates.map { "\($0.id): \($0.name), serving = \($0.serving)" }.joined(separator: "\n")
        let prompt = """
        CANDIDATES (id: food, serving):
        \(list)
        PHOTO LABELS: \(labels.map { "\($0.0) \(String(format: "%.2f", $0.1))" }.joined(separator: ", "))
        NOTE: \(note.isEmpty ? "none" : note)
        """
        let session = LanguageModelSession(instructions: """
            Pick the foods on the plate from CANDIDATES and how many servings of each. \
            The NOTE from the person is the most reliable source; follow its quantities. \
            Labels can be wrong, overlapping (bread and white_bread are one food) or not food; pick each food once. \
            One serving means the serving listed. A single slice, piece or fruit is 1 unless the note says otherwise.
            """)
        let r = try await session.respond(to: prompt, schema: schema, options: GenerationOptions(temperature: 0))
        var out: [MealItem] = []
        for c in try r.content.value([GeneratedContent].self, forProperty: "items") {
            guard let f = matcher.food(try c.value(String.self, forProperty: "foodId")) else { continue }
            let s = min(max(try c.value(Double.self, forProperty: "servings"), 0.25), 6)
            if let k = out.firstIndex(where: { $0.food == f }) { out[k].servings += s } else { out.append(MealItem(food: f, servings: s)) }
        }
        return out
    }
}
#endif
