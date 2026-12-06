import Foundation

// STUB (hour-1). Owner E: port of src/lib/mealResponse.js (§4.10). Foundation only (LogicCheck).
enum MealResponse {
    struct Result: Equatable { var start, peak, rise: Double /* mg/dL */; var minutesToPeak: Int }
    static func compute(mealAt: Date, readings: [GlucoseReading]) -> Result? { nil }
}
