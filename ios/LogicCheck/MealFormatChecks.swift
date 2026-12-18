import Foundation

// Owner D. Uses the global check(_:_:) from main.swift; no top-level statements here.
func runMealFormatChecks() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "America/Toronto")!
    cal.locale = Locale(identifier: "en_US")
    let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 0, minute: 30))!   // just after midnight, Sunday
    func ago(_ h: Double) -> Date { now.addingTimeInterval(-h * 3600) }

    // day
    check(MealFormat.day(ago(0.25), now: now, calendar: cal) == "Today", "day today")
    check(MealFormat.day(ago(1), now: now, calendar: cal) == "Yesterday", "day across midnight → Yesterday")
    check(MealFormat.day(ago(24.4), now: now, calendar: cal) == "Yesterday", "day yesterday 00:06")
    let older = MealFormat.day(ago(48), now: now, calendar: cal)
    check(older == "Friday, Dec 4", "day older: \(older)")
    let lastYear = cal.date(from: DateComponents(year: 2025, month: 12, day: 31, hour: 12))!
    check(MealFormat.day(lastYear, now: now, calendar: cal) == "Wednesday, Dec 31", "day last year")

    // response
    let r = MealResponse.Result(start: 100, peak: 155.8, rise: 55.8, minutesToPeak: 55)
    check(MealFormat.response(r, unit: .mmol, minutesSinceMeal: 130) == "+3.1 mmol/L in 2 h, peaked at 55 min", "response mmol")
    check(MealFormat.response(r, unit: .mmol, minutesSinceMeal: 120) == "+3.1 mmol/L in 2 h, peaked at 55 min", "response at exactly 2 h")
    let mg = MealResponse.Result(start: 110, peak: 119, rise: 9, minutesToPeak: 33)
    check(MealFormat.response(mg, unit: .mgdl, minutesSinceMeal: 300) == "+9 mg/dL in 2 h, peaked at 33 min", "response mg")
    check(MealFormat.response(mg, unit: .mgdl, minutesSinceMeal: 119) == "+9 mg/dL so far, peaked at 33 min", "response so far")
    let flat = MealResponse.Result(start: 120, peak: 120, rise: 0, minutesToPeak: 0)
    check(MealFormat.response(flat, unit: .mmol, minutesSinceMeal: 180) == "No rise in 2 h", "no rise")
    check(MealFormat.response(flat, unit: .mmol, minutesSinceMeal: 45) == "No rise so far", "no rise so far")
    check(MealFormat.response(nil, unit: .mmol, minutesSinceMeal: 180) == nil, "nil response")

    // byDay: newest first in, grouped by local day, order kept
    let dates = [ago(0.1), ago(0.4), ago(1), ago(20), ago(50)]
    let groups = MealFormat.byDay(dates, calendar: cal) { $0 }
    check(groups.map(\.items.count) == [2, 2, 1], "byDay counts: \(groups.map(\.items.count))")
    check(groups[0].day == cal.startOfDay(for: now) && groups[1].items[0] == ago(1), "byDay order")
    check(MealFormat.byDay([Date](), calendar: cal) { $0 }.isEmpty, "byDay empty")
}
