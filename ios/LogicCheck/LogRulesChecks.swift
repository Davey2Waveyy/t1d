import Foundation

// Owner C. Uses the global check(_:_:) from main.swift; no top-level statements here.
func runLogRulesChecks() {
    let t = Date(timeIntervalSince1970: 1_765_000_000)
    func dose(_ u: Double, _ type: InsulinType, _ brand: String, _ minsAgo: Double) -> InsulinDose {
        InsulinDose(units: u, type: type, brand: brand, loggedAt: t.addingTimeInterval(-minsAgo * 60))
    }

    // recentDoseChips: dedupe (brand case-insensitive), newest first, max 4, labels.
    let chips = LogRules.recentDoseChips([
        dose(4, .bolus, "Humalog", 50),
        dose(4.5, .correction, "", 10),
        dose(4, .bolus, "humalog ", 20),        // duplicate of the 50-min one (brand trims + lowercases); newer wins
        dose(0, .bolus, "Humalog", 5),          // zero units never become a chip
        dose(12, .basal, "Tresiba", 300),
        dose(3, .bolus, "Fiasp", 400),
        dose(2, .bolus, "Fiasp", 500),          // 5th distinct → cut
    ])
    check(chips.map(\.label) == ["4.5u · correction", "4u humalog · bolus", "12u Tresiba · basal", "3u Fiasp · bolus"],
          "recentDoseChips labels/order: \(chips.map(\.label))")
    check(LogRules.recentDoseChips([dose(4, .bolus, "Humalog", 1)]).first?.label == "4u Humalog · bolus", "label with brand")
    check(chips.first?.dose.units == 4.5 && chips.first?.dose.type == .correction, "chip carries the dose")
    check(LogRules.recentDoseChips([]).isEmpty, "no doses → no chips")

    // resolveWhen caps future times to now.
    check(LogRules.resolveWhen(t.addingTimeInterval(600), now: t) == t, "future → now")
    check(LogRules.resolveWhen(t.addingTimeInterval(-900), now: t) == t.addingTimeInterval(-900), "past kept")

    // lastBrand per type.
    let ds = [dose(4, .bolus, "Humalog", 30), dose(5, .bolus, "Fiasp", 10), dose(12, .basal, "Tresiba", 5)]
    check(LogRules.lastBrand(ds, type: .bolus) == "Fiasp" && LogRules.lastBrand(ds, type: .correction) == "", "lastBrand")

    // Glucose plausibility hint.
    check(LogRules.glucoseSuggestions("56", unit: .mmol) == [3.1, 5.6], "56 mmol → 3.1 or 5.6: \(LogRules.glucoseSuggestions("56", unit: .mmol))")
    check(LogRules.glucoseSuggestions("112", unit: .mmol) == [6.2, 11.2], "112 mmol")
    check(LogRules.glucoseSuggestions("400", unit: .mmol) == [22.2], "400 mmol: no dropped-point reading (40.0 is out of range)")
    check(LogRules.glucoseSuggestions("56.0", unit: .mmol) == [3.1], "typed decimal → no dropped-point reading")
    check(LogRules.glucoseSuggestions("5.6", unit: .mmol).isEmpty && LogRules.glucoseSuggestions("601", unit: .mmol).isEmpty, "valid / beyond 600")
    check(LogRules.glucoseSuggestions("5,6", unit: .mgdl) == [101], "5,6 mg → 101")
    check(LogRules.glucoseSuggestions("1.0", unit: .mgdl).isEmpty && LogRules.glucoseSuggestions("100", unit: .mgdl).isEmpty, "mg no hint")
    check(LogRules.glucoseSuggestions("", unit: .mmol).isEmpty, "empty")
    check(LogRules.mgdl("5.6", unit: .mmol) == 100.8 && LogRules.mgdl("101", unit: .mgdl) == 101, "5.6 mmol stores 100.8")

    // Steppers clamp.
    check(LogRules.stepCarbs("", by: 5) == "5" && LogRules.stepCarbs("3", by: -5) == "0" && LogRules.stepCarbs("498,5", by: 5) == "500", "stepCarbs")
    check(LogRules.stepUnits("", by: 0.5) == "0.5" && LogRules.stepUnits("0.5", by: -0.5) == "0.5" && LogRules.stepUnits("4", by: 0.5) == "4.5", "stepUnits")
}
