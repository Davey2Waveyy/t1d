import Foundation

// Owner A. Uses the global check(_:_:) from main.swift; no top-level statements here.
func runCoreChecks() {
    // DeepLink (§3.2), with and without a trailing slash.
    let links: [(String, DeepLink?)] = [
        ("betatrace://dashboard", .home),
        ("betatrace://dashboard/", .home),
        ("betatrace://dashboard/meals", .meals),
        ("betatrace://dashboard/meals/", .meals),
        ("betatrace://dashboard/meals/log", .mealLog(photo: false, repeatLast: false)),
        ("betatrace://dashboard/meals/log/", .mealLog(photo: false, repeatLast: false)),
        ("betatrace://dashboard/meals/log?photo=1", .mealLog(photo: true, repeatLast: false)),
        ("betatrace://dashboard/meals/log/?photo=1", .mealLog(photo: true, repeatLast: false)),
        ("betatrace://dashboard/meals/log?repeat=last", .mealLog(photo: false, repeatLast: true)),
        ("betatrace://dashboard/insulin/log", .insulinLog),
        ("betatrace://dashboard/insulin/log/", .insulinLog),
        ("betatrace://dashboard/more/settings", .settings),
        ("betatrace://dashboard/more/settings/", .settings),
        ("betatrace://dashboard/glucose", .home),
        ("betatrace://auth-callback", nil),
        ("https://x", nil),
    ]
    for (s, want) in links { check(DeepLink.parse(URL(string: s)!) == want, "DeepLink \(s) → \(String(describing: DeepLink.parse(URL(string: s)!)))") }

    // MealType.forTime boundaries
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
    let day = cal.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
    let at = { (h: Int, m: Int) in day.addingTimeInterval(Double(h * 3600 + m * 60)) }
    let types: [(Int, Int, MealType)] = [(10, 29, .breakfast), (10, 30, .lunch), (14, 59, .lunch), (15, 0, .dinner), (20, 59, .dinner), (21, 0, .snack)]
    for (h, m, t) in types { check(MealType.forTime(at(h, m), calendar: cal) == t, "forTime \(h):\(m) → \(t)") }

    // Validate boundaries
    check(Validate.carbs("-1") == "Carbs must be between 0 and 500 g.", "carbs -1")
    check(Validate.carbs("0") == nil && Validate.carbs("500") == nil, "carbs 0/500 ok")
    check(Validate.carbs("501") == "Carbs must be between 0 and 500 g.", "carbs 501")
    check(Validate.carbs("abc") == "Enter the carbs in grams." && Validate.carbs("") == "Enter the carbs in grams.", "carbs junk")
    check(Validate.carbs("4,5") == nil && Validate.number("4,5") == 4.5, "comma decimal")
    check(Validate.units("0") == "Units must be more than 0 and at most 100.", "units 0")
    check(Validate.units("0.5") == nil && Validate.units("100") == nil, "units ok")
    check(Validate.units("100.5") == "Units must be more than 0 and at most 100." && Validate.units("") == "Enter the units.", "units bad")
    check(Validate.glucose("1.0", unit: .mmol) == "Readings must be 1.1–33.3 mmol/L.", "mmol 1.0")
    check(Validate.glucose("1.1", unit: .mmol) == nil && Validate.glucose("33.3", unit: .mmol) == nil, "mmol ok")
    check(Validate.glucose("33.4", unit: .mmol) == "Readings must be 1.1–33.3 mmol/L.", "mmol 33.4")
    check(Validate.glucose("19", unit: .mgdl) == "Readings must be 20–600 mg/dL.", "mg 19")
    check(Validate.glucose("20", unit: .mgdl) == nil && Validate.glucose("600", unit: .mgdl) == nil, "mg ok")
    check(Validate.glucose("601", unit: .mgdl) == "Readings must be 20–600 mg/dL." && Validate.glucose("", unit: .mgdl) == "Enter a reading.", "mg bad")
    check(Validate.mealName("  ") == "Add what you ate." && Validate.mealName(String(repeating: "a", count: 121)) == "Keep the name under 120 characters.", "name")

    // Fmt
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let ages: [(Double, String)] = [(0, "just now"), (59, "just now"), (60, "1 min ago"), (59 * 60, "59 min ago"), (60 * 60, "1 h ago"), (25 * 3600, "1 d ago")]
    for (s, want) in ages { check(Fmt.age(now.addingTimeInterval(-s), now: now) == want, "age \(s)s → \(Fmt.age(now.addingTimeInterval(-s), now: now))") }
    check(Fmt.grams(31) == "31 g" && Fmt.grams(12.5) == "12.5 g" && Fmt.units(4.5) == "4.5 u" && Fmt.units(4) == "4 u", "Fmt grams/units")

    legacyChecks()
}

