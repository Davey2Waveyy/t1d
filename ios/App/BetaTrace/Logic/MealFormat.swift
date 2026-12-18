import Foundation

// Owner D (§4.8). Pure, Foundation only (LogicCheck).
enum MealFormat {
    /// "Today" / "Yesterday" / "Weekday, Mon D" (web formatDay).
    static func day(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        if days == 0 { return "Today" }
        if days == 1 { return "Yesterday" }
        let style = Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
        return date.formatted(style.weekday(.wide).month(.abbreviated).day())
    }

    /// "+3.1 mmol/L in 2 h, peaked at 55 min" / "… so far" (under 2 h) / "No rise in 2 h". Rise is mg/dL in, user's unit out.
    static func response(_ r: MealResponse.Result?, unit: GlucoseUnit, minutesSinceMeal: Int) -> String? {
        guard let r else { return nil }
        let span = minutesSinceMeal >= 120 ? "in 2 h" : "so far"
        if r.rise <= 0 { return "No rise \(span)" }
        return "+\(unit.string(r.rise)) \(unit.label) \(span), peaked at \(r.minutesToPeak) min"
    }

    /// Newest-first entries grouped by local day, newest day first (Meals and Insulin history).
    static func byDay<T>(_ items: [T], calendar: Calendar = .current, at: (T) -> Date) -> [(day: Date, items: [T])] {
        var out: [(day: Date, items: [T])] = []
        for item in items {
            let d = calendar.startOfDay(for: at(item))
            if out.last?.day == d { out[out.count - 1].items.append(item) } else { out.append((d, [item])) }
        }
        return out
    }
}
