import Foundation

// Contract §3.6.1. Pure (Foundation only), LogicCheck-tested.
// Never drop user data silently: unmappable records go to `unparsed` (raw JSON), clamped values get a warning.
// Facts since the spec: device AI keys are suffixed ":guest-uid" — any ":<suffix>" is accepted.

struct LegacyDexcom: Equatable, Sendable { var account: String; var region: String; var connectedAt: Date; var hadRememberedPassword: Bool }

struct LegacyData: Equatable {
    var meals: [Meal] = [], doses: [InsulinDose] = [], manualReadings: [GlucoseReading] = [], dexcomReadings: [GlucoseReading] = []
    var settings: Settings? = nil, aiProfile: AIProfile? = nil, chat: [ChatMessage] = [], insights: InsightsCache? = nil
    var favourites: [FavouriteMeal] = []
    var dexcom: LegacyDexcom? = nil
    var safetyNoticeSeen = false
    var unparsed: [String] = []          // raw JSON of records that could not be mapped at all (written to legacy/unparsed.json)
    var warnings: [String] = []
}

/// ISO 8601 with or without fractional seconds. Shared by FileStore, Backup and LegacyImport.
enum ISODate {
    static func parse(_ s: String) -> Date? {
        (try? Date(s, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(s, strategy: Date.ISO8601FormatStyle()))
    }

    /// ISO 8601 rounded to the nearest millisecond. The fractional-seconds formatter truncates, so a parsed
    /// "…33.004Z" (held as …33.00399…) would be written back as "…33.003Z" and drift on every round trip.
    static func format(_ d: Date) -> String {
        let ms = (d.timeIntervalSince1970 * 1000).rounded()
        let whole = Date(timeIntervalSince1970: (ms / 1000).rounded(.down))
        return String(Date.ISO8601FormatStyle().format(whole).dropLast()) + String(format: ".%03dZ", Int(ms.truncatingRemainder(dividingBy: 1000)))
    }
}

enum LegacyImport {
    typealias Row = [String: Any]

