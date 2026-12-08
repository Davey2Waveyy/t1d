import Foundation

// Deterministic meal -> macros. Numbers come ONLY from foods.json; the model (FoodPicker) may only pick ids + serving counts.

struct Food: Codable, Hashable, Identifiable, Sendable {
    let id, name, category, serving: String
    let grams, kcal, carbs, fiber, protein, fat: Double
    let aliases, vision: [String]
}

struct MealItem: Hashable, Identifiable, Sendable {
    let food: Food
    var servings: Double            // UI stepper: ±0.5, min 0.25
    var assumedPortion = false      // unit couldn't be converted; highlight for review
    var id: String { food.id }
    var carbs: Double { food.carbs * servings }
    var portionText: String { "\(Self.fmt(servings)) × \(food.serving)" }
    static func fmt(_ x: Double) -> String { String(format: "%g", (x * 100).rounded() / 100) }
}

struct MealTotals: Equatable, Sendable {
    var carbs = 0.0, fiber = 0.0, protein = 0.0, fat = 0.0, kcal = 0.0
    var netCarbs: Double { carbs - fiber }
    init(_ items: [MealItem]) {
        for i in items {
            carbs += i.food.carbs * i.servings; fiber += i.food.fiber * i.servings
            protein += i.food.protein * i.servings; fat += i.food.fat * i.servings; kcal += i.food.kcal * i.servings
        }
    }
}

struct MealMatch: Sendable {
    var items: [MealItem]
    var candidates: [Food]          // what the model may choose from (and quick-add chips)
    var unmatched: [String]         // words we couldn't place; UI: "Couldn't find 'x' — type carbs?"
    var lowConfidence: Bool { items.isEmpty || !unmatched.isEmpty }
}

final class NutritionMatcher: Sendable {
    let foods: [Food]
    private let byId: [String: Food]
    private let aliasIndex: [String: [Int]]   // normalized phrase -> food indices, table order
    private let visionIndex: [String: [Int]]
    private let maxPhrase: Int

    init(foods: [Food]) {
        self.foods = foods
        byId = Dictionary(uniqueKeysWithValues: foods.map { ($0.id, $0) })
        var a: [String: [Int]] = [:], v: [String: [Int]] = [:]
        for (i, f) in foods.enumerated() {
            for phrase in Set(([f.name, f.id.replacingOccurrences(of: "_", with: " ")] + f.aliases).map { Self.tokens($0).joined(separator: " ") }) where !phrase.isEmpty {
                a[phrase, default: []].append(i)
            }
            for l in f.vision { v[l, default: []].append(i) }
        }
        aliasIndex = a; visionIndex = v
        maxPhrase = a.keys.map { $0.split(separator: " ").count }.max() ?? 1
    }

