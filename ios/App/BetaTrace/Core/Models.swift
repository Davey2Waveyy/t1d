import Foundation

// Contract §3.1. Foundation only: compiled by ios/LogicCheck on macOS.

enum MealType: String, Codable, CaseIterable, Identifiable, Sendable {
    case breakfast, lunch, dinner, snack
    var id: Self { self }
    var label: String { rawValue.capitalized }
    var symbol: String { ["breakfast": "sunrise", "lunch": "sun.max", "dinner": "moon.stars", "snack": "carrot"][rawValue]! }
    /// typeForTime: before 10:30 breakfast, before 15:00 lunch, before 21:00 dinner, else snack.
    static func forTime(_ date: Date, calendar: Calendar = .current) -> MealType {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return m < 10 * 60 + 30 ? .breakfast : m < 15 * 60 ? .lunch : m < 21 * 60 ? .dinner : .snack
    }
}

/// One line of a nutrition-table breakdown. Macros are recomputed from foods.json; only id + servings are stored.
struct FoodPortion: Codable, Hashable, Sendable { var foodId: String; var servings: Double }

struct Meal: Codable, Identifiable, Hashable, Sendable {
    var id: String = UUID().uuidString          // migrated ids kept ("demo-meal-<uuid>")
    var foodName: String                        // 1…120 chars, trimmed
    var carbs: Double                           // total g, 0…500
    var protein: Double? = nil                  // g
    var fat: Double? = nil
    var fiber: Double? = nil
    var mealType: MealType
    var notes: String = ""                      // ≤500
    var photoId: String? = nil                  // "photo-<uuid>" → PhotoStore; a legacy remote path ("uid/x.jpg") is kept, shows no image
    var items: [FoodPortion]? = nil
    var estimated: Bool = false                 // carbs came from an accepted estimate
    var loggedAt: Date
}

enum InsulinType: String, Codable, CaseIterable, Identifiable, Sendable {
    case bolus, basal, correction
    var id: Self { self }
    var label: String { rawValue.capitalized }
}

struct InsulinDose: Codable, Identifiable, Hashable, Sendable {
    var id: String = UUID().uuidString
    var units: Double                           // > 0, ≤ 100
    var type: InsulinType = .bolus
    var brand: String = ""                      // ≤60
    var notes: String = ""                      // ≤500
    var loggedAt: Date
}

enum ReadingSource: String, Codable, Sendable { case manual, dexcom }

struct GlucoseReading: Codable, Identifiable, Hashable, Sendable {
    var id: String = UUID().uuidString          // Dexcom: "dexcom-<epoch ms>"
    var mgdl: Double                            // 20…600
    var recordedAt: Date
    var source: ReadingSource = .manual
    var trend: String = ""                      // Dexcom trend NAME ("Flat"); arrow via GlucoseLogic.arrow
    var notes: String = ""
}

enum EntryRef: Hashable, Identifiable, Sendable {
    case meal(String), dose(String), reading(String)
    var id: String { switch self { case .meal(let i), .dose(let i), .reading(let i): i } }
}

enum Appearance: String, Codable, CaseIterable, Sendable { case system, dark, light }

struct Settings: Codable, Equatable, Sendable {
    var unit: GlucoseUnit = .mmol               // fresh install default; migration overrides (§3.6)
    var low: Double = 70                        // mg/dL, 54…100, always < high
    var high: Double = 180                      // mg/dL, 120…300
    var appearance: Appearance = .system
}

extension GlucoseUnit {
    static let factor = 18.0
    var label: String { self == .mmol ? "mmol/L" : "mg/dL" }
    func string(_ mgdl: Double) -> String { GlucoseLogic.format(mgdl, self) }      // mmol 1 dp, mg 0 dp
    func toMgdl(_ v: Double) -> Double { self == .mmol ? v * Self.factor : v }
    func fromMgdl(_ v: Double) -> Double { self == .mmol ? v / Self.factor : v }
}

enum CoachTone: String, Codable, CaseIterable, Identifiable, Sendable {
    case calm, encouraging, straight, playful
    var id: Self { self }
}

