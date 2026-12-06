#if DEBUG
import Foundation

/// DEBUG-only fixtures for #Preview and the -BTFixtures launch argument (D8). Never shipped, never persisted.
enum PreviewData {
    struct Fixtures { var meals: [Meal]; var doses: [InsulinDose]; var readings: [GlucoseReading]; var favourites: [FavouriteMeal]; var dexcom: DexcomConnection?; var settings: Settings }

    static func make(now: Date = .now, calendar: Calendar = .current) -> Fixtures {
        let day = calendar.startOfDay(for: now)
        func at(_ daysAgo: Int, _ h: Int, _ m: Int) -> Date { calendar.date(byAdding: .minute, value: h * 60 + m, to: calendar.date(byAdding: .day, value: -daysAgo, to: day)!)! }
        let toast = [FoodPortion(foodId: "white_bread", servings: 2), FoodPortion(foodId: "peanut_butter", servings: 1)]

        var meals: [Meal] = []
        for d in 0..<7 {
            meals.append(Meal(foodName: "Toast with peanut butter", carbs: 31, protein: 11, fat: 17, mealType: .breakfast, items: toast, loggedAt: at(d, 7, 40)))
            meals.append(Meal(foodName: d % 2 == 0 ? "Chicken pad thai" : "Turkey sandwich", carbs: d % 2 == 0 ? 68 : 42, mealType: .lunch, loggedAt: at(d, 12, 30)))
            meals.append(Meal(foodName: d % 3 == 0 ? "Salmon, rice and greens" : "Spaghetti bolognese", carbs: d % 3 == 0 ? 52 : 74,
                              mealType: .dinner, notes: d == 1 ? "Walked 20 min after" : "", loggedAt: at(d, 18, 45)))
        }
        meals = meals.filter { $0.loggedAt <= now }.sorted { $0.loggedAt > $1.loggedAt }

        var doses: [InsulinDose] = []
        for d in 0..<7 {
            doses.append(InsulinDose(units: 3.5, type: .bolus, brand: "Humalog", loggedAt: at(d, 7, 35)))
            doses.append(InsulinDose(units: 6, type: .bolus, brand: "Humalog", loggedAt: at(d, 12, 25)))
            doses.append(InsulinDose(units: 7, type: .bolus, brand: "Humalog", loggedAt: at(d, 18, 40)))
            doses.append(InsulinDose(units: 18, type: .basal, brand: "Tresiba", loggedAt: at(d, 22, 0)))
        }
        doses = doses.filter { $0.loggedAt <= now }.sorted { $0.loggedAt > $1.loggedAt }

        // 30 days of 5-min Dexcom-style readings: daily rhythm + meal bumps, deterministic.
        var readings: [GlucoseReading] = []
        let last = now.addingTimeInterval(-3 * 60)
        let trends = ["Flat", "FortyFiveUp", "Flat", "FortyFiveDown"]
        for i in 0..<(30 * 288) {
            let t = last.addingTimeInterval(-Double(i) * 300)
            let h = Double(calendar.component(.hour, from: t)) + Double(calendar.component(.minute, from: t)) / 60
            let bump = [8.0, 13.0, 19.5].map { m in 70 * exp(-pow((h - m) / 1.1, 2)) }.reduce(0, +)
            let mg = 110 + 18 * sin(Double(i) / 37) + bump + Double((i * 7919) % 13) - 6
            let ms = Int(t.timeIntervalSince1970 * 1000)
            readings.append(GlucoseReading(id: "dexcom-\(ms)", mgdl: mg.rounded(), recordedAt: t, source: .dexcom, trend: trends[(i / 6) % 4]))
        }
        readings.append(GlucoseReading(mgdl: 104, recordedAt: at(1, 21, 10), notes: "Fingerstick check"))
        readings.sort { $0.recordedAt > $1.recordedAt }

        let favourites = [FavouriteMeal(foodName: "Toast with peanut butter", carbs: 31, mealType: .breakfast, items: toast, protein: 11, fat: 17)]
        let dexcom = DexcomConnection(accountName: "preview@example.com", region: "ous", remember: true,
                                      connectedAt: now.addingTimeInterval(-30 * 86400), lastSyncAt: last)
        return Fixtures(meals: meals, doses: doses, readings: readings, favourites: favourites, dexcom: dexcom, settings: Settings(unit: .mmol))
    }
}
#endif
