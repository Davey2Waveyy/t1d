import Foundation

/// Pure glucose statistics (§4.2, owner B). Foundation only: compiled into the macOS LogicCheck.
/// Every input is mg/dL; display conversion happens in the views.
enum GlucoseStats {
    /// Newest 3 readings → ("Rising", "↑") etc. Difference newest − third: >30 fast, >10 rising (mg/dL), mirrored for falling.
    /// nil with fewer than 3 readings, or when the 3 span more than 45 min (manual readings hours apart have no trend).
    static func trend(_ readings: [GlucoseReading]) -> (word: String, arrow: String)? {
        let r = readings.sorted { $0.recordedAt > $1.recordedAt }.prefix(3)
        guard r.count == 3, let first = r.first, let third = r.last,
              first.recordedAt.timeIntervalSince(third.recordedAt) <= 45 * 60 else { return nil }
        let diff = first.mgdl - third.mgdl
        if diff > 30 { return ("Rising fast", "⇈") }
        if diff > 10 { return ("Rising", "↑") }
        if diff < -30 { return ("Falling fast", "⇊") }
        if diff < -10 { return ("Falling", "↓") }
        return ("Steady", "→")
    }

    /// Dexcom trend name → the same words the hero uses for computed trends. nil when unknown/empty.
    static func trendWord(dexcom name: String) -> String? {
        switch name {
        case "DoubleUp": "Rising fast"
        case "SingleUp", "FortyFiveUp": "Rising"
        case "Flat": "Steady"
        case "SingleDown", "FortyFiveDown": "Falling"
        case "DoubleDown": "Falling fast"
        default: nil
        }
    }

    /// Very low < 54, low < `low`, in range low…high, high > `high`. Largest-remainder percentages summing to 100 (all 0 when empty).
    static func timeInRange(_ readings: [GlucoseReading], low: Double, high: Double) -> (veryLow: Int, low: Int, inRange: Int, high: Int) {
        guard !readings.isEmpty else { return (0, 0, 0, 0) }
        var counts = [0, 0, 0, 0]
        for r in readings {
            counts[r.mgdl < GlucoseLogic.urgentLow ? 0 : r.mgdl < low ? 1 : r.mgdl <= high ? 2 : 3] += 1
        }
        let p = largestRemainder(counts)
        return (p[0], p[1], p[2], p[3])
    }

    /// Integer percentages of `counts` that sum to exactly 100 (ties go to the earlier bucket).
    static func largestRemainder(_ counts: [Int]) -> [Int] {
        let total = counts.reduce(0, +)
        guard total > 0 else { return counts.map { _ in 0 } }
        let exact = counts.map { Double($0) * 100 / Double(total) }
        var out = exact.map { Int($0.rounded(.down)) }
        let order = exact.indices.sorted { (exact[$0] - Double(out[$0]), $1) > (exact[$1] - Double(out[$1]), $0) }
        for i in order.prefix(100 - out.reduce(0, +)) { out[i] += 1 }
        return out
    }

    static func average(_ readings: [GlucoseReading]) -> Double? {
        readings.isEmpty ? nil : readings.reduce(0) { $0 + $1.mgdl } / Double(readings.count)
    }

    /// Population standard deviation (as the web app), mg/dL.
    static func sd(_ readings: [GlucoseReading]) -> Double? {
        guard let avg = average(readings) else { return nil }
        return (readings.reduce(0) { $0 + pow($1.mgdl - avg, 2) } / Double(readings.count)).squareRoot()
    }

    /// Glucose management indicator, % (D6).
    static func gmi(_ avgMgdl: Double) -> Double { 3.31 + 0.02392 * avgMgdl }

    /// Carbs and insulin logged since local midnight of `now` (entries later on the same day count too).
    static func todayTotals(meals: [Meal], doses: [InsulinDose], now: Date, calendar: Calendar = .current) -> (carbs: Double, units: Double) {
        let day = calendar.dateInterval(of: .day, for: now)!
        return (meals.filter { day.contains($0.loggedAt) && $0.loggedAt < day.end }.reduce(0) { $0 + $1.carbs },
                doses.filter { day.contains($0.loggedAt) && $0.loggedAt < day.end }.reduce(0) { $0 + $1.units })
    }

