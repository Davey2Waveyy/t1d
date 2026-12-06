import Foundation

// STUB (hour-1). Owner C: real implementations per §4.4. Foundation only (LogicCheck).
enum LogRules {
    /// Distinct type|brand|units, newest first, max 4; label "4u Humalog · bolus" / "4.5u · correction".
    static func recentDoseChips(_ doses: [InsulinDose]) -> [(label: String, dose: InsulinDose)] { [] }
    /// min(picked, now)
    static func resolveWhen(_ picked: Date, now: Date = .now) -> Date { min(picked, now) }
}
