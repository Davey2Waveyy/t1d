import Foundation

// Owner B. Uses the global check(_:_:) from main.swift; no top-level statements here.
func runStatsChecks() {
    let t = Date(timeIntervalSince1970: 1_765_000_000)
    func r(_ mg: Double, _ minAgo: Double, _ src: ReadingSource = .dexcom, id: String? = nil) -> GlucoseReading {
        GlucoseReading(id: id ?? UUID().uuidString, mgdl: mg, recordedAt: t.addingTimeInterval(-minAgo * 60), source: src)
    }

    // Time in range: largest remainder sums to 100.
    let tir = GlucoseStats.timeInRange([r(50, 0), r(60, 5), r(100, 10)], low: 70, high: 180)
    check(tir.veryLow + tir.low + tir.inRange + tir.high == 100, "TIR (1,1,1) sums to 100: \(tir)")
    check(tir == (34, 33, 33, 0), "TIR remainder goes to the earliest bucket: \(tir)")
    let tir2 = GlucoseStats.timeInRange([r(70, 0), r(180, 5), r(181, 10), r(54, 15)], low: 70, high: 180)
    check(tir2 == (0, 25, 50, 25), "TIR boundaries: 54 low, 70/180 in range, 181 high: \(tir2)")
    check(GlucoseStats.timeInRange([], low: 70, high: 180) == (0, 0, 0, 0), "TIR empty")
    check(GlucoseStats.largestRemainder([1, 1, 1, 1, 1, 1, 1]).reduce(0, +) == 100, "largest remainder 7 buckets")

    // GMI + average + SD.
    check(String(format: "%.1f", GlucoseStats.gmi(125)) == "6.3", "gmi(125) = 6.3")
    check(GlucoseStats.average([r(100, 0), r(200, 5)]) == 150, "average")
    check(GlucoseStats.sd([r(100, 0), r(200, 5)]) == 50, "population sd")
    check(GlucoseStats.average([]) == nil && GlucoseStats.sd([]) == nil, "empty avg/sd")

    // Trend thresholds ±10 / ±30 (newest − third newest), any input order.
    func trend(_ newest: Double) -> String? { GlucoseStats.trend([r(100, 10), r(newest, 0), r(100, 5)])?.word }
    check(trend(110) == "Steady" && trend(90) == "Steady", "±10 is steady")
    check(trend(111) == "Rising" && trend(130) == "Rising", ">10 rising, 30 still rising")
    check(trend(131) == "Rising fast" && GlucoseStats.trend([r(131, 0), r(100, 5), r(100, 10)])?.arrow == "⇈", ">30 rising fast")
    check(trend(89) == "Falling" && trend(70) == "Falling" && trend(69) == "Falling fast", "falling thresholds")
    check(GlucoseStats.trend([r(100, 0), r(200, 5)]) == nil, "fewer than 3 → nil")
    check(GlucoseStats.trend([r(200, 0), r(100, 30), r(100, 240)]) == nil, "readings hours apart → nil")
    check(GlucoseStats.trendWord(dexcom: "FortyFiveDown") == "Falling" && GlucoseStats.trendWord(dexcom: "") == nil, "dexcom trend word")

    // todayTotals across midnight (UTC calendar so the fixture is deterministic).
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
    let midnight = cal.startOfDay(for: t)
    func meal(_ c: Double, _ s: Double) -> Meal { Meal(foodName: "m", carbs: c, mealType: .snack, loggedAt: midnight.addingTimeInterval(s)) }
    func dose(_ u: Double, _ s: Double) -> InsulinDose { InsulinDose(units: u, loggedAt: midnight.addingTimeInterval(s)) }
    let tot = GlucoseStats.todayTotals(meals: [meal(30, -60), meal(20, 0), meal(15, 3600)], doses: [dose(4, -1), dose(2.5, 1)],
                                       now: midnight.addingTimeInterval(7200), calendar: cal)
    check(tot.carbs == 35 && tot.units == 2.5, "todayTotals counts from midnight only: \(tot)")
    check(GlucoseStats.todayTotals(meals: [meal(30, -60)], doses: [], now: midnight.addingTimeInterval(-1), calendar: cal).carbs == 30,
          "a minute before midnight is still yesterday's total")

    // recentActivity: only the single latest Dexcom reading; up to 4 manual; newest first; limit.
    let rs = (0..<10).map { r(120, Double($0), id: "dx\($0)") } + [r(90, 2.5, .manual, id: "m1")]
    let act = GlucoseStats.recentActivity(meals: [Meal(id: "meal", foodName: "m", carbs: 1, mealType: .snack, loggedAt: t.addingTimeInterval(-3600))],
                                          doses: [InsulinDose(id: "dose", units: 1, loggedAt: t.addingTimeInterval(-60))], readings: rs, limit: 6)
    check(act == [.reading("dx0"), .dose("dose"), .reading("m1"), .meal("meal")], "recentActivity mix: \(act)")
    let many = GlucoseStats.recentActivity(meals: (0..<9).map { Meal(id: "m\($0)", foodName: "m", carbs: 1, mealType: .snack, loggedAt: t.addingTimeInterval(Double(-$0))) },
                                           doses: [], readings: [], limit: 6)
    check(many == (0..<4).map { .meal("m\($0)") }, "recentActivity keeps newest 4 meals")

    // downsample: 26k readings (90 days at 5 min) → ≤400 points, global min and max kept, oldest first.
    var big = (0..<26_000).map { i in r(100 + 60 * sin(Double(i) / 50), Double(i) * 5, id: "b\(i)") }   // newest first
    big[12_345].mgdl = 39; big[20_000].mgdl = 401
    let ds = GlucoseStats.downsample(big, maxPoints: 400)
    check(ds.count <= 400 && ds.count > 300, "downsample ≤400 points: \(ds.count)")
    check(ds.contains { $0.mgdl == 39 } && ds.contains { $0.mgdl == 401 }, "downsample keeps global min and max")
    check(zip(ds, ds.dropFirst()).allSatisfy { $0.recordedAt < $1.recordedAt }, "downsample output oldest first")
    let small = (0..<288).map { r(100, Double($0) * 5) }
    check(GlucoseStats.downsample(small, maxPoints: 400).count == 288, "24 h passes through unchanged")
    check(GlucoseStats.downsample([], maxPoints: 400).isEmpty, "downsample empty")

    // bands: envelope keeps extremes, mean in between, ≤ buckets, oldest first.
    let bands = GlucoseStats.bands(big, buckets: 150)
    check(bands.count == 150 && bands.map(\.min).min() == 39 && bands.map(\.max).max() == 401, "bands keep global min/max")
    check(bands.allSatisfy { $0.min <= $0.mean && $0.mean <= $0.max }, "band mean within min/max")
    check(zip(bands, bands.dropFirst()).allSatisfy { $0.date < $1.date }, "bands oldest first")
    let one = GlucoseStats.bands([r(100, 0)], buckets: 10)
    check(one.count == 1 && one[0].min == 100 && one[0].max == 100 && one[0].mean == 100, "single reading → one band")
}
