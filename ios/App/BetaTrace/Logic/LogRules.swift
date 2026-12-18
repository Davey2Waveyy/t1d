import Foundation

// Owner C. Pure rules behind the log sheets (§4.3–4.5). Foundation only: compiled by ios/LogicCheck.
enum LogRules {
    /// Port of recentDoseChips (InsulinDoseSheet.jsx): distinct type|brand|units, newest first, max 4.
    /// Label "4u Humalog · bolus" / "4.5u · correction". Never computes a dose; it only repeats logged ones.
    static func recentDoseChips(_ doses: [InsulinDose]) -> [(label: String, dose: InsulinDose)] {
        var seen = Set<String>(), out: [(label: String, dose: InsulinDose)] = []
        for d in doses.sorted(by: { $0.loggedAt > $1.loggedAt }) where d.units > 0 {
            let brand = d.brand.trimmingCharacters(in: .whitespaces)
            guard seen.insert("\(d.type.rawValue)|\(brand.lowercased())|\(d.units)").inserted else { continue }
            out.append(("\(Fmt.oneDecimal(d.units))u\(brand.isEmpty ? "" : " \(brand)") · \(d.type.rawValue)", d))
            if out.count == 4 { break }
        }
        return out
    }

    /// min(picked, now): a log can't be in the future.
    static func resolveWhen(_ picked: Date, now: Date = .now) -> Date { min(picked, now) }

    /// Brand of the newest dose of this type ("" when none). New insulin entries default to it.
    static func lastBrand(_ doses: [InsulinDose], type: InsulinType) -> String {
        doses.filter { $0.type == type }.max { $0.loggedAt < $1.loggedAt }?.brand ?? ""
    }

    /// Plausibility hint (§4.5, D13): an out-of-range reading that looks typed in the other unit, or with the
    /// decimal point dropped, gives corrected values in `unit` (mmol 1 dp, mg/dL 0 dp). Empty when nothing fits.
    /// mmol: 112 → [6.2 (from mg/dL), 11.2 (dropped point)]; 56 → [3.1, 5.6]. mg/dL: 5.6 → [101].
    // ponytail: the spec has both readings of "56 in mmol" (v/18 in §4.5, 5.6 in scenario 5); offer both, the user picks.
    static func glucoseSuggestions(_ text: String, unit: GlucoseUnit) -> [Double] {
        guard let v = Validate.number(text), Validate.glucose(text, unit: unit) != nil else { return [] }
        let r1 = { (x: Double) in (x * 10).rounded() / 10 }
        switch unit {
        case .mmol:
            guard v > 33.3, v <= 600 else { return [] }
            var out = [r1(v / GlucoseUnit.factor)].filter { (1.1...33.3).contains($0) }
            if !text.contains(where: { $0 == "." || $0 == "," }), (1.1...33.3).contains(v / 10), !out.contains(r1(v / 10)) { out.append(r1(v / 10)) }
            return out
        case .mgdl:
            guard v >= 1.1, v < 20 else { return [] }
            return [(v * GlucoseUnit.factor).rounded()]
        }
    }

    /// Typed reading in the display unit → stored mg/dL, rounded to 0.1 (5.6 mmol → 100.8, not 100.79999…).
    static func mgdl(_ text: String, unit: GlucoseUnit) -> Double? {
        Validate.number(text).map { (unit.toMgdl($0) * 10).rounded() / 10 }
    }

    /// Carbs ± button: from the typed text (empty = 0), clamped to 0…500.
    static func stepCarbs(_ text: String, by delta: Double) -> String {
        Fmt.oneDecimal(min(500, max(0, (Validate.number(text) ?? 0) + delta)))
    }

    /// Units stepper: 0.5 steps, clamped to 0.5…100.
    static func stepUnits(_ text: String, by delta: Double) -> String {
        Fmt.oneDecimal(min(100, max(0.5, (Validate.number(text) ?? 0) + delta)))
    }
}