    /// Parses the WebView localStorage dump (key → JSON string). Never throws on one bad key; collects warnings.
    static func parse(_ localStorage: [String: String], widgetUnit: String? = nil) -> LegacyData {
        var out = LegacyData()
        func json(_ key: String) -> Any? {
            guard let raw = localStorage[key] else { return nil }
            guard let v = try? JSONSerialization.jsonObject(with: Data(raw.utf8), options: .fragmentsAllowed) else {
                out.warnings.append("\(key): not valid JSON, skipped")
                return nil
            }
            return v
        }
        /// List keys: a value that isn't an array of objects is kept whole in `unparsed`.
        func rows(_ key: String) -> [Row] {
            guard localStorage[key] != nil else { return [] }
            guard let v = json(key) else { out.unparsed.append(localStorage[key]!); return [] }
            guard let arr = v as? [Any] else {
                out.warnings.append("\(key): not a list, kept unparsed"); out.unparsed.append(localStorage[key]!); return []
            }
            return arr.compactMap { item in
                if let r = item as? Row { return r }
                out.warnings.append("\(key): a record wasn't an object, kept unparsed"); out.unparsed.append(rawJSON(item)); return nil
            }
        }
        /// id + date are required; otherwise the record goes to `unparsed`.
        func required(_ key: String, _ r: Row, dateField: String) -> (String, Date)? {
            if let id = str(r["id"]), !id.isEmpty, let d = date(r[dateField]) { return (id, d) }
            out.warnings.append("\(key): a record without an id or \(dateField) was kept unparsed")
            out.unparsed.append(rawJSON(r))
            return nil
        }
        func clamp(_ v: Double, _ range: ClosedRange<Double>, _ what: String) -> Double {
            let c = min(max(v, range.lowerBound), range.upperBound)
            if c != v { out.warnings.append("\(what) \(Fmt.oneDecimal(v)) was outside \(Fmt.oneDecimal(range.lowerBound))–\(Fmt.oneDecimal(range.upperBound)); kept as \(Fmt.oneDecimal(c))") }
            return c
        }
        func text(_ v: Any?, max: Int, _ what: String) -> String {
            let s = str(v) ?? ""
            if s.count > max { out.warnings.append("\(what) was longer than \(max) characters; shortened") }
            return String(s.prefix(max))
        }

        // Meals
        for r in rows("betatrace_demo_meals") {
            guard let (id, at) = required("meals", r, dateField: "logged_at") else { continue }
            var name = (str(r["food_name"]) ?? str(r["name"]) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty { name = "Meal"; out.warnings.append("A meal without a name was imported as \"Meal\"") }
            if name.count > 120 { name = String(name.prefix(120)); out.warnings.append("A meal name was shortened to 120 characters") }
            if num(r["carbs"]) == nil { out.warnings.append("\(name): no carbs value, imported as 0 g") }
            var m = Meal(id: id, foodName: name, carbs: clamp(num(r["carbs"]) ?? 0, 0...500, "\(name) carbs"),
                         protein: num(r["protein"]), fat: num(r["fat"]), fiber: num(r["fiber"]),
                         mealType: str(r["meal_type"]).flatMap { MealType(rawValue: $0.lowercased()) } ?? .forTime(at),
                         notes: text(r["notes"], max: 500, "\(name) notes"),
                         photoId: str(r["photo_id"]).flatMap { $0.isEmpty ? nil : $0 }, loggedAt: at)
            if let (p, f) = aiMacros(m.notes) { m.protein = m.protein ?? p; m.fat = m.fat ?? f }   // notes stay unchanged
            out.meals.append(m)
        }

        // Insulin
        for r in rows("betatrace_demo_insulin_doses") {
            guard let (id, at) = required("insulin", r, dateField: "logged_at") else { continue }
            guard let u = num(r["units"]) else {
                out.warnings.append("A dose without units was kept unparsed"); out.unparsed.append(rawJSON(r)); continue
            }
            let rawType = str(r["insulin_type"])?.lowercased() ?? ""
            let type = InsulinType(rawValue: rawType) ?? .bolus
            if InsulinType(rawValue: rawType) == nil { out.warnings.append("Insulin type \"\(rawType)\" imported as bolus") }
            out.doses.append(InsulinDose(id: id, units: clamp(u, 0.1...100, "Dose units"), type: type,
                                         brand: text(r["brand"], max: 60, "Dose brand"), notes: text(r["notes"], max: 500, "Dose notes"), loggedAt: at))
        }

        // Manual glucose ('webmcp' and anything else non-Dexcom → manual)
        for r in rows("betatrace_demo_glucose_readings") {
            guard let (id, at) = required("glucose", r, dateField: "recorded_at") else { continue }
            guard var v = num(r["value"]) else {
                out.warnings.append("A reading without a value was kept unparsed"); out.unparsed.append(rawJSON(r)); continue
            }
            if str(r["unit"]) == "mmol/L" { v *= GlucoseUnit.factor }
            out.manualReadings.append(GlucoseReading(id: id, mgdl: clamp(v, 20...600, "Reading"), recordedAt: at, source: .manual,
                                                     notes: text(r["notes"], max: 500, "Reading notes")))
        }

        // Dexcom cache (trend is a glyph; a name is kept as is)
        for r in rows("betatrace_dexcom_glucose") {
            guard let (id, at) = required("dexcom", r, dateField: "recorded_at") else { continue }
            guard var v = num(r["value"]) else { out.unparsed.append(rawJSON(r)); continue }
            if str(r["unit"]) == "mmol/L" { v *= GlucoseUnit.factor }
            let t = str(r["trend"]) ?? ""
            let trend = GlucoseLogic.trendName(forArrow: t) ?? (GlucoseLogic.arrow(t).isEmpty ? "" : t)
            out.dexcomReadings.append(GlucoseReading(id: id, mgdl: min(max(v, 20), 600), recordedAt: at, source: .dexcom, trend: trend))
        }

        // Settings
        if localStorage["betatrace_settings"] == nil {
            out.settings = Settings(unit: widgetUnit == "mmol" ? .mmol : .mgdl, appearance: .dark)
        } else if let s = json("betatrace_settings") as? Row {
            let unit: GlucoseUnit = str(s["glucoseUnit"]) == "mmol/L" ? .mmol : .mgdl
            var st = Settings(unit: unit)
            if let low = num(s["lowThreshold"]) { st.low = clamp((unit.toMgdl(low) * 10).rounded() / 10, 54...100, "Low threshold (mg/dL)") }
            if let high = num(s["highThreshold"]) { st.high = clamp((unit.toMgdl(high) * 10).rounded() / 10, 120...300, "High threshold (mg/dL)") }
            st.appearance = bool(s["darkMode"]).map { $0 ? .dark : .light } ?? .dark
            out.settings = st
        } else {
            out.warnings.append("Settings couldn't be read; defaults kept")
        }

        // Coach profile (lenient decoder)
        if let raw = localStorage["betatrace_ai_profile"] {
            if let p = try? JSONDecoder().decode(AIProfile.self, from: Data(raw.utf8)) { out.aiProfile = p }
            else { out.warnings.append("Coach profile couldn't be read; defaults kept") }
        }

        // Chat: betatrace_ai_chat:<any suffix>, guest-uid preferred
        if let key = suffixed("betatrace_ai_chat:", in: localStorage), let c = json(key) as? Row, let msgs = c["messages"] as? [Any] {
            var chat: [ChatMessage] = []
            for case let m as Row in msgs {
                guard let role = str(m["role"]).flatMap(ChatMessage.Role.init(rawValue:)), let t = str(m["text"]) else { continue }
                chat.append(ChatMessage(id: str(m["id"]) ?? UUID().uuidString, role: role, text: t, at: date(m["at"]) ?? .distantPast,
                                        stopped: bool(m["stopped"]) ?? false, blocked: bool(m["blocked"]) ?? false))
            }
            if chat.count < msgs.count { out.warnings.append("\(msgs.count - chat.count) chat messages couldn't be read") }
            out.chat = Array(chat.suffix(60))
        }

        // Insights cache: dropped silently when malformed (it regenerates)
        if let key = suffixed("betatrace_ai_insights:", in: localStorage), let raw = localStorage[key] {
            let d = JSONDecoder()
            d.dateDecodingStrategy = .custom { dec in
                let c = try dec.singleValueContainer()
                guard let v = ISODate.parse(try c.decode(String.self)) else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "date") }
                return v
            }
            out.insights = try? d.decode(InsightsCache.self, from: Data(raw.utf8))
        }