    static func load(_ url: URL) throws -> NutritionMatcher {
        struct File: Decodable { let foods: [Food] }
        return NutritionMatcher(foods: try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).foods)
    }

    func food(_ id: String) -> Food? { byId[id] }

    // MARK: Photo path

    /// Labels too broad to add a 2nd item when a more specific item of the same category is already chosen.
    private static let generic: Set<String> = ["bread", "cake", "cake_regular", "candy", "candy_other", "fruit", "citrus_fruit", "berry",
        "melon", "beef", "poultry", "fish", "seafood", "shellfish", "shellfish_prepared", "pasta", "vegetable", "nut", "soup", "cereal",
        "wine", "cheese", "cookie", "chocolate", "salad", "juice", "sandwich", "pastry", "pizza", "frozen_dessert", "condiment"]

    /// Vision labels (+ optional note) -> default items (1 serving each) and the candidate list for the model.
    /// A typed note wins over the photo for items/portions; photo labels still widen the candidate list.
    func match(labels: [(String, Float)], note: String = "", minConfidence: Float = 0.3) -> MealMatch {
        var cands: [Food] = [], items: [MealItem] = []
        for (label, conf) in labels.sorted(by: { $0.1 > $1.1 }) {
            guard let idx = visionIndex[label] else { continue }
            for i in idx where !cands.contains(foods[i]) { cands.append(foods[i]) }
            let f = foods[idx[0]]
            guard conf >= minConfidence, !items.contains(where: { $0.food == f }) else { continue }
            if Self.generic.contains(label), !items.isEmpty { continue }   // broad label only when nothing specific matched
            items.append(MealItem(food: f, servings: 1))
        }
        let typed = parse(note)
        for f in typed.items.map(\.food) where !cands.contains(f) { cands.insert(f, at: 0) }
        if !typed.items.isEmpty { items = typed.items }
        return MealMatch(items: items, candidates: Array(cands.prefix(15)), unmatched: typed.unmatched)
    }

    // MARK: Typed path  ("2 slices toast with pb", "half a banana", "100g rice")

    private enum Unit { case count(Double), volume(Double), mass(Double), serving }   // volume in tbsp, mass in g
    private static let units: [String: Unit] = {
        var u: [String: Unit] = [:]
        for w in ["slice", "piece", "pc", "each", "whole", "item", "ball", "link", "strip", "stick", "can", "bottle", "bar", "pack",
                  "packet", "box", "bowl", "plate", "order", "patty", "fillet", "skewer", "scoop", "handful", "container", "tube",
                  "pouch", "sheet", "square", "spear", "stalk", "ear", "cone", "grande", "venti", "tall", "finger", "drink"]
            { u[stem(w)] = .count(1) }
        u["glass"] = .volume(16); u["mug"] = .volume(16)
        u["cup"] = .volume(16); u["tbsp"] = .volume(1); u["tablespoon"] = .volume(1); u["tb"] = .volume(1)
        u["tsp"] = .volume(1.0 / 3); u["teaspoon"] = .volume(1.0 / 3); u["ml"] = .volume(1 / 14.787); u["l"] = .volume(1000 / 14.787)
        u["g"] = .mass(1); u["gram"] = .mass(1); u["gr"] = .mass(1); u["oz"] = .mass(28.35); u["ounce"] = .mass(28.35)
        u["serving"] = .serving; u["portion"] = .serving; u["helping"] = .serving
        return u
    }()
    private static let numberWords: [String: Double] = ["a": 1, "an": 1, "one": 1, "half": 0.5, "quarter": 0.25, "two": 2, "couple": 2,
        "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "twelve": 12, "dozen": 12, "few": 3]
    private static let filler: Set<String> = ["of", "with", "and", "some", "the", "plus", "on", "in", "side", "my", "had", "ate", "for",
        "small", "medium", "large", "big", "regular", "x", "about", "around", "like", "just", "little", "bit", "w", "lunch", "dinner",
        "breakfast", "snack", "extra", "more", "then", "also", "to", "at", "from", "it", "i", "a", "an"]

    func parse(_ text: String) -> MealMatch {
        let t = Self.tokens(text)
        var items: [MealItem] = [], unmatched: [String] = []
        var qty: Double? = nil, unit: Unit? = nil
        var i = 0
        while i < t.count {
            if let f = matchPhrase(t, at: i) {
                let (s, assumed) = servings(qty: qty ?? 1, unit: unit, food: foods[f.index])
                if let k = items.firstIndex(where: { $0.food == foods[f.index] }) { items[k].servings += s }
                else { items.append(MealItem(food: foods[f.index], servings: s, assumedPortion: assumed)) }
                qty = nil; unit = nil; i += f.length; continue
            }
            let w = t[i]
            if let n = Self.number(w) { if qty == nil || (w != "a" && w != "an") { qty = n } }  // "half a banana" stays 0.5
            else if let u = Self.units[w] { unit = u }
            else if !Self.filler.contains(w) { unmatched.append(w) }
            i += 1
        }
        return MealMatch(items: items, candidates: items.map(\.food), unmatched: unmatched)
    }

    private func matchPhrase(_ t: [String], at i: Int) -> (index: Int, length: Int)? {
        for len in stride(from: min(maxPhrase, t.count - i), through: 1, by: -1) {
            if let idx = aliasIndex[t[i..<i + len].joined(separator: " ")] { return (idx[0], len) }
        }
        // ponytail: typo tolerance only for single words (edit distance 1, or 2 for 8+ letters); linear scan of ~1.5k keys is fine.
        let w = t[i]
        guard w.count >= 5, Self.number(w) == nil, Self.units[w] == nil, !Self.filler.contains(w) else { return nil }
        let maxD = w.count >= 8 ? 2 : 1
        let hit = aliasIndex.filter { !$0.key.contains(" ") && abs($0.key.count - w.count) <= maxD }
            .map { ($0.value[0], Self.lev($0.key, w)) }.filter { $0.1 <= maxD }.min { ($0.1, $0.0) < ($1.1, $1.0) }
        return hit.map { ($0.0, 1) }
    }

    private func servings(qty: Double, unit: Unit?, food: Food) -> (Double, assumed: Bool) {
        let (sq, su) = Self.servingSpec(food)
        switch (unit, su) {
        case (nil, .count), (.count?, .count): return (qty / sq, false)
        case (.volume(let a)?, .volume(let b)): return (qty * a / (sq * b), false)
        case (.mass(let a)?, _): return (qty * a / food.grams, false)
        case (.volume(let a)?, _):   // ml -> g at ~1 g/ml; only trustworthy for liquids
            return (qty * a * 14.787 / food.grams, !["drink", "alcohol", "dairy", "soup"].contains(food.category))
        case (.serving?, _): return (qty, false)
        case (nil, _): return (qty, qty > 3)   // "10 almonds" vs "1 oz" serving: can't tell, flag it
        default: return (qty, true)            // e.g. "1 bowl" of a cup-based food
        }
    }

    /// "2 tbsp (30 g)" -> (2, volume 1); "1 cup cooked (158 g)" -> (1, volume 16); "3 oz (85 g)" -> (85, mass); "1 slice" -> (1, count)
    private static func servingSpec(_ f: Food) -> (Double, Unit) {
        let t = tokens(f.serving)
        guard let q = t.first.flatMap(number) else { return (1, .count(1)) }
        switch t.dropFirst().first.flatMap({ units[$0] }) {
        case .volume(let v)?: return (q, .volume(v))
        case .mass?: return (f.grams, .mass(1))
        default: return (q, .count(1))
        }
    }

    // MARK: Search (add-item sheet). history: food id -> times logged.

    func search(_ query: String, history: [String: Int] = [:], limit: Int = 12) -> [Food] {
        let q = Self.tokens(query).joined(separator: " ")
        guard !q.isEmpty else {
            return history.sorted { $0.value > $1.value }.compactMap { byId[$0.key] }.prefix(limit).map { $0 }
        }
        var score: [Int: Double] = [:]
        var exact = false
        for (phrase, idx) in aliasIndex {
            let s: Double = phrase == q ? 100 : phrase.hasPrefix(q) ? 60 : (q.count >= 3 && phrase.contains(q)) ? 30
                : (q.count >= 4 && Self.lev(phrase, q) <= 1) ? 20 : 0
            guard s > 0 else { continue }
            exact = exact || s == 100
            for (rank, i) in idx.enumerated() { score[i] = max(score[i] ?? 0, s - Double(rank)) }
        }
        // Rank by what the user sees: "ban"/"banana" offered Muffin (alias "banana muffin") above Banana.
        // Name prefix 70 > alias prefix 60 > alias-only prefix whose name lacks the query 45 > substring 30 > typo 20;
        // after an exact hit, alias-only foods are dropped. Ties: shorter name first.
        let name = { (i: Int) in Self.tokens(self.foods[i].name).joined(separator: " ") }
        for (i, s) in score where s < 90 {
            let n = name(i)
            if n.hasPrefix(q) { score[i] = max(s, 70) }
            else if s >= 55, !n.contains(q) { score[i] = s - 15 }
        }
        if exact { score = score.filter { $0.value >= 90 || name($0.key).contains(q) } }
        return score.map { (i: $0.key, s: $0.value + Double(min(history[foods[$0.key].id] ?? 0, 20)) * 2, len: foods[$0.key].name.count) }
            .sorted { ($0.s, -$0.len, -$0.i) > ($1.s, -$1.len, -$1.i) }.prefix(limit).map { foods[$0.i] }
    }

    // MARK: Text utils

    static func tokens(_ s: String) -> [String] {
        var x = s.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .replacingOccurrences(of: "½", with: " 1/2 ").replacingOccurrences(of: "¼", with: " 1/4 ")
            .replacingOccurrences(of: "&", with: " and ").replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")
        x = x.replacingOccurrences(of: #"(\d)([a-z])"#, with: "$1 $2", options: .regularExpression)   // 100g -> 100 g
        x = x.replacingOccurrences(of: #"[^a-z0-9./ ]"#, with: " ", options: .regularExpression)
        return x.split(separator: " ").map { stem(String($0).trimmingCharacters(in: CharacterSet(charactersIn: "."))) }.filter { !$0.isEmpty }
    }

    /// Crude singular form; applied identically to table and input so it only needs to be consistent.
    static func stem(_ w: String) -> String {
        guard w.count > 3, w.first?.isLetter == true else { return w }
        if w.hasSuffix("ies") { return String(w.dropLast(3)) + "y" }
        if w.hasSuffix("oes") || w.hasSuffix("ches") || w.hasSuffix("shes") || w.hasSuffix("xes") { return String(w.dropLast(2)) }
        if w.hasSuffix("s"), !w.hasSuffix("ss"), !w.hasSuffix("us"), !w.hasSuffix("is") { return String(w.dropLast()) }
        return w
    }

    static func number(_ w: String) -> Double? {
        if let n = numberWords[w] { return n }
        let p = w.split(separator: "/")
        if p.count == 2, let a = Double(p[0]), let b = Double(p[1]), b != 0 { return a / b }
        return Double(w).flatMap { $0 > 0 && $0 < 2000 ? $0 : nil }
    }

    static func lev(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty || b.isEmpty { return max(a.count, b.count) }
        var prev = Array(0...b.count)
        for i in 1...a.count {
            var cur = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count { cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)) }
            prev = cur
        }
        return prev[b.count]
    }
}
