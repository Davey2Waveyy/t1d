import Foundation

// STUB (hour-1). Owner D: real implementations per §4.8. Foundation only (LogicCheck).
enum MealFormat {
    /// "Today" / "Yesterday" / "Weekday, Mon D"
    static func day(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String { date.formatted(date: .abbreviated, time: .omitted) }
    /// "+3.1 mmol/L in 2 h, peaked at 55 min" / "… so far" / "No rise in 2 h"
    static func response(_ r: MealResponse.Result?, unit: GlucoseUnit, minutesSinceMeal: Int) -> String? { nil }
}