        // Favourites: guest key first, then any account keys; dedupe by lowercased name (first wins)
        let favKeys = ["betatrace_saved_meals"] + localStorage.keys.filter { $0.hasPrefix("betatrace_saved_meals:") }.sorted()
        for key in favKeys {
            for r in rows(key) {
                guard let name = str(r["food_name"])?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
                    out.warnings.append("A favourite without a name was kept unparsed"); out.unparsed.append(rawJSON(r)); continue
                }
                let f = FavouriteMeal(foodName: String(name.prefix(120)), carbs: min(max(num(r["carbs"]) ?? 0, 0), 500),
                                      mealType: str(r["meal_type"]).flatMap { MealType(rawValue: $0.lowercased()) } ?? .snack,
                                      photoId: str(r["photo_id"]).flatMap { $0.isEmpty ? nil : $0 })
                if !out.favourites.contains(where: { $0.id == f.id }) { out.favourites.append(f) }
            }
        }

        // Dexcom connection. Never reads the values of `password` / `sealedPassword`.
        if let c = json("betatrace_dexcom_connection") as? Row {
            if let account = str(c["accountName"]), !account.isEmpty {
                let present = { (k: String) in c[k] != nil && !(c[k] is NSNull) }
                out.dexcom = LegacyDexcom(account: account, region: str(c["region"]) ?? "ous", connectedAt: date(c["connectedAt"]) ?? .distantPast,
                                          hadRememberedPassword: present("sealedPassword") || present("password"))
            } else { out.warnings.append("Dexcom connection had no account name; reconnect in Settings") }
        }

        out.safetyNoticeSeen = bool(json("betatrace_preview_notice_seen")) ?? false
        return out
    }

    /// Accepts {"format":"betatrace-legacy-dump", localStorage, photos} (the §3.6.0 file). Photos returned as id → JPEG bytes.
    static func parseDumpFile(_ data: Data) throws -> (localStorage: [String: String], photos: [String: Data]) {
        struct Dump: Decodable { var format: String; var localStorage: [String: String]; var photos: [String: String]? }
        guard let d = try? JSONDecoder().decode(Dump.self, from: data), d.format == "betatrace-legacy-dump" else {
            throw ValidationError(message: "This isn't a BetaTrace dump file.")
        }
        return (d.localStorage, (d.photos ?? [:]).compactMapValues { Data(base64Encoded: $0) })
    }

    // MARK: Lenient value readers

    static func str(_ v: Any?) -> String? {
        switch v {
        case let s as String: s
        case let n as NSNumber where CFGetTypeID(n) != CFBooleanGetTypeID(): n.stringValue
        default: nil
        }
    }

    /// Numbers or numeric strings ("3.9", "3,9"); "" / null → nil.
    static func num(_ v: Any?) -> Double? {
        if let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return n.doubleValue.isFinite ? n.doubleValue : nil }
        if let s = v as? String { return Validate.number(s) }
        return nil
    }

    static func bool(_ v: Any?) -> Bool? {
        if let n = v as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue }
        if let s = v as? String { return s == "true" ? true : s == "false" ? false : nil }
        return nil
    }

    /// ISO 8601 (with or without fractional seconds) or epoch milliseconds.
    static func date(_ v: Any?) -> Date? {
        if let s = v as? String { return ISODate.parse(s) ?? Double(s).map { Date(timeIntervalSince1970: $0 / 1000) } }
        if let n = num(v) { return Date(timeIntervalSince1970: n / 1000) }
        return nil
    }

    /// "AI estimate: 4 g protein, 3 g fat" → (4, 3).
    static func aiMacros(_ notes: String) -> (Double, Double)? {
        guard let r = notes.range(of: #"AI estimate:\s*([\d.]+)\s*g protein,\s*([\d.]+)\s*g fat"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let nums = notes[r].split(whereSeparator: { !"0123456789.".contains($0) }).compactMap { Double($0) }
        return nums.count == 2 ? (nums[0], nums[1]) : nil
    }

    private static func suffixed(_ prefix: String, in ls: [String: String]) -> String? {
        let keys = ls.keys.filter { $0.hasPrefix(prefix) }
        return keys.first { $0 == prefix + "guest-uid" } ?? keys.first { $0 == prefix + "guest" } ?? keys.sorted().first
    }

    private static func rawJSON(_ v: Any) -> String {
        (try? JSONSerialization.data(withJSONObject: v, options: [.sortedKeys, .fragmentsAllowed])).flatMap { String(data: $0, encoding: .utf8) } ?? String(describing: v)
    }
}