struct AIProfile: Codable, Equatable, Sendable {
    var enabled = true
    var coachName = "Trace"                     // ≤20
    var callMe = ""                             // ≤30
    var tone: CoachTone = .calm
    var aboutMe = ""                            // ≤400
    var name: String {
        let n = coachName.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? "Trace" : n
    }
    func clamped() -> AIProfile {
        var p = self
        p.coachName = String(coachName.prefix(20)); p.callMe = String(callMe.prefix(30)); p.aboutMe = String(aboutMe.prefix(400))
        return p
    }
    init() {}
    /// Lenient: missing keys → defaults; unknown tone string → .calm; result is clamped. (E's checks test this.)
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? true
        coachName = (try? c.decodeIfPresent(String.self, forKey: .coachName)) ?? "Trace"
        callMe = (try? c.decodeIfPresent(String.self, forKey: .callMe)) ?? ""
        tone = ((try? c.decodeIfPresent(String.self, forKey: .tone)).flatMap { $0 }).flatMap(CoachTone.init(rawValue:)) ?? .calm
        aboutMe = (try? c.decodeIfPresent(String.self, forKey: .aboutMe)) ?? ""
        self = clamped()
    }
}

struct ChatMessage: Codable, Identifiable, Equatable, Sendable {
    enum Role: String, Codable, Sendable { case user, coach }
    var id: String = UUID().uuidString
    var role: Role
    var text: String
    var at: Date
    var stopped = false
    var blocked = false
}

struct InsightPoint: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case good, watch, info }
    var text: String
    var kind: Kind
}
struct Insights: Codable, Equatable, Sendable { var headline: String; var points: [InsightPoint] }
struct InsightsCache: Codable, Equatable, Sendable { var date: String; var hash: String; var insights: Insights; var at: Date }

/// Favourite or repeat shortcut. Identity = lowercased trimmed name.
/// `notes` is only set when used as a "Log again" prefill; favourites are stored with notes "".
struct FavouriteMeal: Codable, Hashable, Identifiable, Sendable {
    var foodName: String
    var carbs: Double
    var mealType: MealType
    var photoId: String? = nil
    var items: [FoodPortion]? = nil
    var protein: Double? = nil, fat: Double? = nil, fiber: Double? = nil
    var notes: String = ""
    var id: String { foodName.trimmingCharacters(in: .whitespaces).lowercased() }
}

struct DexcomConnection: Codable, Equatable, Sendable {
    var accountName: String
    var region: String                          // "ous" | "us" | "jp"
    var remember: Bool                          // password lives in WidgetConfigStore only when true
    var connectedAt: Date
    var lastSyncAt: Date? = nil
    var lastError: String? = nil                // Dexcom error code, or "SessionExpired"
    var sessionId: String? = nil
}

/// Exact inline error strings. nil = valid.
enum Validate {
    static func mealName(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return "Add what you ate." }
        return t.count > 120 ? "Keep the name under 120 characters." : nil
    }
    static func carbs(_ s: String) -> String? {
        guard let v = number(s) else { return "Enter the carbs in grams." }
        return (0...500).contains(v) ? nil : "Carbs must be between 0 and 500 g."
    }
    static func units(_ s: String) -> String? {
        guard let v = number(s) else { return "Enter the units." }
        return v > 0 && v <= 100 ? nil : "Units must be more than 0 and at most 100."
    }
    static func glucose(_ s: String, unit: GlucoseUnit) -> String? {
        guard let v = number(s) else { return "Enter a reading." }
        // ponytail: bounds in display units so the message and the check agree (1.1–33.3 mmol/L ≈ 20–600 mg/dL)
        if unit == .mmol { return (1.1...33.3).contains(v) ? nil : "Readings must be 1.1–33.3 mmol/L." }
        return (20...600).contains(v) ? nil : "Readings must be 20–600 mg/dL."
    }
    /// Trims, accepts "," or "." as the decimal separator. "", NaN or junk → nil.
    static func number(_ s: String) -> Double? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard !t.isEmpty, let v = Double(t), v.isFinite else { return nil }
        return v
    }
}
struct ValidationError: Error, Equatable { let message: String }

/// Glucose status for hero/rows: wraps GlucoseLogic.state with the user's thresholds ("Urgent low" <54, "Low", "In range", "High").
extension Settings { func status(_ mgdl: Double) -> (state: GlucoseState, word: String) { GlucoseLogic.state(mgdl, low: low, high: high) } }
