import Foundation

// Owner F. Uses the global check(_:_:) from main.swift; no top-level statements here.
// Port of the prototype's 21 assertions plus the §5.1 extras. argv[1] = foods.json path.
func runNutritionChecks() {
    let path = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "ios/App/BetaTrace/Nutrition/foods.json"
    guard let m = try? NutritionMatcher.load(URL(fileURLWithPath: path)) else { check(false, "nutrition: load \(path)"); return }
    func ids(_ r: MealMatch) -> [String: Double] { Dictionary(uniqueKeysWithValues: r.items.map { ($0.id, $0.servings) }) }
    func carbs(_ r: MealMatch) -> Double { MealTotals(r.items).carbs }
    func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.01 }

    // 1. Regression: a photo of one slice of white bread was 120 g; must be ~14 g.
    var r = m.match(labels: [("food", 0.9), ("bread", 0.82), ("white_bread", 0.61), ("baked_goods", 0.5), ("table", 0.4)])
    check(ids(r) == ["white_bread": 1], "photo bread: one item, white bread ×1: \(ids(r))")
    check((13...15).contains(carbs(r)), "photo bread: 13–15 g (was 120): \(carbs(r))")

    // 2. Typed toast + PB
    r = m.parse("2 slices toast with peanut butter")
    check(ids(r) == ["white_bread": 2, "peanut_butter": 1], "toast+pb items: \(ids(r))")
    check(near(carbs(r), 31.2), "toast+pb 31.2 g: \(carbs(r))")

    // 3. Banana
    r = m.match(labels: [("banana", 0.95), ("fruit", 0.8)])
    check(ids(r) == ["banana": 1] && carbs(r) == 27, "photo banana 27 g")
    check(carbs(m.parse("banana")) == 27, "typed banana 27 g")

    // 4. Typed scenarios
    check(ids(m.parse("2 eggs and toast")) == ["egg": 2, "white_bread": 1], "eggs + toast")
    check(carbs(m.parse("half a banana")) == 13.5, "half a banana 13.5 g")
    check(ids(m.parse("1 cup rice and 2 tbsp hummus")) == ["white_rice": 1, "hummus": 1], "rice + hummus")
    check(near(carbs(m.parse("1/2 cup rice")), 22.25), "1/2 cup rice 22.25 g")
    check(near(carbs(m.parse("100g white rice")), 44.5 * 100 / 158), "100 g rice via serving weight")
    r = m.parse("2 slices of pepperoni pizza and a can of coke")
    check(ids(r) == ["pepperoni_pizza": 2, "cola": 1], "pizza ×2 + cola: \(ids(r))")
    check(abs(carbs(r) - 110) < 1.5, "pizza + coke ≈ 110 g: \(carbs(r))")
    check(ids(m.parse("bananna")) == ["banana": 1], "typo tolerated")
    check(ids(m.parse("6 nuggets, medium fries, diet coke")) == ["chicken_nuggets": 1, "fries": 1, "diet_soda": 1], "nuggets/fries/diet coke")
    check(ids(m.parse("double double and 3 timbits")) == ["double_double": 1, "timbit": 3], "Canadian staples")
    check(m.parse("grandma's special casserole thing").lowConfidence, "unknown words → low confidence")
    r = m.parse("zzzz")
    check(r.items.isEmpty && r.lowConfidence, "no match → low confidence")

    // 5. Burger + fries photo: broad "sandwich" not added
    check(ids(m.match(labels: [("hamburger", 0.88), ("fries", 0.71), ("food", 0.95), ("sandwich", 0.4)])) == ["hamburger": 1, "fries": 1], "burger + fries")

    // 6. Note overrides photo
    check(ids(m.match(labels: [("bread", 0.8)], note: "2 slices toast with pb")) == ["white_bread": 2, "peanut_butter": 1], "note wins")

    // 7. Search
    check(m.search("pb").first?.id == "peanut_butter", "search pb")
    check(m.search("piz").first?.category == "pizza", "search piz prefix")
    check(m.search("", history: ["latte": 9, "bagel": 4]).map(\.id) == ["latte", "bagel"], "empty search = recent foods by count")
    check(m.search("dex4").first?.id == "glucose_tab", "search glucose tabs")
    let bananaHits = m.search("banana").map(\.id)
    check(bananaHits.first == "banana" && !bananaHits.contains("blueberry_muffin"), "search banana: no muffin: \(bananaHits)")
    check(m.search("ban").first?.id == "banana", "search ban: Banana first: \(m.search("ban").map(\.id))")
    check(m.search("banana muff").map(\.id).contains("blueberry_muffin"), "search banana muff still finds muffin")

    // 8. Table anchors (USDA-typical)
    func food(_ id: String) -> Food { m.food(id)! }
    check(food("white_bread").carbs == 14 && food("banana").carbs == 27 && food("white_rice").carbs == 44.5, "anchors bread/banana/rice")
    check(food("apple").carbs == 25.1 && food("cola").carbs == 39, "anchors apple/cola")
    check((35.5...35.7).contains(food("cheese_pizza").carbs) && (35.5...35.7).contains(food("pepperoni_pizza").carbs), "anchor pizza slice")
    check(food("glucose_tab").carbs == 4, "glucose tablet 4 g")

    // MealEstimator
    check(MealEstimator.fromText("", matcher: m) == nil && MealEstimator.fromText("   ", matcher: m) == nil, "fromText empty → nil")
    check(MealEstimator.fromText("zzzz", matcher: m) == nil, "fromText no match → nil")
    if let e = MealEstimator.fromText("2 slices toast with peanut butter", matcher: m) {
        check(near(e.totals.carbs, 31.2) && !e.usedModel && !e.lowConfidence, "fromText toast+pb")
        check(e.suggestedName == "White bread, Peanut butter", "suggestedName: \(e.suggestedName)")
    } else { check(false, "fromText toast+pb nil") }
    check(MealEstimator.fromText("toast and grandma's thing", matcher: m)?.lowConfidence == true, "fromText unmatched → lowConfidence")
    let photo = m.match(labels: [("bread", 0.82), ("white_bread", 0.61)])
    check(MealEstimator.make(photo, items: photo.items)?.lowConfidence == false, "deterministic photo estimate is confident")
    let burger = m.match(labels: [("hamburger", 0.88), ("fries", 0.71)])
    check(burger.candidates.count > 1 && MealEstimator.make(burger, items: burger.items, modelFellBack: true)?.lowConfidence == true, "model fallback with >1 candidate → lowConfidence")
    check(MealEstimator.make(m.match(labels: [("food", 0.9)]), items: []) == nil, "no items → nil (Couldn't recognise food)")

    // MealItem ⇄ FoodPortion, merged(), stepper
    let bread = MealItem(food: food("white_bread"), servings: 1.5)
    check(MealItem(bread.portion, matcher: m) == bread, "FoodPortion round-trip")
    check(MealItem(FoodPortion(foodId: "no_such_food", servings: 1), matcher: m) == nil, "unknown food id → nil")
    let one = MealItem(food: food("white_bread"), servings: 1)
    let mg = [one, one].merged()
    check(mg.count == 1 && mg[0].servings == 2 && MealTotals(mg).carbs == 28, "merged → ×2 = 28 g")
    check(MealItem.stepUp(0.25) == 0.5 && MealItem.stepUp(1) == 1.5 && MealItem.stepUp(12) == 12, "stepUp")
    check(MealItem.stepDown(1) == 0.5 && MealItem.stepDown(0.5) == 0.25 && MealItem.stepDown(0.25) == 0.25, "stepDown")
}
