import Foundation

// Line-for-line port of src/lib/aiSummary.js: the plain-text DATA block for the coach. Pure: same input, same text,
// byte-for-byte equal to the JS for the same data (ios/LogicCheck/CoachChecks.swift). Foundation only (LogicCheck).
// Glucose stays in mg/dL internally; only display strings are converted.
// Never reads ICR/ISF/target (the native Settings has none): the coach must not be handed dose maths.

struct SummaryInput: Sendable {
    var glucose: [GlucoseReading] = []
    var meals: [Meal] = []
    var doses: [InsulinDose] = []
    var settings = Settings()
    var timeZone: TimeZone = .current
    var now: Date = .now
}

enum DataSummary {
    static let maxChars = 3600
    struct Result: Equatable, Sendable { var text: String; var glucoseDays: Int; var mealCount: Int }

    private static let minute = 60.0, hour = 3600.0, day = 86400.0
    private static let episodeGap = 90 * minute, contextWindow = 3 * hour, days = 14
    private static let buckets: [(label: String, from: Int, to: Int)] = [
        ("Overnight 00–06", 0, 5), ("Morning 06–11", 6, 10), ("Afternoon 11–17", 11, 16), ("Evening 17–24", 17, 23),
    ]
    private static let exercise = try! NSRegularExpression(pattern: #"\b(run|ran|running|runs|walk\w*|gym|exercis\w*|workout\w*|sport\w*)\b"#, options: .caseInsensitive)

    // MARK: Helpers (JS semantics)

    private static func mean(_ xs: [Double]) -> Double { xs.reduce(0, +) / Double(xs.count) }
    private static func pct(_ n: Int, _ total: Int) -> Int { Int(JSMath.round(Double(n) / Double(total) * 100)) }
    private static func plural(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }
    private static func median(_ xs: [Double]) -> Double {
        let s = xs.sorted(), mid = s.count / 2
        return s.count % 2 == 1 ? s[mid] : (s[mid - 1] + s[mid]) / 2
    }
    private static func hour12(_ h: Int) -> String { "\(h % 12 == 0 ? 12 : h % 12)\(h < 12 ? "am" : "pm")" }
    private static func duration(_ minutes: Double) -> String {
        minutes < 60 ? "\(max(10, Int(JSMath.round(minutes / 10)) * 10)) min" : "\(Int(JSMath.round(minutes / 60)))h"
    }
    // ponytail: prefix counts Characters where JS slices UTF-16 units; differs only for emoji past char 40.
    private static func mealName(_ m: Meal) -> String {
        let n = String(m.foodName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        return n.isEmpty ? "Meal" : n
    }
    private static func matches(_ re: NSRegularExpression, _ s: String) -> Bool {
        re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    private struct Clock {
        let cal: Calendar, dayFmt: DateFormatter, labelFmt: DateFormatter
        init(_ tz: TimeZone) {
            var c = Calendar(identifier: .gregorian); c.timeZone = tz; cal = c
            func f(_ format: String) -> DateFormatter {
                let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = c; f.timeZone = tz; f.dateFormat = format; return f
            }
            dayFmt = f("yyyy-MM-dd"); labelFmt = f("MMM d")
        }
        func day(_ t: Double) -> String { dayFmt.string(from: Date(timeIntervalSince1970: t)) }
        func hour(_ t: Double) -> Int { cal.component(.hour, from: Date(timeIntervalSince1970: t)) }
        func label(_ t: Double) -> String { labelFmt.string(from: Date(timeIntervalSince1970: t)) }
    }

    private struct R { var t: Double; var v: Double }
    private struct Episode { var id: Int; var low: Bool; var t: Double; var hour = 0; var day = "" }

    /// Readings sorted ascending, split into low/high runs (a run breaks on an in-range reading or a > 90 min gap).
    private static func findEpisodes(_ readings: [R], low: Double, high: Double) -> [Episode] {
        var out: [Episode] = [], prev: (kind: Bool?, t: Double)? = nil
        for r in readings {
            let kind: Bool? = r.v < low ? true : r.v > high ? false : nil
            if let kind, !(prev != nil && prev!.kind == kind && r.t - prev!.t <= episodeGap) { out.append(Episode(id: out.count, low: kind, t: r.t)) }
            prev = (kind, r.t)
        }
        return out
    }

    private struct Context {
        var readings: [R], rawGlucose: [GlucoseReading], mealsIn: [Meal], insulinIn: [InsulinDose]
        var clock: Clock, low: Double, high: Double, end: Double
    }

    private static func prepare(_ input: SummaryInput) -> Context {
        let end = input.now.timeIntervalSince1970
        let start = end - Double(days) * day
        let clock = Clock(input.timeZone)
        // `days` local dates ending today: [now - days, now] would touch days + 1 dates ("bolus on 15 of 14 days").
        let firstDay = clock.day(start)
        let inWindow = { (t: Double) in t >= start && t <= end && (t >= start + day || clock.day(t) != firstDay) }
        let readings = input.glucose.map { R(t: $0.recordedAt.timeIntervalSince1970, v: $0.mgdl) }
            .filter { inWindow($0.t) && $0.v.isFinite }
            .sorted { $0.t < $1.t }
        return Context(readings: readings,
                       rawGlucose: input.glucose.filter { inWindow($0.recordedAt.timeIntervalSince1970) },
                       mealsIn: input.meals.filter { inWindow($0.loggedAt.timeIntervalSince1970) },
                       insulinIn: input.doses.filter { inWindow($0.loggedAt.timeIntervalSince1970) },
                       clock: clock, low: input.settings.low, high: input.settings.high, end: end)
    }

    /// Latest item at or within 3 h before t (first in input order on equal times, as the JS stable sort).
    private static func latest<T>(_ items: [T], at t: Double, _ time: (T) -> Double) -> T? {
        var best: T?, bestT = -Double.infinity
        for i in items { let it = time(i); if it <= t && it >= t - contextWindow && it > bestT { best = i; bestT = it } }
        return best
    }

    private static func patterns(_ ctx: Context) -> [String] {
        let weekStart = ctx.end - 7 * day
        let episodes = findEpisodes(ctx.readings, low: ctx.low, high: ctx.high).map {
            var e = $0; e.hour = ctx.clock.hour(e.t); e.day = ctx.clock.day(e.t); return e
        }
        let notes = (ctx.mealsIn.map { ($0.loggedAt, $0.notes) } + ctx.insulinIn.map { ($0.loggedAt, $0.notes) }
                     + ctx.rawGlucose.map { ($0.recordedAt, $0.notes) })
            .filter { !$0.1.isEmpty }.map { (t: $0.0.timeIntervalSince1970, text: $0.1) }

        struct Found { var low: Bool; var hour: Int; var episodes: [Episode]; var recent: Int }
        var all: [Found] = []
        for low in [true, false] {
            var pool = episodes.filter { $0.low == low }
            var found: [Found] = []
            // Greedy ±1 h clusters by distinct days; each episode is used once.
            while true {
                var best: (h: Int, near: [Episode], dayCount: Int, exact: Int)?
                for h in 0..<24 {
                    let near = pool.filter { min(abs($0.hour - h), 24 - abs($0.hour - h)) <= 1 }
                    let dayCount = Set(near.map(\.day)).count
                    let exact = near.filter { $0.hour == h }.count   // tie-break: centre on the busiest hour
                    if best == nil || dayCount > best!.dayCount || (dayCount == best!.dayCount && exact > best!.exact) { best = (h, near, dayCount, exact) }
                }
                guard let b = best, b.dayCount >= 2 else { break }
                let used = Set(b.near.map(\.id))
                pool.removeAll { used.contains($0.id) }
                // One episode per day (the first) so "3 of 4" counts days.
                var perDay: [Episode] = []
                for e in b.near where !perDay.contains(where: { $0.day == e.day }) { perDay.append(e) }
                let recent = perDay.filter { $0.t >= weekStart }.count
                if perDay.count >= 3 || recent >= 2 { found.append(Found(low: low, hour: b.h, episodes: perDay, recent: recent)) }
            }
            found.sort { $0.episodes.count > $1.episodes.count }
            all += found.prefix(low ? 3 : 2)
        }

        return all.map { p in
            let n = p.episodes.count
            let half = { (k: Int) in k > 0 && k * 2 >= n }
            let ctxs = p.episodes.map { e in
                let meal = latest(ctx.mealsIn, at: e.t) { $0.loggedAt.timeIntervalSince1970 }
                let dose = latest(ctx.insulinIn.filter { $0.type == .bolus || $0.type == .correction }, at: e.t) { $0.loggedAt.timeIntervalSince1970 }
                return (meal: meal,
                        doseMinutes: dose.map { (e.t - $0.loggedAt.timeIntervalSince1970) / minute },
                        mealMinutes: meal.map { (e.t - $0.loggedAt.timeIntervalSince1970) / minute },
                        exercise: notes.contains { $0.t <= e.t && $0.t >= e.t - contextWindow && matches(exercise, $0.text) })
            }
            let withMeal = ctxs.filter { $0.meal != nil }
            let withDose = ctxs.compactMap(\.doseMinutes)
            let exercised = ctxs.filter(\.exercise).count
            var typeCounts: [String: Int] = [:]
            for c in withMeal { typeCounts[c.meal!.mealType.rawValue, default: 0] += 1 }
            let commonType = half(withMeal.count)
                ? typeCounts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key.compare($1.key, locale: Locale(identifier: "en")) == .orderedAscending }.first?.key
                : nil

            var phrases: [String?] = []
            let doseLine = half(withDose.count) ? "\(withDose.count) of \(n) came ~\(duration(median(withDose))) after a \(commonType.map { "\($0) " } ?? "")bolus" : nil
            let mealLine = half(withMeal.count)
                ? "\(withMeal.count) of \(n) within \(max(1, Int((withMeal.map { $0.mealMinutes! }.max()! / 60).rounded(.up))))h of \(commonType ?? "a meal") (median \(Int(JSMath.round(median(withMeal.map { $0.meal!.carbs })))) g carbs)"
                : nil
            if p.low { phrases.append(doseLine ?? mealLine) }
            else { phrases += [mealLine, doseLine.map { _ in "\(withDose.count) of \(n) had a bolus ~\(duration(median(withDose))) before" }] }
            if half(exercised) { phrases.append("\(exercised) of \(n) after exercise") }
            let contexts = phrases.compactMap { $0 }.joined(separator: "; ")

            let dates = p.episodes.map(\.t).sorted().map(ctx.clock.label).joined(separator: ", ")
            return "- \(p.low ? "Lows" : "Highs") around \(hour12(p.hour)) on \(n) days (last 7 days: \(p.recent)) — \(dates).\(contexts.isEmpty ? "" : " \(contexts).")"
        }
    }

    /// findRecurringPatterns: lines like "- Lows around 7pm on 4 days (last 7 days: 3) — Dec 1, …". Empty when none.
    static func recurringPatterns(_ input: SummaryInput) -> [String] { patterns(prepare(input)) }

    /// buildDataSummary. maxChars defaults to the 3600-char budget; the contextFull retry slices to 2400.
    static func build(_ input: SummaryInput, maxChars: Int = maxChars) -> Result {
        let ctx = prepare(input)
        let readings = ctx.readings, clock = ctx.clock, low = ctx.low, high = ctx.high, end = ctx.end
        let mmol = input.settings.unit == .mmol
        let unit = mmol ? "mmol/L" : "mg/dL"
        let fmt = { (v: Double) in mmol ? JSMath.fixed1(v / 18) : String(Int(JSMath.round(v))) }
        let glucoseDays = Set(readings.map { clock.day($0.t) }).count
        let mealCount = ctx.mealsIn.count
        var parts: [(key: String, lines: [String])] = []
        func add(_ key: String, _ lines: [String]) { if !lines.isEmpty { parts.append((key, lines)) } }

        add("header", ["DATA (last \(days) days to \(clock.label(end)); times are local; glucose in \(unit); target range \(fmt(low))–\(fmt(high)))"])

        var thin: [String] = []
        if glucoseDays < 3 { thin.append("glucose on only \(plural(glucoseDays, "day")).") }
        if mealCount < 5 { thin.append("Few meals logged (\(mealCount)).") }
        if !thin.isEmpty { add("thin", ["Data is thin: \(thin.joined(separator: " "))"]) }

        func stats(_ rs: [R]) -> (avg: Double, sd: Double, inRange: Int, above: Int, below: Int) {
            let vs = rs.map(\.v), avg = mean(vs)
            return (avg, mean(vs.map { ($0 - avg) * ($0 - avg) }).squareRoot(),
                    pct(vs.filter { $0 >= low && $0 <= high }.count, vs.count),
                    pct(vs.filter { $0 > high }.count, vs.count),
                    pct(vs.filter { $0 < low }.count, vs.count))
        }

        if readings.isEmpty {
            add("glucose", ["Glucose: no readings in the last \(days) days."])
        } else {
            let s = stats(readings)
            // No reading count: the small on-device model read "3891 readings" as a glucose value.
            add("glucose", ["Glucose over \(plural(glucoseDays, "day")): average \(fmt(s.avg)) \(unit); in range \(s.inRange)%, above \(s.above)%, below \(s.below)%; SD \(fmt(s.sd)); GMI \(JSMath.fixed1(3.31 + 0.02392 * s.avg))%."])

            let found = patterns(ctx)
            if !found.isEmpty { add("patterns", ["Recurring patterns:"] + found) }
            else if glucoseDays >= 5 { add("patterns", ["Recurring patterns: none found yet."]) }

            let split = end - 7 * day
            let recent = readings.filter { $0.t >= split }, previous = readings.filter { $0.t < split }
            let dayCount = { (rs: [R]) in Set(rs.map { clock.day($0.t) }).count }
            if dayCount(recent) >= 2 && dayCount(previous) >= 2 {
                let a = stats(recent), b = stats(previous)
                add("week", ["Last 7 days vs previous 7: in range \(a.inRange)% vs \(b.inRange)%, average \(fmt(a.avg)) vs \(fmt(b.avg))."])
            }

            let episodes = findEpisodes(readings, low: low, high: high)
            let bucketLines = buckets.compactMap { b -> String? in
                let inBucket = { (t: Double) in (b.from...b.to).contains(clock.hour(t)) }
                let rs = readings.filter { inBucket($0.t) }
                guard !rs.isEmpty else { return nil }
                let s = stats(rs)
                let count = { (lowKind: Bool) in episodes.filter { $0.low == lowKind && inBucket($0.t) }.count }
                return "- \(b.label): \(fmt(s.avg)), \(s.inRange)%, \(count(true)), \(count(false))"
            }
            add("buckets", ["By time of day (average, in range, low episodes, high episodes):"] + bucketLines)
        }

        let risers: [(m: Meal, r: MealResponse.Result)] = ctx.mealsIn.compactMap { m in
            guard let r = MealResponse.compute(mealAt: m.loggedAt, readings: input.glucose), r.rise > 0 else { return nil }
            return (m, r)
        }
        let rises: [String] = risers
            .sorted { $0.r.rise != $1.r.rise ? $0.r.rise > $1.r.rise : $0.m.loggedAt > $1.m.loggedAt }
            .prefix(5)
            .map { x in
                let carbs = Int(JSMath.round(x.m.carbs)), date = clock.label(x.m.loggedAt.timeIntervalSince1970)
                // Readable as-is: the model quotes these lines verbatim in chat.
                return "- \(mealName(x.m)) on \(date) (\(carbs) g carbs): rose \(fmt(x.r.rise)) \(unit), peaking \(x.r.minutesToPeak) min after eating"
            }
        if !rises.isEmpty { add("rises", ["Biggest rises after meals:"] + rises) }

        if mealCount > 0 {
            let typical = MealType.allCases.compactMap { type -> (type: String, med: Int, n: Int)? in
                let carbs = ctx.mealsIn.filter { $0.mealType == type }.map(\.carbs)
                return carbs.isEmpty ? nil : (type.rawValue, Int(JSMath.round(median(carbs))), carbs.count)
            }.enumerated().map { i, x in "\(x.type) \(x.med) g (\(i == 0 ? plural(x.n, "meal") : String(x.n)))" }
            let mealDays = Set(ctx.mealsIn.map { clock.day($0.loggedAt.timeIntervalSince1970) }).count
            let total = ctx.mealsIn.reduce(0) { $0 + $1.carbs }
            let avgLine = "Average \(Int(JSMath.round(total / Double(mealDays)))) g per logged day."
            add("carbs", [typical.isEmpty ? "Carbs: \(avgLine)" : "Typical carbs (median): \(typical.joined(separator: ", ")). \(avgLine)"])

            var groups: [(name: String, n: Int)] = [], index: [String: Int] = [:]
            for m in ctx.mealsIn {
                let name = mealName(m), key = name.lowercased()
                if let i = index[key] { groups[i].n += 1 } else { index[key] = groups.count; groups.append((name, 1)) }
            }
            let top = groups.filter { $0.n >= 2 }
                .sorted { $0.n != $1.n ? $0.n > $1.n : $0.name.compare($1.name, locale: Locale(identifier: "en")) == .orderedAscending }
                .prefix(5)
            if !top.isEmpty { add("most", ["Most logged: \(top.map { "\($0.name) (\($0.n))" }.joined(separator: ", "))"]) }
        }

        if !ctx.insulinIn.isEmpty {
            func perDay(_ doses: [InsulinDose]) -> (days: Int, entries: Double, units: Int) {
                var order: [String] = [], map: [String: (n: Double, u: Double)] = [:]
                for d in doses {
                    let k = clock.day(d.loggedAt.timeIntervalSince1970)
                    if map[k] == nil { order.append(k); map[k] = (0, 0) }
                    map[k]!.n += 1; map[k]!.u += d.units
                }
                let ds = order.map { map[$0]! }
                return (ds.count, mean(ds.map(\.n)), Int(JSMath.round(mean(ds.map(\.u)))))
            }
            let byType = { (t: InsulinType) in ctx.insulinIn.filter { $0.type == t } }
            var bits: [String] = []
            let bolus = byType(.bolus)
            if !bolus.isEmpty { let p = perDay(bolus); bits.append("bolus on \(p.days) of \(days) days, avg \(JSMath.fixed1(p.entries)) entries and \(p.units) u per logged day") }
            let basal = byType(.basal)
            if !basal.isEmpty { let p = perDay(basal); bits.append("basal on \(p.days) of \(days) days, avg \(p.units) u") }
            let corr = byType(.correction)
            if !corr.isEmpty { bits.append("correction \(plural(corr.count, "time"))") }
            if !bits.isEmpty { add("insulin", ["Insulin logged: \(bits.joined(separator: "; "))."]) }
        }

        let noteStart = end - 7 * day
        let aiLine = try! NSRegularExpression(pattern: #"^\s*AI estimate:"#, options: .caseInsensitive)
        let clean = { (text: String) -> String in
            let joined = text.components(separatedBy: "\n").filter { !matches(aiLine, $0) }.joined(separator: " ")
            return String(joined.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        }
        let notes = (ctx.mealsIn.map { (t: $0.loggedAt, what: "meal \"\(mealName($0))\"", text: clean($0.notes)) }
                     + ctx.insulinIn.map { (t: $0.loggedAt, what: "insulin", text: clean($0.notes)) }
                     + ctx.rawGlucose.map { (t: $0.recordedAt, what: "glucose", text: clean($0.notes)) })
            .filter { !$0.text.isEmpty && $0.t.timeIntervalSince1970 >= noteStart }
            .sorted { $0.t > $1.t }
            .prefix(5)
            .map { "- \(clock.label($0.t.timeIntervalSince1970)), \($0.what): \($0.text)" }
        if !notes.isEmpty { add("notes", ["Recent notes:"] + notes) }

        func render() -> String { parts.map { $0.lines.joined(separator: "\n") }.joined(separator: "\n") }
        func drop(_ key: String) { parts.removeAll { $0.key == key } }
        // Least valuable first; recurring patterns go last.
        let steps: [() -> Void] = [
            { drop("notes") }, { drop("most") },
            { if let i = parts.firstIndex(where: { $0.key == "rises" }) { parts[i].lines = Array(parts[i].lines.prefix(4)) } },
            { drop("week") }, { drop("patterns") },
        ]
        var text = render()
        for step in steps {
            if text.utf16.count <= maxChars { break }
            step()
            text = render()
        }
        if text.utf16.count > maxChars { text = String(text.utf16.prefix(maxChars)) ?? String(text.prefix(maxChars)) }
        return Result(text: text, glucoseDays: glucoseDays, mealCount: mealCount)
    }
}

/// JavaScript number formatting, so the summary text matches the web byte-for-byte.
enum JSMath {
    /// Math.round: nearest, ties toward +∞.
    static func round(_ x: Double) -> Double {
        let f = x.rounded(.down)
        return x - f >= 0.5 ? f + 1 : f
    }
    /// Number.prototype.toFixed(1): exact binary value, ties away from zero (printf rounds exact ties to even).
    static func fixed1(_ x: Double) -> String {
        let q = x * 4   // an exact 1-dp tie (n.n5) is representable only as an odd multiple of 0.25
        let tie = q == q.rounded() && q.magnitude.truncatingRemainder(dividingBy: 2) == 1
        return String(format: "%.1f", tie ? (x * 10).rounded(.toNearestOrAwayFromZero) / 10 : x)
    }
}
