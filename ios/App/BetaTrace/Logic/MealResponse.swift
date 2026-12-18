import Foundation

// Port of src/lib/mealResponse.js: how glucose moved after a meal. Values stay in mg/dL. Foundation only (LogicCheck).
enum MealResponse {
    struct Result: Equatable { var start, peak, rise: Double /* mg/dL */; var minutesToPeak: Int }

    /// Window −10 min…+120 min; needs ≥3 readings, the last at ≥ +30 min, and a start reading within ±15 min.
    /// The peak is taken from the start reading onwards. minutesToPeak counts from meal time.
    static func compute(mealAt: Date, readings: [GlucoseReading]) -> Result? {
        let t0 = mealAt.timeIntervalSince1970
        let window = readings
            .map { (t: $0.recordedAt.timeIntervalSince1970, v: $0.mgdl) }
            .filter { $0.v.isFinite && $0.t >= t0 - 600 && $0.t <= t0 + 7200 }
            .sorted { $0.t < $1.t }
        guard window.count >= 3, window.last!.t >= t0 + 1800 else { return nil }   // too early to say anything

        let start = window.reduce(window[0]) { abs($1.t - t0) < abs($0.t - t0) ? $1 : $0 }
        guard abs(start.t - t0) <= 900 else { return nil }
        let after = window.filter { $0.t >= start.t }
        let peak = after.reduce(after[0]) { $1.v > $0.v ? $1 : $0 }
        return Result(start: start.v, peak: peak.v, rise: peak.v - start.v,
                      minutesToPeak: max(0, Int(JSMath.round((peak.t - t0) / 60))))
    }
}