private func legacyChecks() {
    let secret = "hunter2-NEVER-LEAK"
    func enc(_ v: Any) -> String { String(data: try! JSONSerialization.data(withJSONObject: v, options: .fragmentsAllowed), encoding: .utf8)! }
    let ls: [String: String] = [
        "betatrace_demo_meals": enc([
            ["id": "demo-meal-1", "name": "Toast", "carbs": 31, "meal_type": "breakfast", "notes": "AI estimate: 4 g protein, 3 g fat",
             "photo_id": "photo-abc", "logged_at": "2026-12-05T08:00:00.123Z", "source": "manual", "user_id": "guest-uid"],
            ["id": "demo-meal-2", "food_name": "Pasta", "carbs": "74", "meal_type": "Dinner", "logged_at": "2026-12-05T19:00:00Z"],
            ["id": "demo-meal-3", "food_name": "No date", "carbs": 10],
            ["id": "demo-meal-4", "food_name": "Huge", "carbs": 900, "meal_type": "brunch", "logged_at": 1_796_500_000_000],
        ]),
        "betatrace_demo_insulin_doses": enc([
            ["id": "demo-insulin-1", "units": 4.5, "insulin_type": "Bolus", "brand": "Humalog", "logged_at": "2026-12-05T07:55:00Z"],
            ["id": "demo-insulin-2", "units": "18", "insulin_type": "rapid", "logged_at": "2026-12-05T22:00:00Z"],
        ]),
        "betatrace_demo_glucose_readings": enc([
            ["id": "demo-glucose-1", "value": 5.5, "unit": "mmol/L", "recorded_at": "2026-12-05T09:00:00Z", "source": "webmcp", "notes": "check"],
            ["id": "demo-glucose-2", "value": 120, "unit": "mg/dL", "recorded_at": "2026-12-05T10:00:00Z", "source": "manual"],
        ]),
        "betatrace_dexcom_glucose": enc([
            ["id": "dexcom-1796576773624", "value": 217, "unit": "mg/dL", "recorded_at": "2026-12-06T17:06:13.624Z", "source": "dexcom", "trend": "↗"],
            ["id": "dexcom-1796576476122", "value": 224, "unit": "mg/dL", "recorded_at": "2026-12-06T17:01:16.122Z", "source": "dexcom", "trend": NSNull()],
        ]),
        "betatrace_settings": enc(["glucoseUnit": "mmol/L", "lowThreshold": "3.9", "highThreshold": "", "darkMode": false, "isf": "2", "timezone": "America/New_York"]),
        "betatrace_ai_profile": enc(["coachName": "Bea", "tone": "grumpy"]),
        "betatrace_ai_chat:guest-uid": enc(["v": 1, "messages": [
            ["id": "c1", "role": "user", "text": "hi", "at": "2026-12-06T17:05:04.041Z"],
            ["id": "c2", "role": "coach", "text": "hello", "at": "2026-12-06T17:05:05.961Z"],
        ]]),
        "betatrace_ai_insights:guest-uid": enc(["date": "2026-12-06", "hash": "f95d9ce8", "at": "2026-12-06T17:05:01.500Z",
                                               "insights": ["headline": "H", "points": [["kind": "good", "text": "p"]]]]),
        "betatrace_saved_meals": enc([["food_name": "Toast", "carbs": 31, "meal_type": "breakfast", "photo_id": "photo-abc"]]),
        "betatrace_saved_meals:uid-9": enc([["food_name": "toast ", "carbs": 40, "meal_type": "lunch"], ["food_name": "Soup", "carbs": 20, "meal_type": "lunch"]]),
        "betatrace_dexcom_connection": enc(["accountName": "dav", "region": "ous", "sessionId": "s", "connectedAt": "2026-12-06T04:43:45.503Z",
                                           "sealedPassword": ["iv": "aXY=", "data": "ZGF0YQ=="], "password": secret, "lastError": NSNull()]),
        "betatrace_preview_notice_seen": "true",
        "betatrace_demo_whatever": "{not json",
    ]
    let d = LegacyImport.parse(ls)

    check(d.meals.count == 3, "legacy meals: 3 parsed (one without a date unparsed) → \(d.meals.count)")
    let toast = d.meals.first { $0.id == "demo-meal-1" }
    check(toast?.foodName == "Toast" && toast?.protein == 4 && toast?.fat == 3 && toast?.notes == "AI estimate: 4 g protein, 3 g fat", "name fallback + AI macros, notes unchanged")
    check(toast?.photoId == "photo-abc" && toast?.mealType == .breakfast, "meal photo/type")
    check(d.meals.first { $0.id == "demo-meal-2" }?.carbs == 74 && d.meals.first { $0.id == "demo-meal-2" }?.mealType == .dinner, "string carbs + capitalised type")
    let huge = d.meals.first { $0.id == "demo-meal-4" }
    check(huge?.carbs == 500 && huge?.loggedAt == Date(timeIntervalSince1970: 1_796_500_000), "clamped carbs + epoch ms date")
    check(d.unparsed.contains { $0.contains("demo-meal-3") }, "meal with no date kept in unparsed")
    check(d.doses.first { $0.id == "demo-insulin-1" }?.type == .bolus && d.doses.first { $0.id == "demo-insulin-2" }?.type == .bolus, "insulin type lowercased / unknown → bolus")
    check(d.doses.first { $0.id == "demo-insulin-2" }?.units == 18, "string units")
    check(d.manualReadings.count == 2 && d.manualReadings.allSatisfy { $0.source == .manual }, "webmcp → manual")
    check(d.manualReadings.first { $0.id == "demo-glucose-1" }?.mgdl == 99, "mmol row ×18")
    check(d.dexcomReadings.first?.trend == "FortyFiveUp" && d.dexcomReadings.last?.trend == "" && d.dexcomReadings.allSatisfy { $0.source == .dexcom }, "dexcom trend glyph")
    check(d.settings == Settings(unit: .mmol, low: 70.2, high: 180, appearance: .light), "string settings → \(String(describing: d.settings))")
    check(d.aiProfile?.coachName == "Bea" && d.aiProfile?.tone == .calm, "ai profile lenient")
    check(d.chat.map(\.id) == ["c1", "c2"] && d.chat.last?.role == .coach, "chat under :guest-uid")
    check(d.insights?.hash == "f95d9ce8" && d.insights?.insights.points.count == 1, "insights cache")
    check(d.favourites.map(\.foodName) == ["Toast", "Soup"] && d.favourites.first?.carbs == 31, "favourites from both keys, deduped first wins")
    check(d.dexcom == LegacyDexcom(account: "dav", region: "ous", connectedAt: ISODate.parse("2026-12-06T04:43:45.503Z")!, hadRememberedPassword: true), "dexcom connection")
    check(!String(describing: d).contains(secret), "password never appears in LegacyData")
    check(d.safetyNoticeSeen, "notice seen")
    for s in ["2026-12-07T15:33:33.004Z", "2026-12-06T16:50:52.999Z", "2026-12-06T16:50:52.000Z"] {
        check(ISODate.format(ISODate.parse(s)!) == s, "date round-trips to the same millisecond: \(s)")
    }
    check(d.warnings.contains { $0.contains("betatrace_demo_whatever") } == false, "unknown keys ignored")

    // Malformed JSON in one key → warning, others still import.
    var bad = ls; bad["betatrace_demo_insulin_doses"] = "[{oops"
    let b = LegacyImport.parse(bad)
    check(b.doses.isEmpty && b.meals.count == 3 && b.warnings.contains { $0.contains("betatrace_demo_insulin_doses") } && b.unparsed.contains("[{oops"), "malformed key isolated")

    // Settings absent → what the user was seeing.
    check(LegacyImport.parse([:], widgetUnit: "mmol").settings?.unit == .mmol, "absent + widget mmol")
    check(LegacyImport.parse([:]).settings == Settings(unit: .mgdl, appearance: .dark), "absent + nil → mg/dL dark")
    check(LegacyImport.parse(["betatrace_ai_chat:someone": enc(["v": 1, "messages": [["role": "user", "text": "x", "at": "2026-12-06T17:05:04Z"]]])]).chat.count == 1, "any chat suffix")
    check(LegacyImport.parse(["betatrace_dexcom_connection": enc(["accountName": "a", "region": "us", "connectedAt": "2026-12-06T04:43:45Z", "sealedPassword": NSNull()])]).dexcom?.hadRememberedPassword == false, "null sealed → not remembered")

    // Dump file (§3.6.0 format): 2 keys, 1 photo.
    let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3])
    let dump = enc(["format": "betatrace-legacy-dump", "v": 1, "at": "2026-12-06T12:00:00Z",
                    "localStorage": ["betatrace_preview_notice_seen": "true", "betatrace_saved_meals": "[]"],
                    "photos": ["photo-1": jpeg.base64EncodedString()]])
    let parsed = try? LegacyImport.parseDumpFile(Data(dump.utf8))
    check(parsed?.localStorage.count == 2 && parsed?.photos["photo-1"] == jpeg, "dump file")
    check((try? LegacyImport.parseDumpFile(Data(#"{"format":"other","localStorage":{}}"#.utf8))) == nil, "dump wrong format rejected")
}