    /// Newest 4 meals, 4 doses, the single latest Dexcom reading and the 4 latest manual readings, newest first, cut to `limit`.
    static func recentActivity(meals: [Meal], doses: [InsulinDose], readings: [GlucoseReading], limit: Int = 6) -> [EntryRef] {
        var all: [(EntryRef, Date)] = []
        all += meals.sorted { $0.loggedAt > $1.loggedAt }.prefix(4).map { (.meal($0.id), $0.loggedAt) }
        all += doses.sorted { $0.loggedAt > $1.loggedAt }.prefix(4).map { (.dose($0.id), $0.loggedAt) }
        if let d = readings.filter({ $0.source == .dexcom }).max(by: { $0.recordedAt < $1.recordedAt }) { all.append((.reading(d.id), d.recordedAt)) }
        all += readings.filter { $0.source == .manual }.sorted { $0.recordedAt > $1.recordedAt }.prefix(4).map { (.reading($0.id), $0.recordedAt) }
        return all.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
    }

    /// Splits the time span into maxPoints/2 buckets and keeps each bucket's min and max reading (time order),
    /// so lows and highs are never averaged away. ≤ maxPoints readings pass through unchanged. Output is oldest first.
    static func downsample(_ readings: [GlucoseReading], maxPoints: Int) -> [GlucoseReading] {
        guard let a = readings.first, let b = readings.last else { return [] }
        let rs = a.recordedAt <= b.recordedAt ? readings : readings.reversed()
        guard rs.count > maxPoints, maxPoints >= 2 else { return rs }
        let n = maxPoints / 2
        let start = rs.first!.recordedAt, span = max(1, rs.last!.recordedAt.timeIntervalSince(start))
        var lo = [GlucoseReading?](repeating: nil, count: n), hi = lo
        for r in rs {
            let i = min(n - 1, Int(r.recordedAt.timeIntervalSince(start) / span * Double(n)))
            if lo[i].map({ r.mgdl < $0.mgdl }) ?? true { lo[i] = r }
            if hi[i].map({ r.mgdl > $0.mgdl }) ?? true { hi[i] = r }
        }
        return (0..<n).flatMap { i -> [GlucoseReading] in
            guard let l = lo[i], let h = hi[i] else { return [] }
            if l.id == h.id { return [l] }
            return l.recordedAt <= h.recordedAt ? [l, h] : [h, l]
        }
    }

    struct Band: Equatable { var date: Date; var min: Double; var max: Double; var mean: Double }

    /// Per-bucket min/max/mean (mg/dL) over the readings' span, empty buckets skipped, oldest first. Long ranges draw this
    /// as an envelope: a min/max zigzag line at 7D–90D packs ~200 spikes into ~300 pt and reads as a solid block.
    static func bands(_ readings: [GlucoseReading], buckets n: Int) -> [Band] {
        guard n > 0, let first = readings.min(by: { $0.recordedAt < $1.recordedAt })?.recordedAt,
              let last = readings.max(by: { $0.recordedAt < $1.recordedAt })?.recordedAt else { return [] }
        let span = max(1, last.timeIntervalSince(first))
        var acc = [(min: Double, max: Double, sum: Double, count: Int)](repeating: (.infinity, -.infinity, 0, 0), count: n)
        for r in readings {
            let i = min(n - 1, Int(r.recordedAt.timeIntervalSince(first) / span * Double(n)))
            acc[i] = (Swift.min(acc[i].min, r.mgdl), Swift.max(acc[i].max, r.mgdl), acc[i].sum + r.mgdl, acc[i].count + 1)
        }
        return acc.indices.compactMap { i in
            let a = acc[i]
            guard a.count > 0 else { return nil }
            return Band(date: first.addingTimeInterval(span * (Double(i) + 0.5) / Double(n)), min: a.min, max: a.max, mean: a.sum / Double(a.count))
        }
    }
}
