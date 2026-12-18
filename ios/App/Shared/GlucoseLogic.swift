import Foundation

// Pure glucose logic shared by the Glucose widget and scripts/ios-check-logic.sh.
// Ported from betatrace-widget/betatrace-glucose.widget.js. No UIKit/WidgetKit here.

public struct Reading: Codable, Equatable {
    public var mgdl: Double
    public var at: Date
    public var trend: String // Dexcom trend name, e.g. "Flat"; "" when unknown
}

public enum GlucoseUnit: String, Codable, Sendable { case mmol, mgdl }

public enum GlucoseState: String, Sendable { case low, normal, high }

public enum GlucoseLogic {
    public static let urgentLow: Double = 54
    public static let staleMinutes: Double = 15

    static let arrows: [String: String] = [
        "DoubleUp": "⇈", "SingleUp": "↑", "FortyFiveUp": "↗", "Flat": "→",
        "FortyFiveDown": "↘", "SingleDown": "↓", "DoubleDown": "⇊",
    ]
    static let trendByNumber: [String?] = [nil, "DoubleUp", "SingleUp", "FortyFiveUp", "Flat", "FortyFiveDown", "SingleDown", "DoubleDown"]

    /// Dexcom dates look like "Date(1700000000000)" or "/Date(1700000000000-0500)/".
    public static func parseDexcomDate(_ s: String) -> Date? {
        guard let r = s.range(of: #"\d+"#, options: .regularExpression), let ms = Double(s[r]) else { return nil }
        return Date(timeIntervalSince1970: ms / 1000)
    }

    /// Parses ReadPublisherLatestGlucoseValues JSON (array of {WT, ST, Value, Trend}). Newest first.
    public static func parseReadings(_ data: Data) -> [Reading]? {
        guard let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return nil }
        let out: [Reading] = arr.compactMap { r in
            guard let value = (r["Value"] as? NSNumber)?.doubleValue,
                  let date = ((r["WT"] as? String) ?? (r["ST"] as? String)).flatMap(parseDexcomDate) else { return nil }
            var trend = ""
            if let n = r["Trend"] as? Int, n >= 0, n < trendByNumber.count { trend = trendByNumber[n] ?? "" }
            else if let s = r["Trend"] as? String { trend = s }
            return Reading(mgdl: value, at: date, trend: trend)
        }
        return out.sorted { $0.at > $1.at }
    }

    public static func arrow(_ trend: String) -> String { arrows[trend] ?? "" }

    /// Inverse of `arrow`: "↗" → "FortyFiveUp"; unknown glyph → nil.
    public static func trendName(forArrow a: String) -> String? { arrows.first { $0.value == a }?.key }

    public static func format(_ mgdl: Double, _ unit: GlucoseUnit) -> String {
        unit == .mgdl ? String(Int(mgdl.rounded())) : String(format: "%.1f", mgdl / 18)
    }

    public static func formatDelta(_ d: Double?, _ unit: GlucoseUnit) -> String {
        guard let d else { return "" }
        let v = unit == .mgdl ? d.rounded() : (d / 18 * 10).rounded() / 10
        let sign = v > 0 ? "+" : v < 0 ? "−" : "±"
        return sign + String(format: unit == .mgdl ? "%.0f" : "%.1f", abs(v))
    }

    public static func state(_ mgdl: Double, low: Double, high: Double) -> (state: GlucoseState, word: String) {
        if mgdl < urgentLow { return (.low, "Urgent low") }
        if mgdl < low { return (.low, "Low") }
        if mgdl > high { return (.high, "High") }
        return (.normal, "In range")
    }

    public static func ago(_ at: Date, now: Date) -> String {
        let m = max(0, Int((now.timeIntervalSince(at) / 60).rounded()))
        return m < 1 ? "now" : m < 60 ? "\(m) min" : "\(m / 60) h \(m % 60) min"
    }

    public struct Summary: Equatable {
        public var current: Reading
        public var arrow: String     // "" when stale: an old arrow is misleading
        public var delta: Double?    // nil when stale or no previous reading
        public var stale: Bool
        public var state: GlucoseState
        public var word: String
        public var last3h: [Reading] // oldest first, for drawing
    }

    /// readings: newest first, non-empty.
    public static func summarize(_ readings: [Reading], now: Date, low: Double = 70, high: Double = 180) -> Summary? {
        guard let cur = readings.first else { return nil }
        let mins = { (r: Reading) in cur.at.timeIntervalSince(r.at) / 60 }
        let prev = readings.first { mins($0) >= 4 && mins($0) <= 6 } ?? (readings.count > 1 ? readings[1] : nil)
        let stale = now.timeIntervalSince(cur.at) / 60 > staleMinutes
        let s = state(cur.mgdl, low: low, high: high)
        return Summary(
            current: cur,
            arrow: stale ? "" : arrow(cur.trend),
            delta: (prev != nil && !stale) ? cur.mgdl - prev!.mgdl : nil,
            stale: stale, state: s.state, word: s.word,
            last3h: readings.filter { now.timeIntervalSince($0.at) <= 3 * 3600 }.reversed()
        )
    }

    /// Dexcom error codes that mean the login itself was rejected: never retry automatically (lockout risk).
    public static func isAuthError(_ code: String) -> Bool {
        ["PasswordInvalid", "AccountNotFound", "MaxAttempts", "AccountLocked", "InvalidArgument"].contains { code.contains($0) }
    }

    public static func isSessionError(_ code: String) -> Bool {
        code.contains("SessionNotValid") || code.contains("SessionIdNotFound")
    }

    public static let regionBase: [String: String] = [
        "us": "https://share2.dexcom.com", "ous": "https://shareous1.dexcom.com", "jp": "https://share.dexcom.jp",
    ]
}
