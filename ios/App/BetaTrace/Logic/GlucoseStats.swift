import Foundation

// STUB (hour-1). Owner B: real implementations per §4.2. Foundation only (LogicCheck).
enum GlucoseStats {
    /// Newest 3 readings → ("Rising", "↑") etc. ±10 rising / ±30 fast (mg/dL).
    static func trend(_ readings: [GlucoseReading]) -> (word: String, arrow: String)? { nil }
    /// Largest remainder; sums to 100.
    static func timeInRange(_ readings: [GlucoseReading], low: Double, high: Double) -> (veryLow: Int, low: Int, inRange: Int, high: Int) { (0, 0, 0, 0) }
    static func average(_ readings: [GlucoseReading]) -> Double? { readings.isEmpty ? nil : readings.map(\.mgdl).reduce(0, +) / Double(readings.count) }
    static func sd(_ readings: [GlucoseReading]) -> Double? { nil }
    static func gmi(_ avgMgdl: Double) -> Double { 3.31 + 0.02392 * avgMgdl }
    static func todayTotals(meals: [Meal], doses: [InsulinDose], now: Date, calendar: Calendar = .current) -> (carbs: Double, units: Double) { (0, 0) }
    static func recentActivity(meals: [Meal], doses: [InsulinDose], readings: [GlucoseReading], limit: Int = 6) -> [EntryRef] { [] }
    static func downsample(_ readings: [GlucoseReading], maxPoints: Int) -> [GlucoseReading] { readings }
}
